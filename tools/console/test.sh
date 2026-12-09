#!/usr/bin/env bash
# Fast packaging/launcher regressions; optional native SDL input harness.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
case "${1:-}" in
    '') ;;
    --runtime) ;;
    *) echo "Usage: bash tools/console/test.sh [--runtime]" >&2; exit 2 ;;
esac
export PYTHONDONTWRITEBYTECODE=1
python3 -m unittest discover -s "$root/tools/console/tests" -p 'test_*.py' -v
if [[ ${1:-} == --runtime ]]; then
    work=$(mktemp -d /tmp/qb64-input-test.XXXXXX)
    trap 'rm -rf -- "$work"' EXIT
    read -r -a sdl_cflags <<<"$(pkg-config --cflags sdl2)"
    read -r -a sdl_libs <<<"$(pkg-config --libs sdl2)"
    g++ -std=c++11 "${sdl_cflags[@]}" "$root/tools/console/tests/test-sdl-input.cpp" \
        "${sdl_libs[@]}" -o "$work/input-test"
    "$work/input-test"
    g++ -std=c++11 "${sdl_cflags[@]}" "$root/tools/console/tests/test-sdl-controls.cpp" \
        "${sdl_libs[@]}" -o "$work/controls-test"
    "$work/controls-test"
    for options in 0,0,20,25,0 1,0,1,25,0 1,0,20,25,0 1,0,60,8,0 1,1,1,25,0 1,1,20,25,0 1,1,60,8,0 1,0,20,25,350 1,1,20,25,350; do
        g++ -std=c++11 "${sdl_cflags[@]}" "-DQB64_DPAD_OPTIONS=$options" "$root/tools/console/tests/test-sdl-dpad.cpp" \
            "${sdl_libs[@]}" -o "$work/dpad-test"
        "$work/dpad-test"
    done
    for mode in 0 2 3; do
        g++ -std=c++11 "${sdl_cflags[@]}" -DPOINTER_MODE="$mode" "$root/tools/console/tests/test-sdl-pointer.cpp" \
            "${sdl_libs[@]}" -o "$work/pointer-test"
        "$work/pointer-test"
    done
    g++ -std=c++11 -pthread "${sdl_cflags[@]}" "$root/tools/console/tests/test-sdl-exit.cpp" \
        "${sdl_libs[@]}" -o "$work/exit-test"
    "$work/exit-test"
fi
