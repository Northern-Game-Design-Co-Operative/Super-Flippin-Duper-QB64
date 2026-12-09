' Use tests/gsg-controls.json and inject-gsg-evdev suite after ready.txt.
SCREEN _NEWIMAGE(320, 240, 32)
DIM seen(255) AS INTEGER
OPEN "devices.txt" FOR OUTPUT AS #1
FOR d% = 1 TO _DEVICES
    PRINT #1, d%; " "; _DEVICE$(d%)
    IF INSTR(_DEVICE$(d%), "agpio-keys") THEN rawDevice% = d%
NEXT
CLOSE #1
IF rawDevice% = 0 THEN SYSTEM 42
OPEN "ready.txt" FOR OUTPUT AS #1: PRINT #1, "ready": CLOSE #1
started! = TIMER
DO
    _LIMIT 120
    IF _KEYDOWN(119) AND _KEYDOWN(122) AND _KEYDOWN(120) THEN held% = -1
    IF held% AND NOT _KEYDOWN(119) AND NOT _KEYDOWN(122) AND NOT _KEYDOWN(120) THEN released% = -1
    DO WHILE _DEVICEINPUT(rawDevice%)
        IF _BUTTON(2) THEN rawHeld% = -1
        IF rawHeld% AND NOT _BUTTON(2) THEN rawReleased% = -1
        IF _AXIS(1) > .5 THEN rawAxis% = -1
    LOOP
    k& = _KEYHIT
    IF k& > 0 AND k& < 256 THEN seen(k&) = -1
    textSeen$ = textSeen$ + INKEY$
    IF INP(&H60) = 17 THEN scanW% = -1
    elapsed! = TIMER - started!
    IF elapsed! < 0 THEN elapsed! = elapsed! + 86400
    complete% = held% AND released% AND scanW% AND rawHeld% AND rawReleased% AND rawAxis%
    FOR n% = 48 TO 57: complete% = complete% AND seen(n%): NEXT
    required$ = "adwszxYqertpuo*#" + CHR$(13) + CHR$(9)
    FOR n% = 1 TO LEN(required$)
        complete% = complete% AND seen(ASC(MID$(required$, n%, 1)))
    NEXT
    complete% = complete% AND (INSTR(textSeen$, "w") > 0) AND (INSTR(textSeen$, "*") > 0)
    IF complete% THEN
        OPEN "device-controls-ok.txt" FOR OUTPUT AS #1
        PRINT #1, "PASS: synthetic GSG buttons, keypad, spinner; INKEY$, _KEYHIT, _KEYDOWN, INP(&H60), held/released movement and fire; independent raw _BUTTON and _AXIS."
        CLOSE #1
        SYSTEM
    END IF
LOOP UNTIL elapsed! > 20
OPEN "device-controls-failure.txt" FOR OUTPUT AS #1
PRINT #1, held%, released%, scanW%, rawHeld%, rawReleased%, rawAxis%, textSeen$
FOR n% = 0 TO 255
    IF seen(n%) THEN PRINT #1, n%; " ";
NEXT
CLOSE #1
SYSTEM 41
