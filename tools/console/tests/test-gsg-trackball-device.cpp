// Run on the GSG. Injects relative events, without grabbing devices or display.
// Verifies firmware SDL -> runtime -> QB64 GLUT callbacks; not sensor actuation.
#define QB64_GAMESTATION_GO
#define QB64_GO_POINTER_OPTIONS 21, 0, 2, 1, 8
#include "../../../internal/c/libqb/sdl_backend.cpp"
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <cassert>
void qb64_sdl_focus_changed(bool) {}
void qb64_sdl_close_requested() {}
bool qb64_sdl_modifier_event(SDL_Keycode, bool) { return false; }
static int x, y, moves, clicks, state;
static void moved(int a,int b) { x=a; y=b; ++moves; }
static void clicked(int button,int down,int a,int b) {
    assert(button==0); x=a; y=b; state=down; ++clicks;
}
int main() {
    SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS,"1");
    assert(SDL_Init(SDL_INIT_JOYSTICK|SDL_INIT_EVENTS)==0);
    glutPassiveMotionFunc(moved); glutMotionFunc(moved); glutMouseFunc(clicked);
    for(int i=0;i<SDL_NumJoysticks();i++) open_go_joystick(i);
    assert(goTrackballs.size()==2);
    SDL_Event e; while(SDL_PollEvent(&e)) handle_event(e);
    int checked=0;
    glob_t paths{};
    assert(glob("/dev/input/event*",0,nullptr,&paths)==0);
    for(size_t i=0;i<paths.gl_pathc;i++) {
        int fd=open(paths.gl_pathv[i],O_RDWR|O_CLOEXEC);
        char name[80]={0}; unsigned char bits[(KEY_MAX+8)/8]={0};
        if(fd<0) continue;
        if(ioctl(fd,EVIOCGNAME(sizeof(name)),name)<0 || strcmp(name,"LiteStar PC-GamePad") ||
           ioctl(fd,EVIOCGBIT(EV_KEY,sizeof(bits)),bits)<0 || !(bits[BTN_SOUTH/8]&(1<<(BTN_SOUTH%8)))) { close(fd); continue; }
        glutWarpPointer(320,200); moves=0;
        input_event events[3]={{},{},{}};
        events[0].type=EV_REL; events[0].code=REL_X; events[0].value=13;
        events[1].type=EV_REL; events[1].code=REL_Y; events[1].value=-7;
        events[2].type=EV_SYN; events[2].code=SYN_REPORT;
        assert(write(fd,events,sizeof(events))==sizeof(events));
        for(int t=0;t<20;t++) { SDL_Delay(10); while(SDL_PollEvent(&e)) handle_event(e); }
        assert(moves==1 && x==333 && y==193);
        key_event(-2,true,goSource,1); assert(clicks%2==1 && state==GLUT_DOWN && x==333 && y==193);
        key_event(-2,false,goSource,1); assert(clicks%2==0 && state==GLUT_UP);
        printf("PASS %s: one motion (13,-7), pointer (333,193), click/release at pointer\n",paths.gl_pathv[i]);
        close(fd); ++checked;
    }
    globfree(&paths);
    assert(checked==2);
    for(auto &ball:goTrackballs) SDL_JoystickClose(ball.second);
    goTrackballs.clear(); if(goJoystick) SDL_JoystickClose(goJoystick);
    SDL_Quit(); puts("GSG firmware trackball bridge passed on both interfaces.");
}
