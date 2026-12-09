// Test-only SDL interposer: one physical hold; no repeat events are injected.
#include <SDL.h>
#include <dlfcn.h>
#include <string.h>
#include <unistd.h>
int SDL_PollEvent(SDL_Event *event) {
    static int (*original)(SDL_Event *);
    static Uint32 start;
    static int phase;
    if (!original) original = dlsym(RTLD_NEXT, "SDL_PollEvent");
    if (!start && access("ready.txt", F_OK) == 0) start = SDL_GetTicks();
    if (event && start && phase < 2 && SDL_GetTicks()-start >= (phase ? 1100u : 100u)) {
        memset(event, 0, sizeof(*event));
        event->type = phase ? SDL_CONTROLLERBUTTONUP : SDL_CONTROLLERBUTTONDOWN;
        event->cbutton.which = 123;
        event->cbutton.button = SDL_CONTROLLER_BUTTON_DPAD_UP;
        ++phase;
        return 1;
    }
    return original(event);
}
