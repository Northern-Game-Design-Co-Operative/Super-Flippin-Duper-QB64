// Deterministic timing plus all physical D-Pad entry points. No hardware needed.
#define QB64_GAMESTATION_GO
#include "../../../internal/c/libqb/sdl_backend.cpp"
#include <cassert>
#include <set>

static std::set<int> pressed;
static std::map<int, int> downs;
static int exits;
void qb64_sdl_focus_changed(bool) {}
void qb64_sdl_close_requested() { ++exits; }
bool qb64_sdl_modifier_event(SDL_Keycode, bool) { return false; }
static void ascii_down(unsigned char key, int, int) { pressed.insert(key); ++downs[key]; }
static void ascii_up(unsigned char key, int, int) { pressed.erase(key); }
static void special_down(int key, int, int) { pressed.insert(1000 + key); ++downs[1000 + key]; }
static void special_up(int key, int, int) { pressed.erase(1000 + key); }
static void controller(Uint8 button, bool down, int id=1) {
    SDL_Event event{}; event.type=down ? SDL_CONTROLLERBUTTONDOWN : SDL_CONTROLLERBUTTONUP;
    event.cbutton.which=id; event.cbutton.button=button; handle_event(event);
}
static void focus(bool value) {
    SDL_Event event{}; event.type=SDL_WINDOWEVENT;
    event.window.event=value ? SDL_WINDOWEVENT_FOCUS_GAINED : SDL_WINDOWEVENT_FOCUS_LOST;
    handle_event(event);
}
static void clear() { release_keys(1); release_keys(2); pressed.clear(); downs.clear(); }

int main() {
    assert(SDL_Init(SDL_INIT_EVENTS) == 0);
    glutKeyboardFunc(ascii_down); glutKeyboardUpFunc(ascii_up);
    glutSpecialFunc(special_down); glutSpecialUpFunc(special_up);
    const double interval=1000.0/dpadOptions[2];
    const double first=std::max(interval, double(dpadOptions[4]));
    dpad_event(SDLK_a, true, 1, 10, 0);
    assert(pressed.count('a') && downs['a']==1);
    if (!dpadOptions[0]) {
        poll_dpad(10000); assert(downs['a']==1 && pressed.count('a') && dpadHolds.empty());
        dpad_event(SDLK_a, false, 1, 10, 10001); assert(pressed.empty());
        std::puts("D-Pad OFF preserves held input"); return 0;
    }
    // Duplicate physical down events must not restart timing or add a press.
    dpad_event(SDLK_a, true, 1, 10, 1); assert(downs['a']==1);
    poll_dpad(dpadOptions[3]);
    assert(bool(pressed.count('a'))==bool(dpadOptions[1]));
    poll_dpad(first-0.01); assert(downs['a']==1);
    poll_dpad(first); assert(downs['a']==2 && pressed.count('a'));
    dpad_event(SDLK_a, false, 1, 10, first+1);
    poll_dpad(first+10000); assert(pressed.empty() && downs['a']==2 && dpadHolds.empty());
    clear();
    // Fractional 60 Hz intervals do not drift; each complete second has rate presses.
    dpad_event(SDLK_a, true, 1, 10, 0);
    for (int i=0; i<dpadOptions[2]; ++i) {
        const double due=first+i*interval;
        poll_dpad(due+0.00001);
        assert(downs['a']==i+2);
        poll_dpad(due+dpadOptions[3]+0.00001);
        assert(bool(pressed.count('a'))==bool(dpadOptions[1]));
    }
    int before=downs['a']; poll_dpad(100000); assert(downs['a']==before+1);
    poll_dpad(100000); assert(downs['a']==before+1); // no catch-up burst
    clear();
    // Diagonals, custom keys, and independent devices keep their own timers.
    dpad_event(SDLK_a,true,1,10,0); dpad_event(SDLK_w,true,1,11,0);
    dpad_event(SDLK_a,true,2,10,0);
    poll_dpad(first); assert(downs['a']==4 && downs['w']==2);
    release_keys(1); assert(!pressed.count('w') && pressed.count('a'));
    release_keys(2); assert(pressed.empty() && dpadHolds.empty());
    // A tap's release must not release a shared keyboard or action-button hold.
    key_event(SDLK_a,true); key_event(SDLK_a,true,2,99);
    dpad_event(SDLK_a,true,1,10,0); poll_dpad(dpadOptions[3]);
    assert(pressed.count('a')); release_keys(1); assert(pressed.count('a'));
    key_event(SDLK_a,false); assert(pressed.count('a')); release_keys(2); assert(pressed.empty());
    dpad_event(SDLK_UNKNOWN,true,1,10,0); assert(dpadHolds.empty());
    dpad_event(-1,true,1,10,0); poll_dpad(10000); assert(exits==1 && dpadHolds.empty());
    dpad_event(-1,false,1,10,10001);
    // The SDL controller route schedules directions, never action buttons.
    controller(SDL_CONTROLLER_BUTTON_A,true); assert(dpadHolds.empty());
    controller(SDL_CONTROLLER_BUTTON_DPAD_LEFT,true); assert(dpadHolds.size()==1);
    controller(SDL_CONTROLLER_BUTTON_DPAD_UP,true); assert(dpadHolds.size()==2);
    controller(SDL_CONTROLLER_BUTTON_DPAD_LEFT,false); assert(dpadHolds.size()==1);
    SDL_Event removed{}; removed.type=SDL_CONTROLLERDEVICEREMOVED; removed.cdevice.which=1;
    handle_event(removed); assert(dpadHolds.empty() && pressed.empty());
    // Focus loss during the released phase still cancels the physical hold.
    dpad_event(SDLK_a,true,1,10,0); poll_dpad(dpadOptions[3]); focus(false);
    poll_dpad(10000); assert(dpadHolds.empty() && pressed.empty());
    dpad_event(SDLK_a,true,1,10,10001); assert(dpadHolds.empty()); focus(true);
    // Kernel events use the same timer; kernel repeat values are ignored.
    int pipefd[2]; assert(pipe(pipefd)==0); goInput=pipefd[0]; fcntl(goInput,F_SETFL,O_NONBLOCK);
    input_event event{}; event.type=EV_KEY; event.code=KEY_UP; event.value=1;
    assert(write(pipefd[1],&event,sizeof(event))==sizeof(event)); poll_go_input();
    assert(dpadHolds.size()==1); const double next=dpadHolds.begin()->second.nextPress;
    event.value=2; assert(write(pipefd[1],&event,sizeof(event))==sizeof(event)); poll_go_input();
    assert(dpadHolds.begin()->second.nextPress==next);
    close(pipefd[1]); poll_go_input(); assert(goInput==-1 && dpadHolds.empty() && pressed.empty());
    // Go raw SDL fallback, including disconnect cleanup.
    goJoystickId=73;
    for (unsigned i=0;i<33;++i) if(goLayout[i]>=Left && goLayout[i]<=Down) {
        SDL_Event raw{}; raw.type=SDL_JOYBUTTONDOWN; raw.jbutton.which=73; raw.jbutton.button=i;
        handle_event(raw); assert(dpadHolds.size()==1);
        raw.type=SDL_JOYBUTTONUP; handle_event(raw); assert(dpadHolds.empty());
        handle_event(raw); assert(pressed.empty());
    }
    dpad_event(SDLK_a,true,73,10,0);
    removed.type=SDL_JOYDEVICEREMOVED; removed.jdevice.which=73;
    handle_event(removed); assert(dpadHolds.empty() && pressed.empty());
    SDL_Quit(); std::puts("D-Pad timing and physical input checks passed");
}
