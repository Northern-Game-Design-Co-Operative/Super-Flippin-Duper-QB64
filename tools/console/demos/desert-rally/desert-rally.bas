REM      ~ DESERT RALLY ~
REM  P1X QBASIC DIVISION 2017
REM     Krzysztof Jankowski
REM ==========================

TYPE AppSettingsType
    w AS INTEGER
    h AS INTEGER
    halfw AS INTEGER
    halfh AS INTEGER
    gameSpeed AS INTEGER
    spriteSize AS INTEGER
    rows AS INTEGER
    cols AS INTEGER
END TYPE

TYPE VehicleType
    x AS INTEGER
    y AS INTEGER
    size AS INTEGER
    direction AS INTEGER
    sprLeft AS LONG
    sprNormal AS LONG
    sprRight AS LONG
    sprShadow AS LONG
END TYPE

TYPE WeaponType
    aim AS INTEGER
    heat AS INTEGER
    maxHeat AS INTEGER
    stall AS INTEGER
END TYPE

TYPE TerrainType
    row AS INTEGER
    zIndex AS INTEGER
    spr AS LONG
END TYPE

TYPE TerrainSpritesType
    grass AS LONG
    road AS LONG
    band_left AS LONG
    band_right AS LONG
    hole AS LONG
END TYPE

DIM SHARED AppSettings AS AppSettingsType
AppSettings.w = 320
AppSettings.h = 240
AppSettings.halfw = AppSettings.w / 2
AppSettings.halfh = AppSettings.h / 2
AppSettings.gameSpeed = 1
AppSettings.spriteSize = 32
AppSettings.rows = 10
AppSettings.cols = 8

DIM SHARED qa AS INTEGER, qaFrames AS LONG, qaLeft AS INTEGER, qaRight AS INTEGER, qaShots AS LONG
qa = (LCASE$(COMMAND$) = "--qa")
DIM Display AS LONG
Display = _NEWIMAGE(AppSettings.w, AppSettings.h, 32)
SCREEN Display
_MOUSEHIDE
_MOUSEMOVE _WIDTH / 2, _HEIGHT / 4
RANDOMIZE TIMER

DIM SHARED Player AS VehicleType
Player.x = AppSettings.halfw
Player.y = AppSettings.h - 48
Player.size = 16
Player.direction = 0
Player.sprLeft = _LOADIMAGE("vehicle_left.png", 32)
Player.sprNormal = _LOADIMAGE("vehicle.png", 32)
Player.sprRight = _LOADIMAGE("vehicle_right.png", 32)

DIM SHARED TerrainSprites AS TerrainSpritesType
TerrainSprites.grass = _LOADIMAGE("grass.png", 32)
TerrainSprites.road = _LOADIMAGE("road_normal.png", 32)
TerrainSprites.band_left = _LOADIMAGE("road_band_left.png", 32)
TerrainSprites.band_right = _LOADIMAGE("road_band_right.png", 32)
TerrainSprites.hole = _LOADIMAGE("road_hole.png", 32)


DIM SHARED Terrain(AppSettings.cols, AppSettings.rows) AS TerrainType
InitMap

DIM SHARED TerrainShift AS INTEGER
TerrainShift = 0

DIM SHARED Weapon AS WeaponType
Weapon.aim = 6
Weapon.heat = 0
Weapon.maxHeat = 32
Weapon.stall = 0
REM =========================

DO: _LIMIT 128
    DO WHILE _MOUSEINPUT: LOOP
    IF qa THEN
        qaFrames = qaFrames + 1
        IF qaFrames <= 20 THEN
            HandlePlayerMovement CHR$(0) + CHR$(75)
            qaLeft = (Player.x < AppSettings.halfw)
        ELSE
            HandlePlayerMovement CHR$(0) + CHR$(77)
            IF Player.x > AppSettings.halfw THEN qaRight = -1
        END IF
    ELSE
        HandlePlayerMovement INKEY$
    END IF
    RenderScreen
    DrawMouse
    IF qa AND qaFrames = 90 THEN
        IF NOT qaLeft OR NOT qaRight OR qaShots = 0 THEN SYSTEM 62
        OPEN "desert-rally-ok.txt" FOR OUTPUT AS #1
        PRINT #1, "frames="; qaFrames; " left="; qaLeft; " right="; qaRight; " shots="; qaShots
        CLOSE #1
        SYSTEM
    END IF
    IF _KEYDOWN(27) THEN SYSTEM
LOOP

