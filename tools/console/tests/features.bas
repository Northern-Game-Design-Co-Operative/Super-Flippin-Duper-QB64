SCREEN _NEWIMAGE(320, 240, 32)
DIM pointer AS _OFFSET
$IF 32BIT THEN
IF LEN(pointer) <> 4 THEN SYSTEM 4
$ELSE
IF LEN(pointer) <> 8 THEN SYSTEM 4
$END IF
compressed$ = _DEFLATE$("console asset regression")
IF _INFLATE$(compressed$) <> "console asset regression" THEN SYSTEM 10
picture& = _LOADIMAGE("tile.bmp", 32)
IF picture& = 0 THEN SYSTEM 11
typeface& = _LOADFONT("font.ttf", 16)
IF typeface& = 0 THEN SYSTEM 12
_FONT typeface&
_PUTIMAGE (20, 70), picture&
_PRINTSTRING (16, 20), "Font, image, sound and compression"
controllers% = _DEVICES
tone& = _SNDOPEN("tone.wav")
IF tone& = 0 THEN SYSTEM 13
_SNDPLAY tone&
_DISPLAY
_DELAY 1
_SNDCLOSE tone&
OPEN "features-ok.txt" FOR OUTPUT AS #1
PRINT #1, "Font/image/audio/compression passed"; controllers%
CLOSE #1
SYSTEM
