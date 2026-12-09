' Integration fixture: the injector holds controller Up for one second.
SCREEN _NEWIMAGE(320, 240, 32)
OPEN "ready.txt" FOR OUTPUT AS #1
PRINT #1, "ready"
CLOSE #1
started# = TIMER(.001)
DO
    _LIMIT 1000
    DO
        k& = _KEYHIT
        IF k& = 119 THEN presses& = presses& + 1
        IF k& = -119 THEN releases& = releases& + 1
    LOOP UNTIL k& = 0
    text$ = INKEY$
    IF text$ = "w" THEN characters& = characters& + 1
    state% = _KEYDOWN(119)
    IF state% AND NOT previous% THEN downEdges& = downEdges& + 1
    IF previous% AND NOT state% THEN upEdges& = upEdges& + 1
    previous% = state%
    elapsed# = TIMER(.001) - started#
    IF elapsed# < 0 THEN elapsed# = elapsed# + 86400
LOOP UNTIL elapsed# > 1.6
OPEN "result.txt" FOR OUTPUT AS #1
PRINT #1, presses&, releases&, characters&, downEdges&, upEdges&, state%
CLOSE #1
SYSTEM
