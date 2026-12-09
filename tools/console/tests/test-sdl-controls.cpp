// Exercise the physical Go path and SDL controllers with a custom build profile.
#define QB64_GAMESTATION_GO
#define QB64_CONTROLLER_KEYS SDLK_a, SDLK_d, SDLK_w, SDLK_s, SDLK_z, SDLK_z, SDLK_UNKNOWN, 89, SDLK_F1, SDLK_LCTRL, SDLK_q, SDLK_e, SDLK_r, SDLK_t, SDLK_TAB, SDLK_RETURN, SDLK_0, SDLK_1, SDLK_2, SDLK_3, SDLK_4, SDLK_5, SDLK_6, SDLK_7, SDLK_8, SDLK_9, SDLK_ASTERISK, SDLK_HASH, -1, SDLK_a, SDLK_d, SDLK_w, SDLK_s, SDLK_q, SDLK_e
#define QB64_GO_POINTER_OPTIONS 25, 1, 1, 1, 8
#include "../../../internal/c/libqb/sdl_backend.cpp"
#include <cassert>
#include <set>

static std::set<int> pressed;
static int exits;
void qb64_sdl_focus_changed(bool) {}
void qb64_sdl_close_requested() { ++exits; }
bool qb64_sdl_modifier_event(SDL_Keycode key, bool down) {
    if (key != SDLK_LCTRL) return false;
    if (down) pressed.insert(key); else pressed.erase(key);
    return true;
}
static void ascii_down(unsigned char key, int, int) { pressed.insert(key); }
static void ascii_up(unsigned char key, int, int) { pressed.erase(key); }
static void special_down(int key, int, int) { pressed.insert(1000 + key); }
static void special_up(int key, int, int) { pressed.erase(1000 + key); }
static void controller(Uint8 button, bool down, int id = 1) {
    SDL_Event event{};
    event.type = down ? SDL_CONTROLLERBUTTONDOWN : SDL_CONTROLLERBUTTONUP;
    event.cbutton.which = id; event.cbutton.button = button;
    handle_event(event);
}
static void go(unsigned short code, bool down) {
    for (auto &button : goButtons) if (button.code == code) { set_go_button(button, down); return; }
    assert(false);
}
int main() {
    assert(SDL_Init(SDL_INIT_EVENTS) == 0);
    glutKeyboardFunc(ascii_down); glutKeyboardUpFunc(ascii_up);
    glutSpecialFunc(special_down); glutSpecialUpFunc(special_up);
    SDL_SetModState(KMOD_LSHIFT);
    go(KEY_UP, true); go(BTN_EAST, true);
    assert(pressed.count('w') && pressed.count('z') && !pressed.count('W'));
    go(BTN_NORTH, true); go(BTN_EAST, false);
    assert(pressed.count('z')); // A and B share a key; B still holds it.
    go(BTN_NORTH, false); go(KEY_UP, false);
    assert(pressed.empty());
    SDL_SetModState(KMOD_NONE);
    controller(SDL_CONTROLLER_BUTTON_A, true);
    controller(SDL_CONTROLLER_BUTTON_B, true);
    controller(SDL_CONTROLLER_BUTTON_A, false);
    assert(pressed.count('z'));
    // Releasing a controller must retain a keyboard or another device's hold.
    key_event(SDLK_z, true);
    controller(SDL_CONTROLLER_BUTTON_B, false);
    assert(pressed.count('z'));
    key_event(SDLK_z, false); assert(pressed.empty());
    controller(SDL_CONTROLLER_BUTTON_X, true); controller(SDL_CONTROLLER_BUTTON_X, false);
    assert(pressed.empty() && heldKeys.empty());
    controller(SDL_CONTROLLER_BUTTON_Y, true); assert(pressed.count('Y'));
    controller(SDL_CONTROLLER_BUTTON_Y, false); assert(pressed.empty());
    controller(SDL_CONTROLLER_BUTTON_START, true); assert(pressed.count(1000 + GLUT_KEY_F1));
    controller(SDL_CONTROLLER_BUTTON_START, false);
    controller(SDL_CONTROLLER_BUTTON_BACK, true); assert(pressed.count(SDLK_LCTRL));
    controller(SDL_CONTROLLER_BUTTON_BACK, false); assert(pressed.empty());
    go(KEY_HOME, true); go(KEY_HOME, false); assert(exits == 1);
    go(BTN_WEST, true); assert(pressed.count('Y')); go(BTN_WEST, false);
    go(BTN_C, true); go(BTN_Z, true); go(BTN_TL2, true); go(BTN_TR2, true);
    assert(pressed.count('q') && pressed.count('e') && pressed.count('r') && pressed.count('t'));
    go(BTN_C, false); go(BTN_Z, false); go(BTN_TL2, false); go(BTN_TR2, false);
    go(BTN_MODE, true); assert(pressed.count(13)); go(BTN_MODE, false);
    go(KEY_Q, true); assert(pressed.count(9)); go(KEY_Q, false);
    // The raw SDL joystick fallback must work without _DEVICES in BASIC.
    goJoystickId = 73;
    for (unsigned i = 0; i < 33; ++i) {
        if (goLayout[i] < 0) continue;
        SDL_Event raw{}; raw.type = SDL_JOYBUTTONDOWN;
        raw.jbutton.which = 73; raw.jbutton.button = i;
        handle_event(raw);
        const int expected = controllerKeys[goLayout[i]];
        if (expected > 0 && expected < 128) assert(pressed.count(expected));
        raw.type = SDL_JOYBUTTONUP; handle_event(raw);
        assert(pressed.empty());
    }
    // Actual GSG kernel bitmap: firmware SDL remaps these into 33 button slots.
    unsigned char bits[(KEY_MAX + 8) / 8]{};
    auto bit = [&](int code) { bits[code / 8] |= 1 << (code % 8); };
    for (int code : {10,11,16,71,72,73,75,76,77,79,80,81,82,102,103,105,106,108,
                    288,304,305,306,307,308,309,310,311,312,313,316}) bit(code);
    add_go_keypad(bits);
    for (int code : {KEY_KP0,KEY_KP1,KEY_KP2,KEY_KP3,KEY_KP4,KEY_KP5,KEY_KP6,KEY_KP7,KEY_KP8,KEY_KP9}) {
        go(code, true); assert(pressed.size() == 1); go(code, false); assert(pressed.empty());
    }
    go(KEY_9, true); assert(pressed.count('*')); go(KEY_9, false);
    go(KEY_0, true); assert(pressed.count('#')); go(KEY_0, false);
    // Exercise kernel reads, report batching and dropped events, not just helpers.
    int pipefd[2]; assert(pipe(pipefd) == 0); goInput = pipefd[0];
    fcntl(goInput, F_SETFL, O_NONBLOCK);
    input_event kernel[2]{};
    kernel[0].type = EV_KEY; kernel[0].code = KEY_UP; kernel[0].value = 1;
    kernel[1].type = EV_SYN; kernel[1].code = SYN_REPORT;
    assert(write(pipefd[1], kernel, sizeof(kernel)) == sizeof(kernel));
    poll_go_input(); assert(pressed.count('w'));
    kernel[0].type = EV_SYN; kernel[0].code = SYN_DROPPED;
    assert(write(pipefd[1], kernel, sizeof(kernel)) == sizeof(kernel));
    poll_go_input(); assert(pressed.empty()); // failed ioctl must release safely
    kernel[0].type = EV_REL; kernel[0].code = REL_X; kernel[0].value = 3;
    assert(write(pipefd[1], kernel, sizeof(kernel)) == sizeof(kernel));
    poll_go_input(); assert(pressed.count('e'));
    expire_motion(SDL_GetTicks()+101); assert(pressed.empty());
    close(pipefd[1]); poll_go_input(); assert(goInput == -1);
    SDL_Event ball{}; ball.type=SDL_MOUSEMOTION; ball.motion.xrel=-3; ball.motion.yrel=2;
    handle_event(ball); assert(pressed.count('a') && pressed.count('s'));
    ball.motion.xrel=4; ball.motion.yrel=-1; handle_event(ball);
    assert(!pressed.count('a') && !pressed.count('s') && pressed.count('d') && pressed.count('w'));
    expire_motion(SDL_GetTicks()+101); assert(pressed.empty());
    go(KEY_LEFT, true); ball.motion.xrel=-2; ball.motion.yrel=0; handle_event(ball);
    expire_motion(SDL_GetTicks()+101); assert(pressed.count('a'));
    go(KEY_LEFT, false); assert(pressed.empty()); // motion must not release a shared button key
    goTrackballs.emplace(42, nullptr);
    SDL_Event joy{}; joy.type=SDL_JOYBALLMOTION; joy.jball.which=42;
    joy.jball.xrel=-3; joy.jball.yrel=4;
    handle_event(joy); assert(pressed.count('a') && pressed.count('s'));
    joy.type=SDL_JOYDEVICEREMOVED; joy.jdevice.which=42;
    handle_event(joy); assert(pressed.empty() && goTrackballs.empty());
    go(BTN_C, true); spinner_motion(-2);
    expire_motion(SDL_GetTicks()+101); assert(pressed.count('q'));
    go(BTN_C, false); assert(pressed.empty());
    controller(SDL_CONTROLLER_BUTTON_LEFTSHOULDER, true); assert(pressed.count('q'));
    controller(SDL_CONTROLLER_BUTTON_LEFTSHOULDER, false);
    SDL_Event trigger{}; trigger.type=SDL_CONTROLLERAXISMOTION; trigger.caxis.which=1;
    trigger.caxis.axis=SDL_CONTROLLER_AXIS_TRIGGERRIGHT; trigger.caxis.value=32767;
    handle_event(trigger); assert(pressed.count('t'));
    trigger.caxis.value=0; handle_event(trigger); assert(pressed.empty());
    // Physical keyboard arrows are not remapped.
    key_event(SDLK_LEFT, true); assert(pressed.count(1000 + GLUT_KEY_LEFT));
    key_event(SDLK_LEFT, false);
    go(KEY_LEFT, true); controller(SDL_CONTROLLER_BUTTON_A, true);
    SDL_Event focus{}; focus.type = SDL_WINDOWEVENT; focus.window.event = SDL_WINDOWEVENT_FOCUS_LOST;
    handle_event(focus); assert(pressed.empty() && heldKeys.empty());
    go(KEY_LEFT, false); controller(SDL_CONTROLLER_BUTTON_A, false);
    assert(pressed.empty());
    SDL_Quit(); std::puts("Custom controller mapping checks passed");
}
