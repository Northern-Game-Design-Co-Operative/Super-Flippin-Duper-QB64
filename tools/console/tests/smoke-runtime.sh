#!/usr/bin/env bash
# Execute a previously built sdl-linux smoke game and verify its rendered pixels.
set -euo pipefail
if [[ $# -lt 1 || $# -gt 2 || ! -f $1 || ( $# == 2 && ! -d $2 ) ]]; then
    echo "Usage: bash tools/console/tests/smoke-runtime.sh PATH/TO/SMOKE/game [ASSETS_DIRECTORY]" >&2
    exit 2
fi
game=$(realpath -- "$1")
tests=$(cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d /tmp/qb64-runtime-test.XXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/runtime"
if [[ $# == 2 ]]; then
    cp -R -- "$2/." "$work/runtime/"
fi
cc -Wall -Wextra -Werror "$tests/check-sdl-output.c" -lX11 -o "$work/check-output"
xvfb-run -a -s '-screen 0 1024x768x24' bash -s -- "$game" "$work" <<'CHECK'
set -euo pipefail
game=$1
checker="$2/check-output"
cd -- "$2/runtime"
SDL_VIDEODRIVER=x11 LIBGL_ALWAYS_SOFTWARE=1 timeout 12 "$game" --smoke >program.log 2>&1 &
job=$!
trap 'kill "$job" 2>/dev/null || :; wait "$job" 2>/dev/null || :' EXIT
pixels=1
for ((attempt = 0; attempt < 15; ++attempt)); do
    if "$checker" >pixels.log; then
        pixels=0
        break
    fi
    sleep 0.1
done
status=0
wait "$job" || status=$?
trap - EXIT
cat pixels.log
if ((status)); then
    cat program.log >&2
    echo "Smoke game failed with exit code $status" >&2
    exit "$status"
fi
test "$pixels" = 0
test -s smoke-ok.txt
tr -d '\r' <smoke-ok.txt | grep -Fx 'Rendered QB64 frames'
echo 'Native SDL smoke: rendered pixels and BASIC completion marker passed.'
CHECK
