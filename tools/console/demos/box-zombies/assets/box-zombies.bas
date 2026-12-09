' Console adaptation, 2026-12-05. GPL-3.0; see README.md and assets/LICENSE.
' Box Zombies -- box_zombies.bas


' Require variables to be declared
OPTION _EXPLICIT

' Game config
CONST SCREEN_WIDTH = 640
CONST SCREEN_HEIGHT = 480
CONST HIT_BUFFER = 4

' Booleans
CONST FALSE = 0
CONST TRUE = NOT FALSE

' Colors
CONST EM_GREEN = _RGB32(44, 238, 111)
CONST HOT_PINK = _RGB32(222, 6, 127)

' Game objects
TYPE ENEMY
    AS _UNSIGNED LONG spr_color
    AS INTEGER alive, speed, spr_size, x_pos, y_pos
END TYPE

TYPE PLAYER
    AS _UNSIGNED LONG spr_color
    AS INTEGER alive, health, score, speed, spr_size, x_pos, y_pos
END TYPE

' Game object instances and other global attributes
DIM SHARED p1 AS PLAYER
DIM SHARED enemies(0 TO 19) AS ENEMY
DIM SHARED AS LONG center_x, center_y
center_x = SCREEN_WIDTH \ 2
center_y = SCREEN_HEIGHT \ 2

DIM SHARED qa AS INTEGER, qaFrames AS LONG, qaSpawns AS INTEGER, qaHits AS INTEGER
qa = (COMMAND$ = "--qa")
IF qa AND _FILEEXISTS("box-zombies-ok.txt") THEN KILL "box-zombies-ok.txt"
' Entry point
GameStart


' |||||||||| Functions Begin ||||||||||||
FUNCTION CheckCollision (id%)
    DIM AS INTEGER is_colliding
    is_colliding = (ABS(p1.x_pos - enemies(id%).x_pos) <= p1.spr_size - HIT_BUFFER +_
                    enemies(id%).spr_size AND ABS(p1.y_pos - enemies(id%).y_pos)_
                    <= p1.spr_size - HIT_BUFFER + enemies(id%).spr_size)

    IF is_colliding THEN CheckCollision = TRUE ELSE CheckCollision = FALSE
END FUNCTION


FUNCTION CheckShot (shot_x%, shot_y%, enemy AS ENEMY)
    DIM AS INTEGER enemy_hit
    enemy_hit = ABS(shot_x% - enemy.x_pos%) + ABS(shot_y% - enemy.y_pos%) <= _
                    enemy.spr_size + HIT_BUFFER

    CheckShot = enemy_hit
END FUNCTION
' |||||||||| Functions End ||||||||||||||


' |||||||||| Subroutines Begin ||||||||||
SUB DrawEnemy (id%)
    IF enemies(id%).alive THEN
        ' Render enemy as a box
                LINE (enemies(id%).x_pos, enemies(id%).y_pos)-(enemies(id%).x_pos +_
                        enemies(id%).spr_size, enemies(id%).y_pos + enemies(id%).spr_size),_
                        enemies(id%).spr_color, BF
    ELSE
        ' Check if enemy has a nonzero coordinate (meaning it is a corpse)
        IF enemies(id%).x_pos THEN
                    LINE (enemies(id%).x_pos, enemies(id%).y_pos)-(enemies(id%).x_pos +_
                        enemies(id%).spr_size, enemies(id%).y_pos + enemies(id%).spr_size),_
                        _RGB32(133, 0, 55), BF
        END IF
    END IF
END SUB


SUB DrawHUD
    DIM AS LONG lines, chars

    ' Calculate quantity of text columns & rows that fit within our screen
    lines = _HEIGHT \ 16
    chars = _WIDTH \ 8

    ' Transparent background for HUD so we don't block the view
    _PRINTMODE _KEEPBACKGROUND

    ' Draw to the lower-right corner
    LOCATE lines - 2, chars - 16
    PRINT "Health:"; p1.health
    LOCATE lines - 3, chars - 16
    PRINT "Score:"; p1.score
END SUB


SUB DrawPlayer
    ' Draw the player "sprite"
    CIRCLE (p1.x_pos, p1.y_pos), p1.spr_size, p1.spr_color
