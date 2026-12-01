#include <dirent.h>
#include <drm.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>

static int parse_fd(const char *value) {
    char *end;
    errno = 0;
    long fd = strtol(value, &end, 10);
    return errno || end == value || *end || fd < 3 || fd > INT_MAX ? -1 : (int)fd;
}

static int is_card(int fd, dev_t device) {
    struct stat info;
    return fd >= 3 && fstat(fd, &info) == 0 && S_ISCHR(info.st_mode) && info.st_rdev == device;
}

static int drm_call(int fd, unsigned long request, void *value) {
    int result;
    do {
        result = ioctl(fd, request, value);
    } while (result < 0 && errno == EINTR);
    return result;
}

static int has_master(int fd) {
    // The kernel checks master permission before looking up the invalid magic 0.
    struct drm_auth auth = {0};
    if (drm_call(fd, DRM_IOCTL_AUTH_MAGIC, &auth) < 0) {
        if (errno == EINVAL)
            return 1;
        if (errno == EACCES || errno == EPERM)
            return 0;
    }
    perror("Query inherited DRM master");
    return -1;
}

int main(int argc, char **argv) {
    const int release = argc == 2 && strcmp(argv[1], "release") == 0;
    const int restore = argc == 3 && strcmp(argv[1], "restore") == 0;
    if (!release && !restore) {
        fprintf(stderr, "Usage: go-display release | restore FD\n");
        return 2;
    }

    struct stat card;
    if (stat("/dev/dri/card0", &card) != 0 || !S_ISCHR(card.st_mode)) {
        fprintf(stderr, "Cannot identify the GameStation Go display device\n");
        return 1;
    }
    if (restore) {
        const int fd = parse_fd(argv[2]);
        if (!is_card(fd, card.st_rdev) || drm_call(fd, DRM_IOCTL_SET_MASTER, NULL) != 0 ||
                has_master(fd) != 1) {
            fprintf(stderr, "Cannot restore the inherited GameStation Go display\n");
            return 1;
        }
        fprintf(stderr, "Restored launcher display ownership (fd %d)\n", fd);
        return 0;
    }

    DIR *descriptors = opendir("/proc/self/fd");
    if (!descriptors) {
        perror("List inherited display descriptors");
        return 1;
    }
    int result = 0;
    struct dirent *entry;
    while ((entry = readdir(descriptors))) {
        const int fd = parse_fd(entry->d_name);
        if (!is_card(fd, card.st_rdev))
            continue;
        const int master = has_master(fd);
        if (master == 0)
            continue;
        if (master < 0 || drm_call(fd, DRM_IOCTL_DROP_MASTER, NULL) != 0) {
            perror("Release launcher DRM master");
            result = 1;
        } else if (printf("%d\n", fd) < 0 || fflush(stdout) != 0) {
            drm_call(fd, DRM_IOCTL_SET_MASTER, NULL);
            result = 1;
        } else {
            fprintf(stderr, "Released launcher display ownership (fd %d)\n", fd);
        }
        break;
    }
    closedir(descriptors);
    return result;
}
