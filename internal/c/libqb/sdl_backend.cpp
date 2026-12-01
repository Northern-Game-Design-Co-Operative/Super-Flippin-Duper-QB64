#define QB64_SDL_BACKEND_IMPLEMENTATION
#include "sdl_backend.h"

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <unistd.h>
#include <vector>

#ifdef QB64_GAMESTATION_GO
#include <fcntl.h>
#include <glob.h>
#include <linux/input.h>
#include <sys/ioctl.h>
#endif

extern void qb64_sdl_focus_changed(bool focused);
extern void qb64_sdl_close_requested();
extern bool qb64_sdl_modifier_event(SDL_Keycode key, bool down);

namespace qb64_gles {
#define QB64_GL_DEFINE(name) decltype(&::name) name;
QB64_SDL_GL_FUNCTIONS(QB64_GL_DEFINE)
#undef QB64_GL_DEFINE
}

PFNGLBINDFRAMEBUFFEROESPROC glBindFramebufferEXT;
PFNGLDELETEFRAMEBUFFERSOESPROC glDeleteFramebuffersEXT;
PFNGLFRAMEBUFFERTEXTURE2DOESPROC glFramebufferTexture2DEXT;
PFNGLGENFRAMEBUFFERSOESPROC glGenFramebuffersEXT;
PFNGLBINDRENDERBUFFEROESPROC glBindRenderbuffer;
PFNGLDELETERENDERBUFFERSOESPROC glDeleteRenderbuffers;
PFNGLFRAMEBUFFERRENDERBUFFEROESPROC glFramebufferRenderbuffer;
PFNGLGENRENDERBUFFERSOESPROC glGenRenderbuffers;
PFNGLRENDERBUFFERSTORAGEOESPROC glRenderbufferStorage;