END SUB


SUB GameStart
    ' Do some prep work
    SCREEN _NEWIMAGE(SCREEN_WIDTH, SCREEN_HEIGHT, 32)
    _MOUSEHIDE
    _MOUSEMOVE center_x, center_y - 70
    RANDOMIZE TIMER
    InitEnemies
    InitPlayer

    ' Timers and their handlers
    DIM AS INTEGER spawn_timer
    spawn_timer = _FREETIMER
    ON TIMER(spawn_timer, 5) SpawnEnemy
    TIMER(spawn_timer) ON

    ' Friendly names for cursor attributes
    DIM AS INTEGER cursor_x, cursor_y, left_click, left_click_held ', middle_click, right_click

    ' Game loop
    DO
        CLS ' Erase all the things
        _LIMIT 60 ' Frames per second

        MovePlayer
        DrawPlayer

        ' Poll mouse input
        WHILE _MOUSEINPUT: WEND
        cursor_x = _MOUSEX
        cursor_y = _MOUSEY
        left_click = _MOUSEBUTTON(1) OR _KEYDOWN(32)
        ' Keyboard/controller alternative; trackball or mouse still aims freely.
        IF _KEYDOWN(32) THEN cursor_x = p1.x_pos: cursor_y = p1.y_pos - 70
        LINE (cursor_x - 4, cursor_y)-(cursor_x + 4, cursor_y), HOT_PINK
        LINE (cursor_x, cursor_y - 4)-(cursor_x, cursor_y + 4), HOT_PINK
        'middle_click = _MOUSEBUTTON(3)
        'right_cick = _MOUSEBUTTON(2)

        DIM AS INTEGER id

        ' Draw enemy sprites and update their x,y coordinates
        FOR id = LBOUND(enemies) TO UBOUND(enemies)
            MoveEnemy id
            DrawEnemy id

            ' Check for collision between player and enemy sprite
            IF enemies(id).alive AND CheckCollision(id) THEN
                ' Reduce player health
                p1.health = p1.health - 5
                IF p1.health < 0 THEN p1.health = 0
            END IF

            IF qa AND enemies(id).alive THEN
                cursor_x = enemies(id).x_pos: cursor_y = enemies(id).y_pos: left_click = TRUE
            END IF
            ' Has player taken a shot?
            IF left_click THEN
                ' Limit player to semi-automatic shots (one per click, can't hold button)
                left_click_held = TRUE

                IF CheckShot(cursor_x, cursor_y, enemies(id)) THEN
                    ' Player hits an enemy -- intentionally or otherwise
                    IF enemies(id).alive THEN
                        p1.score = p1.score + 10
                        IF qa THEN qaHits = qaHits + 1
                        enemies(id).alive = FALSE
                    END IF
                ELSE
                    ' Player no longer holding button
                    left_click_held = FALSE
                END IF
            END IF
        NEXT id

        DrawHUD ' Called last so the HUD stays on top

        _DISPLAY ' Update screen
        IF qa THEN
            qaFrames = qaFrames + 1
            IF qaFrames = 420 THEN
                TIMER(spawn_timer) OFF
                IF qaSpawns < 1 OR qaHits < 1 OR p1.score < 10 OR p1.x_pos = center_x THEN SYSTEM 63
                OPEN "box-zombies-ok.txt" FOR OUTPUT AS #1
                PRINT #1, "frames="; qaFrames; " timer-spawns="; qaSpawns; " hits="; qaHits; " score="; p1.score
                CLOSE #1
                SYSTEM
            END IF
        END IF
    LOOP UNTIL _KEYDOWN(27) ' Escape key to exit
    SYSTEM ' Instantly quits game
END SUB


SUB InitEnemies
    DIM AS INTEGER id
    FOR id = LBOUND(enemies) TO UBOUND(enemies)
        enemies(id).alive = FALSE
        enemies(id).speed = 1
        enemies(id).spr_color = EM_GREEN
        enemies(id).spr_size = 8
        enemies(id).x_pos = 0
        enemies(id).y_pos = 0
    NEXT id
END SUB


