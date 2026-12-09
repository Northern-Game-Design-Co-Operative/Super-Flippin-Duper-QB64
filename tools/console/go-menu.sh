# Source this from the community firmware's existing start_local_sd_custom.sh.
case "$GAME_PATH" in
    /sdcard/games/superflippinduperqb64/*.qb64|/mnt/sdcard/games/superflippinduperqb64/*.qb64)
        CUSTOM_EXEC=1
        (
            qb64_root=/sdcard/bin/super-flippin-duper-qb64
            qb64_menu_log="$qb64_root/last-launch.log"
            printf '[%s] Menu entry: %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$4" > "$qb64_menu_log" || :

            qb64_log() {
                printf '%s\n' "$1" >> "$qb64_menu_log" || :
            }

            qb64_id=$(cat -- "$4") || {
                qb64_log 'Could not read the .qb64 menu entry.'
                exit 1
            }
            # Windows editors may add a UTF-8 BOM and use CRLF.
            qb64_id=${qb64_id#"$(printf '\357\273\277')"}
            qb64_id=${qb64_id%"$(printf '\r')"}
            case "$qb64_id" in
                ''|*[!a-zA-Z0-9_-]*)
                    qb64_log 'Invalid game ID. The .qb64 file must contain only the game folder name.'
                    exit 1
                    ;;
            esac
            qb64_game="$qb64_root/$qb64_id"
            if [ ! -f "$qb64_game/launch.sh" ]; then
                qb64_log "Missing $qb64_game/launch.sh. Extract the game ZIP directly into that folder."
                exit 1
            fi
            qb64_run_log="$qb64_game/last-run.log"
            qb64_log "Game log: $qb64_run_log"
            qb64_status=0
            sh "$qb64_game/launch.sh" > "$qb64_run_log" 2>&1 || qb64_status=$?
            qb64_log "Game launch exited with status $qb64_status."
            exit "$qb64_status"
        )
        ;;
esac
