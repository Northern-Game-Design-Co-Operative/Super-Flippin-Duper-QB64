' Headless integration fixture: injected GSG buttons must reach real BASIC APIs.
SCREEN _NEWIMAGE(320, 240, 32)
DIM seen(255) AS INTEGER
DIM textSeen AS STRING
started! = TIMER
DO
    _LIMIT 120
    IF _KEYDOWN(119) AND _KEYDOWN(122) AND _KEYDOWN(120) THEN held% = -1
    IF held% AND NOT _KEYDOWN(119) AND NOT _KEYDOWN(122) AND NOT _KEYDOWN(120) THEN released% = -1
    k& = _KEYHIT
    IF k& > 0 AND k& < 256 THEN seen(k&) = -1
    textSeen = textSeen + INKEY$
    scan% = INP(&H60)
    IF scan% = 17 THEN scanW% = -1
    elapsed! = TIMER - started!
    IF elapsed! < 0 THEN elapsed! = elapsed! + 86400
    complete% = held% AND released% AND scanW%
    FOR n% = 48 TO 57
        complete% = complete% AND seen(n%)
    NEXT
    FOR n% = 1 TO LEN("adwszxYqertpjlikuo*#" + CHR$(13) + CHR$(9))
        complete% = complete% AND seen(ASC(MID$("adwszxYqertpjlikuo*#" + CHR$(13) + CHR$(9), n%, 1)))
    NEXT
    complete% = complete% AND (INSTR(textSeen, "w") > 0) AND (INSTR(textSeen, "*") > 0)
    IF complete% THEN
        OPEN "mapped-controls-ok.txt" FOR OUTPUT AS #1
        PRINT #1, "PASS: raw GSG SDL buttons, keypad, motion keys, INKEY$, _KEYHIT, _KEYDOWN, INP(&H60), held movement and release."
        CLOSE #1
        SYSTEM
    END IF
LOOP UNTIL elapsed! > 15
OPEN "mapped-controls-failure.txt" FOR OUTPUT AS #1
PRINT #1, held%, released%, scanW%, textSeen
FOR n% = 0 TO 255
    IF seen(n%) THEN PRINT #1, n%; " ";
NEXT
CLOSE #1
SYSTEM 41
