#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d /tmp/qb64.XXXXXX)
cleanup() {
    rm -f -- "$work/game"
    rmdir -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' HUP TERM
cp -- "$root/game" "$work/game"
chmod u+x -- "$work/game"
if [ -d "$root/assets" ]; then
    cd -- "$root/assets"
else
    cd -- "$root"
fi
SDL_VIDEODRIVER=${SDL_VIDEODRIVER:-KMSDRM} "$work/game" "$@"
