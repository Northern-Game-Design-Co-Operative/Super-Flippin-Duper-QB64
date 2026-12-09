#pragma once

#include <SDL.h>
#include <SDL_opengles.h>
#include <GLES/glext.h>
#include <vector>

// Use the GLES implementation that SDL loaded for the current EGL display.
// The Go can ship vendor GLES libraries with different linker names.
#define QB64_SDL_GL_FUNCTIONS(X) \
    X(glAlphaFunc) \
    X(glBindTexture) \
    X(glBlendFunc) \
    X(glClear) \
    X(glClearColor) \
    X(glColor4f) \
    X(glCullFace) \
    X(glDeleteTextures) \
    X(glDepthMask) \
    X(glDisable) \
    X(glDisableClientState) \
    X(glDrawArrays) \
    X(glEnable) \
    X(glEnableClientState) \
    X(glFrontFace) \
    X(glFrustumf) \
    X(glGenTextures) \
    X(glGetError) \
    X(glLoadIdentity) \
    X(glMatrixMode) \
    X(glOrthof) \
    X(glScalef) \
    X(glTexCoordPointer) \
    X(glTexImage2D) \
    X(glTexParameterf) \
    X(glTexParameteri) \
    X(glTranslatef) \
    X(glVertexPointer) \
    X(glViewport)

namespace qb64_gles {
#define QB64_GL_DECLARE(name) extern decltype(&::name) name;
QB64_SDL_GL_FUNCTIONS(QB64_GL_DECLARE)
#undef QB64_GL_DECLARE
}
#ifndef QB64_SDL_BACKEND_IMPLEMENTATION
#define glAlphaFunc qb64_gles::glAlphaFunc
#define glBindTexture qb64_gles::glBindTexture
#define glBlendFunc qb64_gles::glBlendFunc
#define glClear qb64_gles::glClear
#define glClearColor qb64_gles::glClearColor
#define glColor4f qb64_gles::glColor4f
#define glCullFace qb64_gles::glCullFace
#define glDeleteTextures qb64_gles::glDeleteTextures
#define glDepthMask qb64_gles::glDepthMask
#define glDisable qb64_gles::glDisable
#define glDisableClientState qb64_gles::glDisableClientState
#define glDrawArrays qb64_gles::glDrawArrays
#define glEnable qb64_gles::glEnable
#define glEnableClientState qb64_gles::glEnableClientState
#define glFrontFace qb64_gles::glFrontFace
#define glGenTextures qb64_gles::glGenTextures
#define glGetError qb64_gles::glGetError
#define glLoadIdentity qb64_gles::glLoadIdentity
#define glMatrixMode qb64_gles::glMatrixMode
#define glScalef qb64_gles::glScalef
#define glTexCoordPointer qb64_gles::glTexCoordPointer
#define glTexImage2D qb64_gles::glTexImage2D
#define glTexParameterf qb64_gles::glTexParameterf
#define glTexParameteri qb64_gles::glTexParameteri
#define glTranslatef qb64_gles::glTranslatef
#define glVertexPointer qb64_gles::glVertexPointer
#define glViewport qb64_gles::glViewport
#endif

#define glOrtho qb64_gles::glOrthof
inline void gluOrtho2D(GLfloat left, GLfloat right, GLfloat bottom, GLfloat top) {
    qb64_gles::glOrthof(left, right, bottom, top, -1.0f, 1.0f);
}
void gluPerspective(GLfloat fov, GLfloat aspect, GLfloat nearPlane, GLfloat farPlane);

// The QB64 scheduler and input code call the same small window interface
// as the desktop FreeGLUT backend.
enum {
    GLUT_KEY_F1 = 1, GLUT_KEY_F2, GLUT_KEY_F3, GLUT_KEY_F4, GLUT_KEY_F5,
    GLUT_KEY_F6, GLUT_KEY_F7, GLUT_KEY_F8, GLUT_KEY_F9, GLUT_KEY_F10,
    GLUT_KEY_F11, GLUT_KEY_F12,
    GLUT_KEY_LEFT = 100, GLUT_KEY_UP, GLUT_KEY_RIGHT, GLUT_KEY_DOWN,
    GLUT_KEY_PAGE_UP, GLUT_KEY_PAGE_DOWN, GLUT_KEY_HOME, GLUT_KEY_END,
    GLUT_KEY_INSERT
};
enum {
    GLUT_WINDOW_X, GLUT_WINDOW_Y, GLUT_WINDOW_WIDTH, GLUT_WINDOW_HEIGHT,
    GLUT_WINDOW_BORDER_WIDTH, GLUT_WINDOW_HEADER_HEIGHT, GLUT_SCREEN_WIDTH,
    GLUT_SCREEN_HEIGHT, GLUT_DISPLAY_MODE_POSSIBLE, GLUT_GAME_MODE_POSSIBLE
};
enum {
    GLUT_CURSOR_NONE, GLUT_CURSOR_CROSSHAIR, GLUT_CURSOR_CYCLE,
    GLUT_CURSOR_HELP, GLUT_CURSOR_INFO, GLUT_CURSOR_LEFT_ARROW,
    GLUT_CURSOR_LEFT_RIGHT, GLUT_CURSOR_TEXT, GLUT_CURSOR_TOP_LEFT_CORNER,
    GLUT_CURSOR_TOP_RIGHT_CORNER, GLUT_CURSOR_UP_DOWN, GLUT_CURSOR_WAIT
};
enum { GLUT_ACTIVE_SHIFT = 1, GLUT_ACTIVE_CTRL = 2, GLUT_ACTIVE_ALT = 4 };
enum { GLUT_RGB = 0, GLUT_DOUBLE = 2, GLUT_DEPTH = 16, GLUT_DOWN = 0, GLUT_UP = 1 };

