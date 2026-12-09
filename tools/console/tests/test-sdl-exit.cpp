// Exercise an exit request during a texture upload, without a display or GLES.
#include "../../../internal/c/libqb/sdl_backend.cpp"

#include <cassert>
#include <csignal>
#include <sys/wait.h>
#include <thread>

void qb64_sdl_focus_changed(bool) {}
void qb64_sdl_close_requested() {}
bool qb64_sdl_modifier_event(SDL_Keycode, bool) { return false; }

static std::thread::id videoThread;
static bool uploadFinished;
static int requestedStatus;
static int completionPipe;
static bool contextDeleted, windowDestroyed, sdlQuit;

// Interpose cleanup to verify it runs after upload, on the video thread, in order.
void SDL_GL_DeleteContext(SDL_GLContext value) {
    assert(uploadFinished && std::this_thread::get_id() == videoThread);
    assert(value == reinterpret_cast<SDL_GLContext>(2));
    contextDeleted = true;
}
void SDL_DestroyWindow(SDL_Window *value) {
    assert(contextDeleted && value == reinterpret_cast<SDL_Window *>(1));
    windowDestroyed = true;
}
void SDL_Quit() {
    assert(windowDestroyed);
    sdlQuit = true;
}

static void exiting() {
    if (!uploadFinished || !sdlQuit || std::this_thread::get_id() != videoThread)
        std::_Exit(90);
    const char done = 'Y';
    if (write(completionPipe, &done, 1) != 1)
        std::_Exit(91);
}

static void upload(GLenum, GLint, GLint, GLsizei width, GLsizei height,
                   GLint, GLenum, GLenum, const void *pixels) {
    std::thread([] { qb64_sdl_exit(requestedStatus); }).detach();
    while (!exitRequested.load(std::memory_order_acquire))
        std::this_thread::yield();
    // The scheduler has requested exit, but the borrowed texture memory must
    // remain valid until the driver finishes reading every pixel.
    SDL_Delay(20);
    const auto *rgba = static_cast<const Uint32 *>(pixels);
    for (int i = 0; i < width * height; ++i)
        assert(rgba[i] == 0xff563412u);
    uploadFinished = true;
}

static void verify_exit(int status) {
    int pipeEnds[2];
    assert(pipe(pipeEnds) == 0);
    const pid_t child = fork();
    assert(child >= 0);
    if (!child) {
        alarm(5);
        close(pipeEnds[0]);
        completionPipe = pipeEnds[1];
        videoThread = std::this_thread::get_id();
        requestedStatus = status;
        videoReady = true;
        window = reinterpret_cast<SDL_Window *>(1);
        context = reinterpret_cast<SDL_GLContext>(2);
        std::atexit(exiting);
        nonPowerOfTwo = true;
        qb64_gles::glTexImage2D = upload;
        std::vector<Uint32> bgra(640 * 360, 0xff123456u);
        qb64_sdl_texture_image(640, 360, bgra.data());
        // The real loop must honor the request before polling another frame.
        glutMainLoop();
        std::_Exit(92);
    }
    close(pipeEnds[1]);
    char done = 0;
    assert(read(pipeEnds[0], &done, 1) == 1 && done == 'Y');
    close(pipeEnds[0]);
    int result;
    assert(waitpid(child, &result, 0) == child);
    assert(WIFEXITED(result) && WEXITSTATUS(result) == status);
}

int main() {
    verify_exit(0);
    verify_exit(37);
    std::puts("SDL shutdown regression checks passed");
}
