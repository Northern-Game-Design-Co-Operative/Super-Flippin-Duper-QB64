// Synthetic kernel input only: this does not test mechanical switches or sensors.
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int emit(int fd, int type, int code, int value) {
    struct input_event events[2] = {
        {.type=type, .code=code, .value=value}, {.type=EV_SYN, .code=SYN_REPORT}
    };
    return write(fd, events, sizeof(events)) == sizeof(events) ? 0 : -1;
}
static int tap(int fd, int code) {
    if (emit(fd, EV_KEY, code, 1)) return 1;
    usleep(90000);
    int result=emit(fd, EV_KEY, code, 0);
    usleep(90000);
    return result;
}
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    int fd=open("/dev/input/event1", O_RDWR | O_CLOEXEC);
    char name[64]={0};
    if (fd < 0 || ioctl(fd, EVIOCGNAME(sizeof(name)), name)<0 || strcmp(name,"agpio-keys")) return 3;
    if (!strcmp(argv[1],"a")) return tap(fd,BTN_EAST);
    if (!strcmp(argv[1],"b")) return tap(fd,BTN_NORTH);
    if (!strcmp(argv[1],"down")) return tap(fd,KEY_DOWN);
    if (!strcmp(argv[1],"up")) return tap(fd,KEY_UP);
    if (!strcmp(argv[1],"home")) return tap(fd,KEY_HOME);
    if (strcmp(argv[1],"suite")) return 2;
    unsigned char bits[(KEY_MAX+8)/8]={0};
    if (ioctl(fd,EVIOCGBIT(EV_KEY,sizeof(bits)),bits)<0) return 4;
    const int codes[]={KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,BTN_EAST,BTN_NORTH,BTN_WEST,BTN_SOUTH,
        BTN_C,BTN_Z,BTN_TL2,BTN_TR2,BTN_TL,BTN_TR,KEY_Q,BTN_MODE,
        KEY_KP7,KEY_KP8,KEY_KP9,KEY_KP4,KEY_KP5,KEY_KP6,KEY_KP1,KEY_KP2,KEY_KP3,KEY_KP0,KEY_9,KEY_0};
    for (unsigned i=0;i<sizeof(codes)/sizeof(*codes);++i)
        if (!(bits[codes[i]/8] & (1<<(codes[i]%8)))) return 5;
    // Simultaneous mapped movement/fire, plus a raw joystick axis and button.
    struct input_absinfo axis;
    if (ioctl(fd,EVIOCGABS(ABS_X),&axis)<0) return 6;
    int original=axis.value;
    emit(fd,EV_ABS,ABS_X,axis.maximum);
    emit(fd,EV_KEY,KEY_UP,1); emit(fd,EV_KEY,BTN_EAST,1); emit(fd,EV_KEY,BTN_NORTH,1);
    usleep(700000);
    emit(fd,EV_KEY,KEY_UP,0); emit(fd,EV_KEY,BTN_EAST,0); emit(fd,EV_KEY,BTN_NORTH,0);
    emit(fd,EV_ABS,ABS_X,original);
    usleep(200000);
    for (unsigned i=0;i<sizeof(codes)/sizeof(*codes);++i) if(tap(fd,codes[i])) return 7;
    emit(fd,EV_REL,REL_X,-3); usleep(250000); emit(fd,EV_REL,REL_X,3); usleep(250000);
    close(fd);
    puts("Synthetic agpio buttons/keypad/spinner and raw axis sequence completed.");
    return 0;
}