SUB HandlePlayerMovement (KeyPressed AS STRING)
    IF KeyPressed = "z" OR KeyPressed = CHR$(0) + CHR$(75) OR _KEYDOWN(19200) THEN Player.direction = -1
    IF KeyPressed = "x" OR KeyPressed = CHR$(0) + CHR$(77) OR _KEYDOWN(19712) THEN Player.direction = 1

    IF Player.x + Player.direction < Player.size THEN Player.direction = 1
    IF Player.x + Player.direction > AppSettings.w - Player.size THEN Player.direction = -1
    Player.x = Player.x + Player.direction
END SUB

SUB DrawMouse
    DIM gap AS INTEGER
    gap = 4
    PCOPY _DISPLAY, 100
    PSET (_MOUSEX, _MOUSEY), _RGB(255, 255, 255)
    LINE (_MOUSEX - gap, _MOUSEY)-(_MOUSEX - gap * 2, _MOUSEY), _RGB(255, 255, 255)
    LINE (_MOUSEX + gap, _MOUSEY)-(_MOUSEX + gap * 2, _MOUSEY), _RGB(255, 255, 255)
    LINE (_MOUSEX, _MOUSEY - gap)-(_MOUSEX, _MOUSEY - gap * 2), _RGB(255, 255, 255)
    LINE (_MOUSEX, _MOUSEY + gap)-(_MOUSEX, _MOUSEY + gap * 2), _RGB(255, 255, 255)

    _DISPLAY
    PCOPY 100, _DISPLAY
END SUB

SUB InitMap
    FOR z = 0 TO AppSettings.cols
        FOR row = 0 TO AppSettings.rows
            IF row > 2 AND row < 7 THEN
                IF RND * 10 < 2 THEN
                    t& = TerrainSprites.hole
                ELSE
                    t& = TerrainSprites.road
                END IF
            ELSEIF row = 2 THEN
                t& = TerrainSprites.band_left
            ELSEIF row = 7 THEN
                t& = TerrainSprites.band_right
            ELSE
                t& = TerrainSprites.grass
            END IF
            Terrain(z, row).spr = t&
        NEXT
    NEXT
END SUB

SUB ShiftMap
    DIM temp(AppSettings.rows) AS TerrainType
    FOR row = 0 TO AppSettings.rows
        temp(row) = Terrain(AppSettings.cols, row)
    NEXT
    FOR z = AppSettings.cols TO 1 STEP -1
        FOR row = 0 TO AppSettings.rows
            Terrain(z, row) = Terrain(z - 1, row)
        NEXT
    NEXT
    FOR row = 0 TO AppSettings.rows
        Terrain(0, row) = temp(row)
    NEXT

END SUB

SUB RenderScreen
    CLS

    FOR y = 0 TO AppSettings.cols
        FOR x = 0 TO AppSettings.rows
            _PUTIMAGE (x * 32, (y * 32 + TerrainShift) - AppSettings.spriteSize), Terrain(y, x).spr
        NEXT
    NEXT

    TerrainShift = TerrainShift + AppSettings.gameSpeed
    IF TerrainShift > AppSettings.spriteSize THEN
        TerrainShift = 0
    ShiftMap
    END IF


    IF Player.direction < 0 THEN
        temp& = Player.sprLeft

    ELSEIF Player.direction > 0 THEN
        temp& = Player.sprRight
    ELSE
        temp& = Player.sprNormal
    END IF

    IF (_MOUSEBUTTON(1) OR _KEYDOWN(32) OR qa) AND Weapon.stall = 0 THEN
        IF qa THEN qaShots = qaShots + 1
        WeaponAim = Weapon.aim + Weapon.heat
        IF Weapon.heat < Weapon.maxHeat THEN
            Weapon.heat = Weapon.heat + 1
        ELSE
            Weapon.stall = 1
        END IF
        IF _KEYDOWN(32) OR qa THEN
            LINE (Player.x, Player.y)-(Player.x + RND * WeaponAim - WeaponAim / 2, 0), _RGB(255, 255, 255)
        ELSE
        LINE (Player.x, Player.y)-(-WeaponAim / 2 + _MOUSEX + RND * WeaponAim, -WeaponAim / 2 + _MOUSEY + RND * WeaponAim), _RGB(255, 255, 255)
        END IF
    ELSEIF Weapon.heat > 0 THEN Weapon.heat = Weapon.heat - 1
    END IF

    IF Weapon.heat = 0 AND Weapon.stall > 0 THEN Weapon.stall = 0

    _PUTIMAGE (Player.x - Player.size, Player.y - Player.size), temp&
END SUB

REM =========================
REM   Visit http://p1x.in
REM =========================
