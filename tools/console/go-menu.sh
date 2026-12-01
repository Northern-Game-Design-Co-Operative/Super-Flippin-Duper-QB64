# Source this from the community firmware's existing start_local_sd_custom.sh.
case "$GAME_PATH" in
    /sdcard/games/superflippinduperqb64/*.qb64|/mnt/sdcard/games/superflippinduperqb64/*.qb64)
        CUSTOM_EXEC=1
        (
            qb64_id=$(cat -- "$4") || exit 1
            qb64_id=${qb64_id%"$(printf '\r')"}
            case "$qb64_id" in
                ''|*[!a-zA-Z0-9_-]*) exit 1 ;;
            esac
            qb64_game="/sdcard/bin/super-flippin-duper-qb64/$qb64_id"
            [ -f "$qb64_game/launch.sh" ] || exit 1
            sh "$qb64_game/launch.sh" > "$qb64_game/last-run.log" 2>&1
        )
        ;;
esac
