#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
game_executable=game
go_key_mode=21
go_light_values=automatic
go_sys_root=${QB64_GO_SYS_ROOT:-/sys}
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
    if [ -f "$work/control-state" ]; then
        while IFS= read -r node && IFS= read -r value; do
            printf '%s\n' "$value" > "$node" || status=1
        done < "$work/control-state"
        rm -f -- "$work/control-state"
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

# The keypad and spinner share a firmware mode. Trackball activation is tied
# to LED 13. Restore the caller's mode/lights even when the game fails.
set_control() {
    node=$1
    value=$2
    if [ -f "$node" ]; then
        previous=$(cat "$node")
        case "$previous" in ''|*[!0-9-]*) echo "Cannot save GSG control state: $node" >&2; exit 1 ;; esac
        printf '%s\n%s\n' "$node" "$previous" >> "$work/control-state"
        printf '%s\n' "$value" > "$node"
    fi
}
set_control "$go_sys_root/devices/platform/usb_control/key_mode" "$go_key_mode"
led=1
if [ "$go_light_values" != automatic ]; then
    # Values are generated from the validated profile; preserve game arguments.
    for brightness in $go_light_values; do
        set_control "$go_sys_root/class/leds/key_led$led/brightness" "$brightness"
        led=$((led + 1))
    done
fi
# Fallback for an unpackaged developer launcher. Published games always carry
# all 23 resolved Smart Light values above.
while [ "$led" -le 23 ]; do
    brightness=255
    if [ "$go_key_mode" = 25 ] && [ "$led" -le 12 ]; then brightness=0; fi
    if [ "$go_key_mode" = 21 ] && [ "$led" -eq 14 ]; then brightness=0; fi
    set_control "$go_sys_root/class/leds/key_led$led/brightness" "$brightness"
    led=$((led + 1))
done
cp -- "$root/$game_executable" "$work/game"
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