namespace {
SDL_Window *window;
SDL_GLContext context;
int width = 640;
int height = 400;
bool redraw = true;
bool videoReady;
bool fixedDisplay;
bool nonPowerOfTwo;
bool framebufferObjects;
PFNGLBLENDFUNCSEPARATEOESPROC blendFuncSeparate;

void (*display)();
void (*idle)();
void (*keyboard)(unsigned char, int, int);
void (*keyboardUp)(unsigned char, int, int);
void (*special)(int, int, int);
void (*specialUp)(int, int, int);
void (*mouse)(int, int, int, int);
void (*wheel)(int, int, int, int);
void (*motion)(int, int);
void (*passiveMotion)(int, int);
void (*reshape)(int, int);

struct Timer {
    Uint32 time;
    void (*callback)(int);
    int value;
};
std::vector<Timer> timers;
std::vector<SDL_GameController *> controllers;
#ifdef DEPENDENCY_DEVICEINPUT
std::mutex gamepadMutex;
std::vector<SDL_Event> gamepadEvents;
#endif

[[noreturn]] void video_error(const char *message) {
    SDL_LogError(SDL_LOG_CATEGORY_VIDEO, "%s: %s", message, SDL_GetError());
#ifndef __ANDROID__
    std::fprintf(stderr, "%s: %s\n", message, SDL_GetError());
#endif
    std::exit(1);
}

template <typename Proc>
void load_gl(Proc &proc, const char *name) {
    proc = reinterpret_cast<Proc>(SDL_GL_GetProcAddress(name));
}

int special_key(SDL_Keycode key) {
    if (key >= SDLK_F1 && key <= SDLK_F12)
        return GLUT_KEY_F1 + key - SDLK_F1;
    switch (key) {
    case SDLK_LEFT: return GLUT_KEY_LEFT;
    case SDLK_UP: return GLUT_KEY_UP;
    case SDLK_RIGHT: return GLUT_KEY_RIGHT;
    case SDLK_DOWN: return GLUT_KEY_DOWN;
    case SDLK_PAGEUP: return GLUT_KEY_PAGE_UP;
    case SDLK_PAGEDOWN: return GLUT_KEY_PAGE_DOWN;
    case SDLK_HOME: return GLUT_KEY_HOME;
    case SDLK_END: return GLUT_KEY_END;
    case SDLK_INSERT: return GLUT_KEY_INSERT;
    default: return 0;
    }
}

SDL_Keycode controller_key(Uint8 button) {
    switch (button) {
    case SDL_CONTROLLER_BUTTON_DPAD_LEFT: return SDLK_LEFT;
    case SDL_CONTROLLER_BUTTON_DPAD_UP: return SDLK_UP;
    case SDL_CONTROLLER_BUTTON_DPAD_RIGHT: return SDLK_RIGHT;
    case SDL_CONTROLLER_BUTTON_DPAD_DOWN: return SDLK_DOWN;
    case SDL_CONTROLLER_BUTTON_A: return SDLK_SPACE;
    case SDL_CONTROLLER_BUTTON_B: return SDLK_LCTRL;
    case SDL_CONTROLLER_BUTTON_X: return SDLK_x;
    case SDL_CONTROLLER_BUTTON_Y: return SDLK_y;
    case SDL_CONTROLLER_BUTTON_START: return SDLK_RETURN;
    case SDL_CONTROLLER_BUTTON_BACK: return SDLK_ESCAPE;
    default: return SDLK_UNKNOWN;
    }
}

void key_event(SDL_Keycode key, bool down) {
#ifdef QB64_GAMESTATION_GO
    if (key == SDLK_HOME) {
        if (down)
            qb64_sdl_close_requested();
        return;
    }
#endif
    if (qb64_sdl_modifier_event(key, down))
        return;
    if (key == SDLK_AC_BACK)
        key = SDLK_ESCAPE;
    const auto ascii_callback = down ? keyboard : keyboardUp;
    const auto special_callback = down ? special : specialUp;
    const int mapped = special_key(key);
    if (mapped && special_callback) {
        special_callback(mapped, 0, 0);
    } else if (key > 0 && key <= 127 && ascii_callback) {
        // Match GLUT's character callback, including uppercase letters.
        const SDL_Keymod mod = SDL_GetModState();
        if (key >= SDLK_a && key <= SDLK_z) {
            if (mod & KMOD_CTRL)
                key = key - SDLK_a + 1;
            else if (bool(mod & KMOD_SHIFT) != bool(mod & KMOD_CAPS))
                key = key - SDLK_a + 'A';
        }
        ascii_callback(static_cast<unsigned char>(key), 0, 0);
    }
}

#ifdef QB64_GAMESTATION_GO
int goInput = -1;
bool goInputDropped;

struct GoButton {
    unsigned short code;
    SDL_Keycode key;
    bool held;
};
GoButton goButtons[] = {
    {KEY_UP, SDLK_UP, false}, {KEY_DOWN, SDLK_DOWN, false},
    {KEY_LEFT, SDLK_LEFT, false}, {KEY_RIGHT, SDLK_RIGHT, false},
    {BTN_EAST, SDLK_SPACE, false}, {BTN_NORTH, SDLK_LCTRL, false},
    {KEY_HOME, SDLK_HOME, false},
};

void open_go_input() {
    // The firmware SDL build classifies the built-in controls as a joystick.
    // Read the kernel key codes without grabbing the device from SDL.
    glob_t paths{};
    if (glob("/dev/input/event*", 0, nullptr, &paths) == 0) {
        for (size_t index = 0; index < paths.gl_pathc; ++index) {
            const int fd = open(paths.gl_pathv[index], O_RDONLY | O_NONBLOCK | O_CLOEXEC);
            if (fd < 0)
                continue;
            char name[64]{};
            if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) >= 0 && !std::strcmp(name, "agpio-keys")) {
                goInput = fd;
                break;
            }
            close(fd);
        }
    }
    globfree(&paths);
}

void set_go_button(GoButton &button, bool held) {
    if (button.held != held) {
        button.held = held;
        key_event(button.key, held);
    }
}

void poll_go_input() {
    if (goInput < 0)
        return;
    input_event events[32];
    const ssize_t received = read(goInput, events, sizeof(events));
    for (ssize_t i = 0; i < received / static_cast<ssize_t>(sizeof(input_event)); ++i) {
        const auto &event = events[i];
        if (event.type == EV_SYN && event.code == SYN_DROPPED) {
            goInputDropped = true;
        } else if (goInputDropped && event.type == EV_SYN && event.code == SYN_REPORT) {
            unsigned char held[(KEY_MAX + 8) / 8]{};
            ioctl(goInput, EVIOCGKEY(sizeof(held)), held);
            for (auto &button : goButtons)
                set_go_button(button, (held[button.code / 8] >> (button.code % 8)) & 1);
            goInputDropped = false;
        } else if (!goInputDropped && event.type == EV_KEY && event.value != 2) {
            for (auto &button : goButtons)
                if (button.code == event.code)
                    set_go_button(button, event.value != 0);
        }
    }
}
#endif

void open_controller(int index) {
#ifdef QB64_GAMESTATION_GO
    const char *name = SDL_JoystickNameForIndex(index);
    if (goInput >= 0 && name && !std::strcmp(name, "agpio-keys"))
        return;
#endif
    if (auto *controller = SDL_GameControllerOpen(index))
        controllers.push_back(controller);
}

