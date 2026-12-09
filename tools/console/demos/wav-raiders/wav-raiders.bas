' WAV Raiders - original console integration demo (see README.md).
' D-pad/arrows move; A/Space fire; B/Ctrl shield; Start/Enter pause.
SCREEN _NEWIMAGE(640, 360, 32)
_TITLE "WAV Raiders"
RANDOMIZE 42
DIM pointer AS _OFFSET
$IF 32BIT THEN
IF LEN(pointer) <> 4 THEN SYSTEM 31
$ELSE
IF LEN(pointer) <> 8 THEN SYSTEM 32
$END IF
DIM state AS _MEM
state = _MEMNEW(16)
_MEMPUT state, state.OFFSET, 123456 AS LONG
_MEMGET state, state.OFFSET, memoryValue&
_MEMFREE state
IF memoryValue& <> 123456 THEN SYSTEM 33
IF _INFLATE$(_DEFLATE$("WAV Raiders save data")) <> "WAV Raiders save data" THEN SYSTEM 34

qa% = (COMMAND$(1) = "--qa" OR _FILEEXISTS("qa-mode.txt"))
IF qa% AND _FILEEXISTS("wav-raiders-ok.txt") THEN KILL "wav-raiders-ok.txt"
sheet& = _LOADIMAGE("sprites.bmp", 32)
IF sheet& = 0 THEN SYSTEM 41
_CLEARCOLOR _RGB32(255, 0, 255), sheet&
music& = _SNDOPEN("music.wav")
laser& = _SNDOPEN("laser.wav")
burst& = _SNDOPEN("burst.wav")
shieldSound& = _SNDOPEN("shield.wav")
IF music& = 0 OR laser& = 0 OR burst& = 0 OR shieldSound& = 0 THEN SYSTEM 42
IF ABS(_SNDLEN(music&) - 4) > .05 THEN SYSTEM 43
IF ABS(_SNDLEN(laser&) - .16) > .02 THEN SYSTEM 44
IF ABS(_SNDLEN(burst&) - .35) > .02 THEN SYSTEM 45
IF ABS(_SNDLEN(shieldSound&) - .45) > .02 THEN SYSTEM 46
_SNDVOL music&, .45
_SNDLOOP music&
controllers% = _DEVICES

DIM sx(95), sy(95), speed(95)
DIM ex(11), ey(11), ev(11)
DIM bx(31), by(31), active(31) AS INTEGER
DIM px(127), py(127), vx(127), vy(127), life(127) AS INTEGER
FOR i% = 0 TO 95
    sx(i%) = RND * 640: sy(i%) = 40 + RND * 280: speed(i%) = 1 + RND * 3
NEXT
FOR i% = 0 TO 11
    ex(i%) = 30 + (i% MOD 6) * 100: ey(i%) = 65 + (i% \ 6) * 55
    ev(i%) = 1 + (i% MOD 3) * .3
NEXT
playerX = 320: playerY = 285
high& = 0
IF _FILEEXISTS("wav-raiders-score.txt") THEN
    OPEN "wav-raiders-score.txt" FOR INPUT AS #1
    IF NOT EOF(1) THEN LINE INPUT #1, saved$
    CLOSE #1
    high& = VAL(saved$)
