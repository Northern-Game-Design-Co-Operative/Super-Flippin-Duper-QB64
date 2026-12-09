// Compile with SDL2's pkg-config flags. No display or controller is required.
#include "../../../internal/c/libqb/sdl_backend.cpp"

#include <cassert>
#include <set>

static std::set<int> pressed;
static int releases;
static bool focused = true;

void qb64_sdl_focus_changed(bool value) { focused = value; }
void qb64_sdl_close_requested() {}
bool qb64_sdl_modifier_event(SDL_Keycode key, bool down) {
    if (key != SDLK_LCTRL && key != SDLK_LSHIFT)
        return false;
    if (down) pressed.insert(key); else pressed.erase(key);
    return true;
}

static void ascii_down(unsigned char key, int, int) { pressed.insert(key); }
static void ascii_up(unsigned char key, int, int) { pressed.erase(key); ++releases; }
static void special_down(int key, int, int) { pressed.insert(1000 + key); }
static void special_up(int key, int, int) { pressed.erase(1000 + key); }

static void keyboard_event(SDL_Keycode key, bool down) {
    SDL_Event event{};
    event.type = down ? SDL_KEYDOWN : SDL_KEYUP;
    event.key.keysym.sym = key;
    handle_event(event);
}

static void controller_event(SDL_JoystickID id, Uint8 button, bool down) {
    SDL_Event event{};
    event.type = down ? SDL_CONTROLLERBUTTONDOWN : SDL_CONTROLLERBUTTONUP;
    event.cbutton.which = id;
    event.cbutton.button = button;
    handle_event(event);
}

int main() {
    assert(SDL_Init(SDL_INIT_EVENTS) == 0);
    glutKeyboardFunc(ascii_down);
    glutKeyboardUpFunc(ascii_up);
    glutSpecialFunc(special_down);
    glutSpecialUpFunc(special_up);

    // Releasing Shift before a letter must release the original uppercase key.
    SDL_SetModState(KMOD_LSHIFT);
    keyboard_event(SDLK_a, true);
    assert(pressed.count('A'));
    SDL_SetModState(KMOD_NONE);
    keyboard_event(SDLK_a, false);
    assert(pressed.empty());

    // The same applies to Ctrl-generated ASCII control characters.
    SDL_SetModState(KMOD_LCTRL);
    keyboard_event(SDLK_a, true);
    assert(pressed.count(1));
    SDL_SetModState(KMOD_NONE);
    keyboard_event(SDLK_a, false);
    assert(pressed.empty());

    // Keyboard repeats preserve the original key even after modifier changes.
    keyboard_event(SDLK_a, true);
    SDL_SetModState(KMOD_LSHIFT);
    keyboard_event(SDLK_a, true);
    assert(pressed.count('a') && !pressed.count('A'));
    keyboard_event(SDLK_a, false);
    SDL_SetModState(KMOD_NONE);
    assert(pressed.empty());

    // Controller mappings are stable even when a physical keyboard holds Shift.
    SDL_SetModState(KMOD_LSHIFT);
    controller_event(1, SDL_CONTROLLER_BUTTON_X, true);
    assert(pressed.count('x') && !pressed.count('X'));
    controller_event(1, SDL_CONTROLLER_BUTTON_X, false);
    SDL_SetModState(KMOD_NONE);

    // Releasing one player's A must not release the other player's A.
    controller_event(1, SDL_CONTROLLER_BUTTON_A, true);
    controller_event(2, SDL_CONTROLLER_BUTTON_A, true);
    controller_event(1, SDL_CONTROLLER_BUTTON_A, false);
    assert(pressed.count(' '));
    controller_event(2, SDL_CONTROLLER_BUTTON_A, false);
    assert(pressed.empty());

    // Disconnecting releases that controller's keys, retaining keyboard holds.
    keyboard_event(SDLK_SPACE, true);
    controller_event(1, SDL_CONTROLLER_BUTTON_A, true);
    controller_event(1, SDL_CONTROLLER_BUTTON_DPAD_RIGHT, true);
    SDL_Event removed{};
    removed.type = SDL_CONTROLLERDEVICEREMOVED;
    removed.cdevice.which = 1;
    handle_event(removed);
    assert(pressed.size() == 1 && pressed.count(' '));
    keyboard_event(SDLK_SPACE, false);
    assert(pressed.empty());

    // Losing focus releases movement, buttons and modifiers together.
    keyboard_event(SDLK_LEFT, true);
    keyboard_event(SDLK_LSHIFT, true);
    controller_event(2, SDL_CONTROLLER_BUTTON_A, true);
    controller_event(2, SDL_CONTROLLER_BUTTON_B, true);
    SDL_Event focus{};
    focus.type = SDL_WINDOWEVENT;
    focus.window.event = SDL_WINDOWEVENT_FOCUS_LOST;
    handle_event(focus);
    assert(!focused && pressed.empty() && heldKeys.empty());
    const int before = releases;
    controller_event(2, SDL_CONTROLLER_BUTTON_A, false);
    assert(releases == before); // Delayed key-ups must not invent releases.

    SDL_Quit();
    std::puts("SDL input regression checks passed");
}
