/* Verify the smoke game's actual framebuffer, including BGRA -> RGBA conversion. */
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <stdio.h>

int main(void) {
    Display *display = XOpenDisplay(NULL);
    if (!display)
        return 2;
    const Window root = DefaultRootWindow(display);
    XWindowAttributes attributes;
    if (!XGetWindowAttributes(display, root, &attributes)) {
        XCloseDisplay(display);
        return 2;
    }
    XImage *image = XGetImage(display, root, 0, 0, attributes.width, attributes.height,
                             AllPlanes, ZPixmap);
    if (!image) {
        XCloseDisplay(display);
        return 3;
    }
    unsigned int foreground = 0, background = 0;
    for (int y = 0; y < image->height; ++y) {
        for (int x = 0; x < image->width; ++x) {
            const unsigned long color = XGetPixel(image, x, y) & 0xffffff;
            foreground += color == 0xfa461e;
            background += color == 0x0e1625;
        }
    }
    printf("Smoke pixels: %u foreground, %u background\n", foreground, background);
    XDestroyImage(image);
    XCloseDisplay(display);
    return foreground >= 600 && background >= 5000 ? 0 : 1;
}