void close_controller(SDL_JoystickID id) {
    for (auto it = controllers.begin(); it != controllers.end(); ++it) {
        if (SDL_JoystickInstanceID(SDL_GameControllerGetJoystick(*it)) == id) {
            SDL_GameControllerClose(*it);
            controllers.erase(it);
            break;
        }
    }
}

void reshape_window() {
    if (reshape) {
        int drawableWidth, drawableHeight;
        SDL_GL_GetDrawableSize(window, &drawableWidth, &drawableHeight);
        if (drawableWidth > 0 && drawableHeight > 0)
            reshape(drawableWidth, drawableHeight);
    }
    redraw = true;
}

void handle_event(const SDL_Event &event) {
    switch (event.type) {
    case SDL_QUIT:
        qb64_sdl_close_requested();
        break;
    case SDL_WINDOWEVENT:
        switch (event.window.event) {
        case SDL_WINDOWEVENT_CLOSE: qb64_sdl_close_requested(); break;
        case SDL_WINDOWEVENT_EXPOSED:
        case SDL_WINDOWEVENT_SIZE_CHANGED: reshape_window(); break;
        case SDL_WINDOWEVENT_FOCUS_GAINED: qb64_sdl_focus_changed(true); break;
        case SDL_WINDOWEVENT_FOCUS_LOST: qb64_sdl_focus_changed(false); break;
        }
        break;
    case SDL_KEYDOWN:
    case SDL_KEYUP:
        key_event(event.key.keysym.sym, event.type == SDL_KEYDOWN);
        break;
    case SDL_CONTROLLERDEVICEADDED:
        open_controller(event.cdevice.which);
        break;
    case SDL_CONTROLLERDEVICEREMOVED:
        close_controller(event.cdevice.which);
        break;
    case SDL_CONTROLLERBUTTONDOWN:
    case SDL_CONTROLLERBUTTONUP:
        key_event(controller_key(event.cbutton.button), event.type == SDL_CONTROLLERBUTTONDOWN);
        break;
#ifdef DEPENDENCY_DEVICEINPUT
    case SDL_JOYDEVICEADDED:
    case SDL_JOYDEVICEREMOVED:
    case SDL_JOYAXISMOTION:
    case SDL_JOYBUTTONUP:
    case SDL_JOYBUTTONDOWN: {
        std::lock_guard<std::mutex> lock(gamepadMutex);
        gamepadEvents.push_back(event);
        break;
    }
#endif
    case SDL_MOUSEMOTION:
        if (const auto callback = event.motion.state ? motion : passiveMotion)
            callback(event.motion.x, event.motion.y);
        break;
    case SDL_MOUSEBUTTONDOWN:
    case SDL_MOUSEBUTTONUP:
        if (mouse && event.button.button <= SDL_BUTTON_RIGHT)
            mouse(event.button.button - 1, event.type == SDL_MOUSEBUTTONDOWN ? GLUT_DOWN : GLUT_UP,
                  event.button.x, event.button.y);
        break;
    case SDL_MOUSEWHEEL:
        if (wheel) {
            int x, y;
            SDL_GetMouseState(&x, &y);
            if (event.wheel.y)
                wheel(0, event.wheel.y, x, y);
        }
        break;
    }
}
}

#ifdef DEPENDENCY_DEVICEINPUT
std::vector<SDL_Event> qb64_sdl_gamepad_events() {
    std::vector<SDL_Event> events;
    std::lock_guard<std::mutex> lock(gamepadMutex);
    events.swap(gamepadEvents);
    return events;
}
#endif

void glutInit(int *, char **) {
    videoReady = SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER) == 0;
    if (!videoReady)
        video_error("SDL initialization failed");
    #ifdef QB64_GAMESTATION_GO
        open_go_input();
    #endif
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_ES);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 1);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 1);
}

void glutInitDisplayMode(unsigned mode) {
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, (mode & GLUT_DOUBLE) != 0);
    SDL_GL_SetAttribute(SDL_GL_DEPTH_SIZE, mode & GLUT_DEPTH ? 16 : 0);
    SDL_GL_SetAttribute(SDL_GL_RED_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_GREEN_SIZE, 8);
    SDL_GL_SetAttribute(SDL_GL_BLUE_SIZE, 8);
}

void glutInitWindowSize(int w, int h) {
    width = w;
    height = h;
}

