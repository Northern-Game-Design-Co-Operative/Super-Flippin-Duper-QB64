#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
work=$(mktemp -d /tmp/qb64.XXXXXX)
player=
display_owner=
cleanup() {
    status=$?
    trap - EXIT
    trap '' HUP INT TERM
    if [ -n "$player" ]; then
        kill -TERM "$player" 2>/dev/null || :
        wait "$player" || :
    fi
    if [ -n "$display_owner" ]; then
        "$work/go-display" restore "$display_owner" || status=1
    fi
    rm -f -- "$work/game" "$work/go-display"
    rmdir -- "$work"
    exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' HUP TERM
cp -- "$root/game" "$work/game"
chmod u+x -- "$work/game"
driver=${SDL_VIDEODRIVER:-KMSDRM}
if [ "$driver" = KMSDRM ]; then
    cp -- "$root/go-display" "$work/go-display"
    chmod u+x -- "$work/go-display"
    display_owner=$("$work/go-display" release)
fi
if [ -d "$root/assets" ]; then
    cd -- "$root/assets"
else
    cd -- "$root"
fi
SDL_VIDEODRIVER="$driver" "$work/game" "$@" &
player=$!
status=0
wait "$player" || status=$?
player=
exit "$status"
