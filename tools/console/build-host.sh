#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
cd "$root"

for package in gl glu x11; do
    if ! pkg-config --exists "$package"; then
        printf 'Missing host development package: %s (pkg-config).\n' "$package" >&2
        exit 1
    fi
done

# Bootstrap from the C++ files shipped with upstream QB64 without invoking
# the interactive desktop installer or changing the system configuration.
mkdir -p internal/temp
cp internal/source/* internal/temp/
(
    cd internal/c
    g++ -w -DFREEGLUT_STATIC -DDEPENDENCY_LOADFONT -c libqb.cpp -o libqb/os/lnx/libqb_setup.o
    g++ -w -c parts/video/font/ttf/src/freetypeamalgam.c -o parts/video/font/ttf/os/lnx/src.o
    (cd parts/core/os/lnx && sed 's/\r$//' setup_build.sh | bash)
    g++ -no-pie -w -DFREEGLUT_STATIC qbx.cpp libqb/os/lnx/libqb_setup.o \
        parts/video/font/ttf/os/lnx/src.o parts/core/os/lnx/src.a \
        -lGL -lGLU -lX11 -lpthread -ldl -lrt -o ../../qb64
)
