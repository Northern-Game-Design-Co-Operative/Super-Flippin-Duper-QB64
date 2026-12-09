#define QB64_GAMESTATION_GO
#ifndef POINTER_MODE
#define POINTER_MODE 0
#endif
#define QB64_GO_POINTER_OPTIONS 25, POINTER_MODE, POINTER_MODE, 2, 8
#include "../../../internal/c/libqb/sdl_backend.cpp"
#include <cassert>
static int x, y, moves, drags, clicks, lastState, lastButton;
void qb64_sdl_focus_changed(bool) {}
void qb64_sdl_close_requested() {}
bool qb64_sdl_modifier_event(SDL_Keycode, bool) { return false; }
static void moved(int a, int b) { x=a; y=b; ++moves; }
static void dragged(int a, int b) { moved(a,b); ++drags; }
static void clicked(int button, int state, int a, int b) {
    lastButton=button; lastState=state; x=a; y=b; ++clicks;
}
int main() {
    assert(SDL_Init(SDL_INIT_EVENTS)==0);
    glutPassiveMotionFunc(moved); glutMotionFunc(dragged); glutMouseFunc(clicked);
    pointerReady=true; pointerX=100; pointerY=100;
    SDL_Event ball{}; ball.type=SDL_MOUSEMOTION; ball.motion.xrel=3; ball.motion.yrel=4;
    // Firmware LiteStar devices send JOYBALL, including programs with no _DEVICES.
    SDL_Event joy{}; joy.type=SDL_JOYBALLMOTION; joy.jball.which=42;
    joy.jball.xrel=3; joy.jball.yrel=4;
    handle_event(joy); assert(moves==0); // unrelated joystick is not a trackball
    goTrackballs.emplace(42, nullptr);
    handle_event(joy);
    if (POINTER_MODE==2) assert(moves==0);
    else { assert(x==106 && y==108 && moves==1); }
    goTrackballs.clear(); pointerX=100; pointerY=100; moves=0;
    handle_event(ball);
    if (POINTER_MODE==2) { assert(moves==0); spinner_motion(3); assert(moves==0); }
    else {
        assert(x==106 && y==108 && moves==1);
        spinner_motion(2);
        assert(x==(POINTER_MODE==3 ? 106 : 122) && y==(POINTER_MODE==3 ? 124 : 108));
        const int before=moves;
        key_event(-2,true,1,1); assert(lastButton==0 && lastState==GLUT_DOWN);
        key_event(-2,true,1,2); key_event(-2,false,1,1);
        assert(lastState==GLUT_DOWN); // another source still holds the mouse button
        handle_event(ball); assert(moves==before+1 && drags==1);
        assert(x==pointerX && y==pointerY);
        key_event(-2,false,1,2); assert(lastState==GLUT_UP);
        key_event(-3,true,2,1); assert(lastButton==2);
        key_event(-3,false,2,1);
        key_event(-4,true,2,1); assert(lastButton==1);
        key_event(-4,false,2,1);
        pointer_motion(-10000,10000); assert(x==0 && y==height-1);
        glutWarpPointer(320,200); assert(x==320 && y==200);
        handle_event(ball); assert(x==326 && y==208);
        key_event(-2,true,1,1); assert(x==326 && y==208 && lastState==GLUT_DOWN);
        key_event(-2,false,1,1);
    }
    SDL_Quit(); std::puts("GSG pointer/mouse mapping checks passed");
}