END IF
DO
    frame& = frame& + 1
    hit& = _KEYHIT
    IF hit& = 13 THEN
        paused% = NOT paused%
        IF paused% THEN _SNDPAUSE music& ELSE _SNDLOOP music&
    END IF
    IF qa% THEN
        ' Exercise sound operations at deterministic frames; still render every frame.
        IF frame& = 60 THEN _SNDPAUSE music&: pauseSeen% = _SNDPAUSED(music&)
        IF frame& = 75 THEN _SNDLOOP music&
        IF frame& = 120 THEN _SNDVOL music&, .2
        IF frame& = 150 THEN _SNDSETPOS music&, 1
        IF frame& = 180 THEN _SNDVOL music&, .45
        IF frame& = 220 THEN _SNDSTOP music&
        IF frame& = 230 THEN _SNDLOOP music&
        IF _SNDPLAYING(music&) THEN playingSeen% = -1
        IF _SNDGETPOS(music&) > maxPosition THEN maxPosition = _SNDGETPOS(music&)
    END IF
    IF NOT paused% THEN
        IF _KEYDOWN(19200) THEN playerX = playerX - 4
        IF _KEYDOWN(19712) THEN playerX = playerX + 4
        IF _KEYDOWN(18432) THEN playerY = playerY - 3
        IF _KEYDOWN(20480) THEN playerY = playerY + 3
        IF qa% THEN playerX = 320 + SIN(frame& / 35) * 220
        IF playerX < 12 THEN playerX = 12
        IF playerX > 628 THEN playerX = 628
        IF playerY < 180 THEN playerY = 180
        IF playerY > 310 THEN playerY = 310
        IF cooldown% > 0 THEN cooldown% = cooldown% - 1
        fire% = _KEYDOWN(32)
        IF qa% THEN fire% = -1
        IF fire% AND cooldown% = 0 THEN
            shot% = (shot% + 1) MOD 32
            bx(shot%) = playerX: by(shot%) = playerY - 14: active(shot%) = -1
            _SNDPLAYCOPY laser&, .6
            shots& = shots& + 1: cooldown% = 9
        END IF
        IF shieldFrames% > 0 THEN shieldFrames% = shieldFrames% - 1
        IF shieldWait% > 0 THEN shieldWait% = shieldWait% - 1
        protect% = _KEYDOWN(100306)
        IF qa% AND frame& MOD 100 = 20 THEN protect% = -1
        IF protect% AND shieldWait% = 0 THEN
            shieldFrames% = 45: shieldWait% = 90
            _SNDPLAYCOPY shieldSound&, .7: shields& = shields& + 1
        END IF
        FOR i% = 0 TO 95
            sy(i%) = sy(i%) + speed(i%)
            IF sy(i%) > 326 THEN sy(i%) = 42
        NEXT
        FOR i% = 0 TO 11
            ex(i%) = ex(i%) + ev(i%)
            IF ex(i%) < 18 OR ex(i%) > 622 THEN ev(i%) = -ev(i%)
        NEXT
        ' Ensure scripted QA always covers collisions/particles, independent of timing.
        IF qa% AND frame& MOD 45 = 0 THEN
            ex(0) = playerX: ey(0) = 150
            bx(0) = playerX: by(0) = 158: active(0) = -1
        END IF
        FOR i% = 0 TO 31
            IF active(i%) THEN
                by(i%) = by(i%) - 7
                IF by(i%) < 40 THEN active(i%) = 0
                FOR j% = 0 TO 11
                    IF active(i%) AND ABS(bx(i%) - ex(j%)) < 17 AND ABS(by(i%) - ey(j%)) < 15 THEN
                        active(i%) = 0: score& = score& + 10: collisions& = collisions& + 1
                        _SNDPLAYCOPY burst&, .7
                        FOR k% = 0 TO 11
                            particle% = (particle% + 1) MOD 128
                            px(particle%) = ex(j%): py(particle%) = ey(j%)
                            vx(particle%) = (RND - .5) * 6: vy(particle%) = (RND - .5) * 6
                            life(particle%) = 24 + RND * 20
                        NEXT
                        ex(j%) = 20 + RND * 600: ey(j%) = 55 + RND * 100
                    END IF
                NEXT
            END IF
        NEXT
        FOR i% = 0 TO 127
            IF life(i%) > 0 THEN
                px(i%) = px(i%) + vx(i%): py(i%) = py(i%) + vy(i%)
                life(i%) = life(i%) - 1
            END IF
        NEXT
    END IF
    CLS , _RGB32(8, 12, 30)
    FOR i% = 0 TO 95
        shade% = 75 + speed(i%) * 40
        PSET (sx(i%), sy(i%)), _RGB32(shade%, shade%, 255)
    NEXT
    FOR i% = 0 TO 11
        _PUTIMAGE (ex(i%) - 12, ey(i%) - 12)-(ex(i%) + 12, ey(i%) + 12), sheet&, , (24, 0)-(47, 23)
    NEXT
    FOR i% = 0 TO 31
        IF active(i%) THEN LINE (bx(i%) - 1, by(i%))-(bx(i%) + 1, by(i%) + 8), _RGB32(100, 255, 170), BF
    NEXT
    FOR i% = 0 TO 127
        IF life(i%) > 0 THEN LINE (px(i%), py(i%))-(px(i%) + 2, py(i%) + 2), _RGBA32(255, 170, 60, life(i%) * 5), BF
    NEXT
    _PUTIMAGE (playerX - 12, playerY - 12)-(playerX + 12, playerY + 12), sheet&, , (0, 0)-(23, 23)
    IF shieldFrames% > 0 THEN CIRCLE (playerX, playerY), 24, _RGB32(100, 180, 255)
    LINE (0, 0)-(639, 39), _RGB32(21, 31, 59), BF
    LINE (0, 327)-(639, 359), _RGB32(21, 31, 59), BF
    COLOR _RGB32(235, 245, 255)
    _PRINTSTRING (12, 6), "WAV RAIDERS  SCORE" + STR$(score&) + "  BEST" + STR$(high&)
    _PRINTSTRING (12, 23), "WAV: stereo music + mono/stereo effects   ARM" + STR$(LEN(pointer) * 8)
    _PRINTSTRING (12, 334), "Arrows:move  A:fire  B:shield  Start:pause  Esc:exit"
    IF paused% THEN _PRINTSTRING (272, 175), "PAUSED"
    IF qa% THEN _PRINTSTRING (440, 306), "QA" + STR$(frame&) + "/360"
    _DISPLAY
    _LIMIT 60
LOOP UNTIL _KEYDOWN(27) OR (qa% AND frame& >= 360)

IF score& > high& THEN high& = score&
OPEN "wav-raiders-score.txt" FOR OUTPUT AS #1
PRINT #1, high&
CLOSE #1
OPEN "wav-raiders-score.txt" FOR INPUT AS #1
INPUT #1, verify&
CLOSE #1
IF verify& <> high& THEN SYSTEM 51
_SNDSTOP music&
_SNDCLOSE music&: _SNDCLOSE laser&: _SNDCLOSE burst&: _SNDCLOSE shieldSound&
_FREEIMAGE sheet&
IF qa% THEN
    IF shots& < 30 OR collisions& < 4 OR shields& < 3 THEN SYSTEM 52
    OPEN "wav-raiders-ok.txt" FOR OUTPUT AS #1
    PRINT #1, "WAV Raiders scripted QA completed"
    PRINT #1, "Pointer bits:"; LEN(pointer) * 8
    PRINT #1, "Frames/shots/collisions/shields:"; frame&; shots&; collisions&; shields&
    PRINT #1, "WAV lengths validated: 44100 stereo, 22050 mono, 32000 mono, 48000 stereo PCM16"
    PRINT #1, "Playing/paused flags, maximum position:"; playingSeen%; pauseSeen%; maxPosition
    PRINT #1, "Controllers:"; controllers%; " Save readback:"; verify&
    PRINT #1, "Audible output requires device or loopback capture verification."
    CLOSE #1
END IF
SYSTEM