void glutCreateWindow(const char *title) {
    Uint32 flags = SDL_WINDOW_OPENGL | SDL_WINDOW_RESIZABLE;
    const char *driver = SDL_GetCurrentVideoDriver();
    fixedDisplay = driver && (!SDL_strcasecmp(driver, "KMSDRM") || !SDL_strcasecmp(driver, "Android"));
    if (fixedDisplay)
        flags |= SDL_WINDOW_FULLSCREEN_DESKTOP;
    window = SDL_CreateWindow(title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, width, height, flags);
    if (!window)
        video_error("SDL window creation failed");
    context = SDL_GL_CreateContext(window);
    if (!context)
        video_error("OpenGL ES 1.1 context creation failed");
    SDL_GL_SetSwapInterval(1);

    #define QB64_GL_LOAD(name) \
        load_gl(qb64_gles::name, #name); \
        if (!qb64_gles::name) video_error("Missing OpenGL ES procedure " #name);
    QB64_SDL_GL_FUNCTIONS(QB64_GL_LOAD)
    #undef QB64_GL_LOAD

    nonPowerOfTwo = SDL_GL_ExtensionSupported("GL_OES_texture_npot") == SDL_TRUE;
    load_gl(blendFuncSeparate, "glBlendFuncSeparateOES");
    load_gl(glBindFramebufferEXT, "glBindFramebufferOES");
    load_gl(glDeleteFramebuffersEXT, "glDeleteFramebuffersOES");
    load_gl(glFramebufferTexture2DEXT, "glFramebufferTexture2DOES");
    load_gl(glGenFramebuffersEXT, "glGenFramebuffersOES");
    load_gl(glBindRenderbuffer, "glBindRenderbufferOES");
    load_gl(glDeleteRenderbuffers, "glDeleteRenderbuffersOES");
    load_gl(glFramebufferRenderbuffer, "glFramebufferRenderbufferOES");
    load_gl(glGenRenderbuffers, "glGenRenderbuffersOES");
    load_gl(glRenderbufferStorage, "glRenderbufferStorageOES");
    framebufferObjects = SDL_GL_ExtensionSupported("GL_OES_framebuffer_object") &&
        glBindFramebufferEXT && glDeleteFramebuffersEXT && glFramebufferTexture2DEXT &&
        glGenFramebuffersEXT && glBindRenderbuffer && glDeleteRenderbuffers &&
        glFramebufferRenderbuffer && glGenRenderbuffers && glRenderbufferStorage;
}

bool qb64_sdl_framebuffer_objects() { return framebufferObjects; }
bool qb64_sdl_fixed_display() { return fixedDisplay; }

void gluPerspective(GLfloat fov, GLfloat aspect, GLfloat nearPlane, GLfloat farPlane) {
    const GLfloat halfHeight = nearPlane * std::tan(fov * 0.00872664626f);
    const GLfloat halfWidth = halfHeight * aspect;
    qb64_gles::glFrustumf(-halfWidth, halfWidth, -halfHeight, halfHeight, nearPlane, farPlane);
}

void qb64_sdl_blend_func_separate(GLenum src, GLenum dst, GLenum srcAlpha, GLenum dstAlpha) {
    if (blendFuncSeparate && SDL_GL_ExtensionSupported("GL_OES_blend_func_separate"))
        blendFuncSeparate(src, dst, srcAlpha, dstAlpha);
    else
        qb64_gles::glBlendFunc(src, dst);
}

void qb64_sdl_texture_image(int w, int h, const void *bgra) {
    if (!nonPowerOfTwo && ((w & (w - 1)) || (h & (h - 1)))) {
        // Let QB64's existing upload code expand this to power-of-two dimensions.
        qb64_gles::glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, -1, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
        return;
    }
    static std::vector<Uint32> rgba;
    const auto *source = static_cast<const Uint32 *>(bgra);
    if (source) {
        rgba.resize(static_cast<size_t>(w) * h);
        for (size_t i = 0; i < rgba.size(); ++i) {
            const auto pixel = source[i];
            rgba[i] = (pixel & 0xff00ff00u) | ((pixel & 0xffu) << 16) | ((pixel >> 16) & 0xffu);
        }
    }
    qb64_gles::glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE,
                            source ? rgba.data() : nullptr);
}

void qb64_sdl_init_working_directory() {
#ifdef __ANDROID__
    const char *directory = SDL_AndroidGetInternalStoragePath();
    if (!directory || chdir(directory))
        video_error("Android app data directory is unavailable");
#else
    // GameStation Go's launcher may start the executable from a RAM directory.
    // The launch script sets the working directory to the game's data directory.
    SDL_SetMainReady();
#endif
}

int glutGet(int item) {
    int x = 0, y = 0;
    switch (item) {
    case GLUT_DISPLAY_MODE_POSSIBLE: return videoReady;
    case GLUT_WINDOW_X:
    case GLUT_WINDOW_Y:
        SDL_GetWindowPosition(window, &x, &y);
        return item == GLUT_WINDOW_X ? x : y;
    case GLUT_WINDOW_WIDTH:
    case GLUT_WINDOW_HEIGHT:
        SDL_GL_GetDrawableSize(window, &x, &y);
        return item == GLUT_WINDOW_WIDTH ? x : y;
    case GLUT_SCREEN_WIDTH:
    case GLUT_SCREEN_HEIGHT: {
        SDL_DisplayMode mode{};
        SDL_GetDesktopDisplayMode(0, &mode);
        return item == GLUT_SCREEN_WIDTH ? mode.w : mode.h;
    }
    default: return 0;
    }
}

int glutGetModifiers() {
    const auto keys = SDL_GetModState();
    return (keys & KMOD_SHIFT ? GLUT_ACTIVE_SHIFT : 0) |
        (keys & KMOD_CTRL ? GLUT_ACTIVE_CTRL : 0) |
        (keys & KMOD_ALT ? GLUT_ACTIVE_ALT : 0);
}

void glutMainLoop() {
    reshape_window();
    while (true) {
        SDL_Event event;
        while (SDL_PollEvent(&event))
            handle_event(event);
#ifdef QB64_GAMESTATION_GO
        poll_go_input();
#endif
        if (idle)
            idle();
        const Uint32 now = SDL_GetTicks();
        for (size_t i = 0; i < timers.size();) {
            if (SDL_TICKS_PASSED(now, timers[i].time)) {
                const auto timer = timers[i];
                timers.erase(timers.begin() + i);
                timer.callback(timer.value);
            } else {
                ++i;
            }
        }
        if (redraw && display) {
            redraw = false;
            display();
        }
        SDL_Delay(1);
    }
}

int glutGetWindow() { return window ? 1 : 0; }
void glutSetWindow(int) {}
void glutFullScreen() {
    if (!fixedDisplay)
        SDL_SetWindowFullscreen(window, SDL_WINDOW_FULLSCREEN_DESKTOP);
}
void glutGameModeString(const char *) {}
int glutGameModeGet(int item) { return item == GLUT_GAME_MODE_POSSIBLE; }
void glutEnterGameMode() { glutFullScreen(); }
void glutLeaveGameMode() { SDL_SetWindowFullscreen(window, 0); }
void glutPostRedisplay() { redraw = true; }
void glutSwapBuffers() { SDL_GL_SwapWindow(window); }
void glutDisplayFunc(void (*cb)()) { display = cb; }
void glutIdleFunc(void (*cb)()) { idle = cb; }
void glutTimerFunc(unsigned ms, void (*cb)(int), int value) { timers.push_back({SDL_GetTicks() + ms, cb, value}); }
void glutKeyboardFunc(void (*cb)(unsigned char, int, int)) { keyboard = cb; }
void glutKeyboardUpFunc(void (*cb)(unsigned char, int, int)) { keyboardUp = cb; }
void glutSpecialFunc(void (*cb)(int, int, int)) { special = cb; }
void glutSpecialUpFunc(void (*cb)(int, int, int)) { specialUp = cb; }
void glutMouseFunc(void (*cb)(int, int, int, int)) { mouse = cb; }
void glutMouseWheelFunc(void (*cb)(int, int, int, int)) { wheel = cb; }
void glutMotionFunc(void (*cb)(int, int)) { motion = cb; }
void glutPassiveMotionFunc(void (*cb)(int, int)) { passiveMotion = cb; }
void glutReshapeFunc(void (*cb)(int, int)) { reshape = cb; }
void glutSetWindowTitle(const char *title) { SDL_SetWindowTitle(window, title); }
void glutPositionWindow(int x, int y) { SDL_SetWindowPosition(window, x, y); }
void glutReshapeWindow(int w, int h) { SDL_SetWindowSize(window, w, h); }
void glutSetCursor(int cursor) { SDL_ShowCursor(cursor != GLUT_CURSOR_NONE); }
void glutWarpPointer(int x, int y) { SDL_WarpMouseInWindow(window, x, y); }
void glutShowWindow() { SDL_ShowWindow(window); }
void glutHideWindow() { SDL_HideWindow(window); }
void glutIconifyWindow() { SDL_MinimizeWindow(window); }