SUB InitPlayer
    p1.alive = TRUE
    p1.health = 100
    p1.speed = 2
    p1.spr_color = HOT_PINK
    p1.spr_size = 6
    p1.x_pos = center_x
    p1.y_pos = center_y
END SUB


SUB MoveEnemy (id%)
    IF enemies(id%).alive THEN
        ' Randomize enemy movement to look more organic
        IF INT(RND * 6) + 1 = 1 THEN
            ' Enemies follow the player -- no fancy formula needed
            IF p1.y_pos < enemies(id%).y_pos THEN
                enemies(id%).y_pos = enemies(id%).y_pos - enemies(id%).speed
            END IF
            IF p1.y_pos > enemies(id%).y_pos THEN
                enemies(id%).y_pos = enemies(id%).y_pos + enemies(id%).speed
            END IF
            IF p1.x_pos < enemies(id%).x_pos THEN
                enemies(id%).x_pos = enemies(id%).x_pos - enemies(id%).speed
            END IF
            IF p1.x_pos > enemies(id%).x_pos THEN
                enemies(id%).x_pos = enemies(id%).x_pos + enemies(id%).speed
            END IF
        END IF
    END IF
END SUB


SUB MovePlayer
    ' Changes in player movement
    DIM AS INTEGER delta_x, delta_y

    ' Friendly names for movement keys
    DIM AS LONG move_up, move_down, move_left, move_right

    ' Define movement keys
    move_up = _KEYDOWN(119) OR _KEYDOWN(18432) ' W / Up
    move_down = _KEYDOWN(115) OR _KEYDOWN(20480) ' S / Down
    move_left = _KEYDOWN(97) OR _KEYDOWN(19200) ' A / Left
    move_right = _KEYDOWN(100) OR _KEYDOWN(19712) ' D / Right
    IF qa AND qaFrames < 30 THEN move_right = TRUE

    ' Handle movement with keyboard inputs
    IF move_up THEN delta_y = delta_y - 1
    IF move_down THEN delta_y = delta_y + 1
    IF move_left THEN delta_x = delta_x - 1
    IF move_right THEN delta_x = delta_x + 1

    ' Cap movement speed so diagonals aren't faster
    IF delta_x > 1 THEN
        delta_x = 1
    ELSE IF delta_x < -1 THEN delta_x = -1
    END IF

    IF delta_y > 1 THEN
        delta_y = 1
    ELSE IF delta_y < -1 THEN delta_y = -1
    END IF

    ' Now move the player
    p1.x_pos = p1.x_pos + delta_x
    p1.y_pos = p1.y_pos + delta_y
    IF p1.x_pos < p1.spr_size THEN p1.x_pos = p1.spr_size
    IF p1.y_pos < p1.spr_size THEN p1.y_pos = p1.spr_size
    IF p1.x_pos > SCREEN_WIDTH - p1.spr_size THEN p1.x_pos = SCREEN_WIDTH - p1.spr_size
    IF p1.y_pos > SCREEN_HEIGHT - p1.spr_size THEN p1.y_pos = SCREEN_HEIGHT - p1.spr_size
END SUB


SUB SpawnEnemy
    IF qa THEN qaSpawns = qaSpawns + 1
    DIM AS INTEGER id, new_enemy

    ' Random enemy ID number from the first one (ID 0) to the last one in the array
    id = INT(RND * UBOUND(enemies))

    ' Has this enemy spawned before?
    new_enemy = NOT enemies(id).alive AND NOT enemies(id).x_pos

    IF NOT new_enemy THEN
        IF enemies(id).alive THEN ' Existing enemy earns speed increase of 25%
            enemies(id).speed = enemies(id).speed * 1.25
        ELSE ' Dead enemy, which respawns back to life at same position
            enemies(id).alive = TRUE
            enemies(id).spr_color = EM_GREEN
        END IF
    ELSE ' New enemy spawns at random coordinates.
        enemies(id).x_pos = INT(RND * SCREEN_WIDTH)
        enemies(id).y_pos = INT(RND * SCREEN_HEIGHT)
        enemies(id).alive = TRUE
    END IF
END SUB
' |||||||||| Subroutines End ||||||||||
