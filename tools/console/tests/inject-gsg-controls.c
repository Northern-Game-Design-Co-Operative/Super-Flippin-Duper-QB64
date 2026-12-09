// A named virtual agpio joystick exercises the raw fallback in the real runtime.
#include <SDL.h>
#include <dlfcn.h>
#include <string.h>
static SDL_Joystick *joystick;
int SDL_Init(Uint32 flags) {
    int (*original)(Uint32) = dlsym(RTLD_NEXT, "SDL_Init");
    int result = original(flags);
    if (!result && !joystick) {
        SDL_VirtualJoystickDesc desc;
        memset(&desc, 0, sizeof(desc));
        desc.version = SDL_VIRTUAL_JOYSTICK_DESC_VERSION;
        desc.type = SDL_JOYSTICK_TYPE_UNKNOWN;
        desc.nbuttons = 33; desc.name = "agpio-keys";
        int index = SDL_JoystickAttachVirtualEx(&desc);
        if (index >= 0) joystick = SDL_JoystickOpen(index);
    }
    return result;
}
int SDL_PollEvent(SDL_Event *event) {
    static int (*original)(SDL_Event *);
    static Uint32 start;
    static int phase, step;
    static const Uint8 buttons[] = {30,31,29,32,1,3,4,2,5,8,9,6,7,13,10,14,15,16,17,18,19,20,21,22,23,11,12};
    if (!original) original = dlsym(RTLD_NEXT, "SDL_PollEvent");
    if (!start) start = SDL_GetTicks();
    Uint32 elapsed = SDL_GetTicks()-start;
    if (joystick && !phase && elapsed > 300) {
        SDL_JoystickSetVirtualButton(joystick,29,1);
        SDL_JoystickSetVirtualButton(joystick,1,1);
        SDL_JoystickSetVirtualButton(joystick,3,1);
        phase=1;
    } else if (joystick && phase==1 && elapsed>900) {
        SDL_JoystickSetVirtualButton(joystick,29,0);
        SDL_JoystickSetVirtualButton(joystick,1,0);
        SDL_JoystickSetVirtualButton(joystick,3,0);
        phase=2;
    }
    if (joystick && phase==2 && step < (int)(2*sizeof(buttons)) && elapsed > 1100u+step*80u) {
        SDL_JoystickSetVirtualButton(joystick,buttons[step/2],!(step%2)); ++step;
    }
    if (event && phase >= 2 && phase < 6 && elapsed > 5700u+(phase-2)*250u) {
        memset(event,0,sizeof(*event));
        if (phase < 4) {
            event->type=SDL_MOUSEMOTION;
            event->motion.xrel=phase==2 ? -3 : 3;
            event->motion.yrel=phase==2 ? -3 : 3;
        } else {
            event->type=SDL_JOYBALLMOTION;
            event->jball.which=SDL_JoystickInstanceID(joystick);
            event->jball.xrel=phase==4 ? -2 : 2;
        }
        ++phase; return 1;
    }
    return original(event);
}
