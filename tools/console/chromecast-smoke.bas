' Initial Google TV hardware check: remote, gamepad, graphics and tone output.
SCREEN _NEWIMAGE(640, 360, 32)
_TITLE "QB64 Chromecast HD test"
x = 304: y = 180
DO
    IF _KEYDOWN(19200) THEN x = x - 3
    IF _KEYDOWN(19712) THEN x = x + 3
    IF _KEYDOWN(18432) THEN y = y - 3
    IF _KEYDOWN(20480) THEN y = y + 3
    IF x < 32 THEN x = 32
    IF x > 576 THEN x = 576
    IF y < 144 THEN y = 144
    IF y > 296 THEN y = 296
    pressed& = _KEYHIT
    IF pressed& = 13 OR pressed& = 32 THEN
        tones% = tones% + 1
        SOUND 440, 4
    END IF
    CLS , _RGB32(14, 22, 37)
    COLOR _RGB32(255, 255, 255)
    _PRINTSTRING (32, 32), "QB64 - Chromecast with Google TV HD"
    _PRINTSTRING (32, 56), "D-pad: move square. OK / gamepad A: play tone."
    _PRINTSTRING (32, 80), "Home: return to Google TV. Escape: quit."
    _PRINTSTRING (32, 104), "Tone requests:" + STR$(tones%)
    LINE (x, y)-(x + 32, y + 32), _RGB32(250, 70, 30), BF
    _DISPLAY
    _LIMIT 60
LOOP UNTIL _KEYDOWN(27)
SYSTEM
