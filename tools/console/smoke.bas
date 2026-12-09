SCREEN _NEWIMAGE(320, 240, 32)
_TITLE "QB64 console smoke test"
READ x, y
DATA 140,100
DIM address AS _OFFSET
$IF 32BIT THEN
IF LEN(address) <> 4 THEN SYSTEM 4
$ELSE
IF LEN(address) <> 8 THEN SYSTEM 4
$END IF
IF INSTR(_OS$, "[32BIT]") THEN targetBytes% = 4 ELSE targetBytes% = 8
IF LEN(address) <> targetBytes% THEN SYSTEM 2
DIM blocks(0 TO 1) AS _MEM
blocks(1) = _MEMNEW(8)
_MEMPUT blocks(1), blocks(1).OFFSET, 12345 AS LONG
_MEMGET blocks(1), blocks(1).OFFSET, value&
_MEMFREE blocks(1)
IF value& <> 12345 THEN SYSTEM 3
start! = TIMER
IF COMMAND$(1) = "--smoke" THEN smokeSeconds! = 2
IF COMMAND$(1) = "--device-smoke" THEN smokeSeconds! = 8
DO
    IF _KEYDOWN(19200) THEN x = x - 2
    IF _KEYDOWN(19712) THEN x = x + 2
    IF _KEYDOWN(18432) THEN y = y - 2
    IF _KEYDOWN(20480) THEN y = y + 2
    IF x < 0 THEN x = 0
    IF x > 295 THEN x = 295
    IF y < 60 THEN y = 60
    IF y > 215 THEN y = 215
    IF _KEYHIT = 32 THEN
        tones% = tones% + 1
        SOUND 440, 4
    END IF
    CLS , _RGB32(14, 22, 37)
    COLOR _RGB32(255, 255, 255)
    _PRINTSTRING (16, 16), "QB64 console smoke test"
    _PRINTSTRING (16, 40), "D-pad moves. A beeps. Home exits."
    _PRINTSTRING (16, 56), "Tones played:" + STR$(tones%)
    LINE (x, y)-(x + 24, y + 24), _RGB32(250, 70, 30), BF
    _DISPLAY
    _LIMIT 60
    IF smokeSeconds! > 0 AND ABS(TIMER - start!) > smokeSeconds! THEN
        OPEN "smoke-ok.txt" FOR OUTPUT AS #1
        PRINT #1, "Rendered QB64 frames"
        PRINT #1, "Position"; x; y
        PRINT #1, "Tones"; tones%
        CLOSE #1
        SYSTEM
    END IF
LOOP UNTIL _KEYDOWN(27)
SYSTEM