void glutInit(int *, char **);
void glutInitDisplayMode(unsigned mode);
void glutInitWindowSize(int width, int height);
void glutCreateWindow(const char *title);
int glutGet(int property);
int glutGetModifiers();
int glutGetWindow();
void glutSetWindow(int window);
void glutFullScreen();
void glutGameModeString(const char *mode);
int glutGameModeGet(int property);
void glutEnterGameMode();
void glutLeaveGameMode();
void glutPostRedisplay();
void glutSwapBuffers();
void glutMainLoop();
void glutDisplayFunc(void (*callback)());
void glutIdleFunc(void (*callback)());
void glutTimerFunc(unsigned milliseconds, void (*callback)(int), int value);
void glutKeyboardFunc(void (*callback)(unsigned char, int, int));
void glutKeyboardUpFunc(void (*callback)(unsigned char, int, int));
void glutSpecialFunc(void (*callback)(int, int, int));
void glutSpecialUpFunc(void (*callback)(int, int, int));
void glutMouseFunc(void (*callback)(int, int, int, int));
void glutMouseWheelFunc(void (*callback)(int, int, int, int));
void glutMotionFunc(void (*callback)(int, int));
void glutPassiveMotionFunc(void (*callback)(int, int));
void glutReshapeFunc(void (*callback)(int, int));
void glutSetWindowTitle(const char *title);
void glutPositionWindow(int x, int y);
void glutReshapeWindow(int width, int height);
void glutSetCursor(int cursor);
void glutWarpPointer(int x, int y);
void glutShowWindow();
void glutHideWindow();
void glutIconifyWindow();

bool qb64_sdl_framebuffer_objects();
bool qb64_sdl_fixed_display();
void qb64_sdl_blend_func_separate(GLenum src, GLenum dst, GLenum srcAlpha, GLenum dstAlpha);
void qb64_sdl_texture_image(int width, int height, const void *bgra);
void qb64_sdl_init_working_directory();
[[noreturn]] void qb64_sdl_exit(int code);
void qb64_sdl_check_exit();
#ifdef DEPENDENCY_DEVICEINPUT
std::vector<SDL_Event> qb64_sdl_gamepad_events();
#endif

extern PFNGLBINDFRAMEBUFFEROESPROC glBindFramebufferEXT;
extern PFNGLDELETEFRAMEBUFFERSOESPROC glDeleteFramebuffersEXT;
extern PFNGLFRAMEBUFFERTEXTURE2DOESPROC glFramebufferTexture2DEXT;
extern PFNGLGENFRAMEBUFFERSOESPROC glGenFramebuffersEXT;
extern PFNGLBINDRENDERBUFFEROESPROC glBindRenderbuffer;
extern PFNGLDELETERENDERBUFFERSOESPROC glDeleteRenderbuffers;
extern PFNGLFRAMEBUFFERRENDERBUFFEROESPROC glFramebufferRenderbuffer;
extern PFNGLGENRENDERBUFFERSOESPROC glGenRenderbuffers;
extern PFNGLRENDERBUFFERSTORAGEOESPROC glRenderbufferStorage;

#define GL_FRAMEBUFFER GL_FRAMEBUFFER_OES
#define GL_COLOR_ATTACHMENT0 GL_COLOR_ATTACHMENT0_OES
#define GL_DEPTH_ATTACHMENT GL_DEPTH_ATTACHMENT_OES
#define GL_RENDERBUFFER GL_RENDERBUFFER_OES
#define GL_DEPTH_COMPONENT16 GL_DEPTH_COMPONENT16_OES
