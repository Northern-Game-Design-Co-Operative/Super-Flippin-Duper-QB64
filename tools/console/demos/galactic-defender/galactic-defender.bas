' Console adaptation: Windows icon omitted; original in upstream/.
' =========================================================================
' GALACTIC DEFENDER - 80s Arcade Edition with Controls Display
' =========================================================================

_Title "Galactic Defender"
Randomize Timer

' --- SCREEN SETUP ---
Const SCREEN_WIDTH = 800
Const SCREEN_HEIGHT = 600
Screen _NewImage(SCREEN_WIDTH, SCREEN_HEIGHT, 32)
' Console window placement is managed by the target.

' --- CONSTANTS ---
Const MAX_STARS = 100
Const MAX_BULLETS = 20
Const MAX_ENEMIES = 15

' --- DATA STRUCTURES ---
' 32-bit fields keep packed QB64 TYPE members aligned on ARM.
Type StarType
    x As Single
    y As Single
    speed As Single
    col As _Unsigned Long
End Type

Type PlayerType
    x As Single
    y As Single
    speed As Single
    w As Long
    h As Long
    health As Long
    score As Long
    level As Long
    cooldown As Long
End Type

Type BulletType
    active As Long
    x As Single
    y As Single
    speed As Single
    w As Long
    h As Long
End Type

Type EnemyType
    active As Long
    x As Single
    y As Single
    speedx As Single
    speedy As Single
    w As Long
    h As Long
    hp As Long
    enemyType As Long
End Type

' --- VARIABLES ---
Dim Shared Stars(MAX_STARS) As StarType
Dim Shared Player As PlayerType
Dim Shared Bullets(MAX_BULLETS) As BulletType
Dim Shared Enemies(MAX_ENEMIES) As EnemyType
Dim Shared GameState As String
Dim Shared MusicTimer As Long
Dim Shared MenuFlashTimer As Integer
Dim Shared qa As Integer, qaFrames As Long
qa = (LCase$(Command$) = "--qa")

' --- INITIALIZATION ---
InitStars
GameState = "MENU"
If qa Then
    InitGame
    GameState = "PLAY"
    Enemies(1).active = 1
    Enemies(1).x = Player.x + 10: Enemies(1).y = Player.y - 60
    Enemies(1).w = 30: Enemies(1).h = 30: Enemies(1).hp = 1
    Enemies(1).enemyType = 1
End If

' --- MAIN GAME LOOP ---
Do
    _Limit 60

    Select Case GameState
        Case "MENU"
            UpdateMenu
            DrawMenu
        Case "PLAY"
            UpdateGame
            DrawGame
        Case "GAMEOVER"
            UpdateGameOver
            DrawGameOver
    End Select

    _Display
    If qa Then
        qaFrames = qaFrames + 1
        If qaFrames = 90 Then
            If Player.score <= 0 Or Player.health <= 0 Then System 62
            Open "galactic-defender-ok.txt" For Output As #1
            Print #1, "frames="; qaFrames; " score="; Player.score; " health="; Player.health
            Close #1
            System
        End If
    End If
Loop Until _KeyDown(27)

System

' =========================================================================
' SUBROUTINES AND FUNCTIONS
' =========================================================================

Sub InitStars
    Dim i As Integer, c As Integer
    For i = 1 To MAX_STARS
        Stars(i).x = Rnd * SCREEN_WIDTH
        Stars(i).y = Rnd * SCREEN_HEIGHT
        Stars(i).speed = (Rnd * 3) + 1
        c = Int(Rnd * 155) + 100
        Stars(i).col = _RGB32(c, c, c)
    Next i
End Sub

Sub InitGame
    Dim i As Integer
    Player.w = 40
    Player.h = 40
    Player.x = SCREEN_WIDTH / 2 - Player.w / 2
    Player.y = SCREEN_HEIGHT - 80
    Player.speed = 6
    Player.health = 100
    Player.score = 0
    Player.level = 1
    Player.cooldown = 0

    For i = 1 To MAX_BULLETS: Bullets(i).active = 0: Next i
    For i = 1 To MAX_ENEMIES: Enemies(i).active = 0: Next i
End Sub

' -------------------------------------------------------------------------
' STATE: MENU
' -------------------------------------------------------------------------
Sub UpdateMenu
    UpdateStars
    MenuFlashTimer = (MenuFlashTimer + 1) Mod 60

    If _KeyDown(32) Then ' Spacebar to start
        Sound 440, 2: Sound 880, 2
        InitGame
        GameState = "PLAY"
        While InKey$ <> "": Wend
    End If
End Sub

Sub DrawMenu
    Dim txt As String
    Cls
    DrawStars

    _PrintMode _KeepBackground

    ' --- 1. Top Brand / Company Header ---
    Color _RGB32(255, 50, 50)
    txt$ = "ELLIE ANDERSEN PRESENTS"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 50), txt$

    ' --- 2. Main Title Banner Box & Text ---
    Line (140, 85)-(660, 155), _RGB32(30, 30, 100), BF
    Line (140, 85)-(660, 155), _RGB32(0, 255, 255), B
    Line (142, 87)-(658, 153), _RGB32(255, 255, 0), B

    Color _RGB32(255, 255, 255)
    txt$ = "G A L A C T I C    D E F E N D E R"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 110), txt$

    ' --- 3. Retro Character / Sprite Graphic Mockup ---
    Line (240, 185)-(260, 215), _RGB32(0, 255, 0)
    Line (260, 215)-(220, 215), _RGB32(0, 255, 0)
    Line (220, 215)-(240, 185), _RGB32(0, 255, 0)
    Color _RGB32(0, 255, 0)
    _PrintString (210, 225), "P-1 HERO"

    Circle (560, 200), 15, _RGB32(255, 100, 100)
    Color _RGB32(255, 100, 100)
    _PrintString (530, 225), "ALIEN DRONE"

    ' --- 4. Game Modes / Options Selection ---
    Color _RGB32(255, 255, 0)
    txt$ = "SELECT MODE"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 255), txt$

    If MenuFlashTimer < 35 Then
        Color _RGB32(0, 255, 255)
        txt$ = ">  1 PLAYER GAME  <"
    Else
        Color _RGB32(255, 255, 255)
        txt$ = "   1 PLAYER GAME    "
    End If
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 285), txt$

    Color _RGB32(180, 180, 180)
    txt$ = "   2 PLAYERS (COMING SOON)    "
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 315), txt$

    ' --- 5. Controls Section Added Directly Below Game Modes ---
    Color _RGB32(255, 165, 0)
    txt$ = "-- CONTROLS --"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 360), txt$

    Color _RGB32(255, 255, 255)
    txt$ = "MOVE: ARROW KEYS"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 385), txt$

    txt$ = "SHOOT: SPACEBAR"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 410), txt$

    ' --- 6. Instructions & Arcade Footer ---
    Color _RGB32(0, 255, 255)
    txt$ = "PRESS [SPACE] TO START"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 460), txt$

    Color _RGB32(100, 100, 100)
    txt$ = "2026 DEADLOCK GAMES"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 540), txt$
End Sub

' -------------------------------------------------------------------------
' STATE: PLAY
' -------------------------------------------------------------------------
Sub UpdateGame
    UpdateStars
    UpdatePlayer
    UpdateBullets
    UpdateEnemies
    CheckCollisions
    HandleMusic

    If Player.score >= Player.level * 1000 Then
        Player.level = Player.level + 1
        Player.health = Player.health + 20
        If Player.health > 100 Then Player.health = 100
        Sound 523, 5: Sound 659, 5: Sound 784, 8
    End If

    If Player.health <= 0 Then
        GameState = "GAMEOVER"
        Sound 120, 15
    End If
End Sub

Sub HandleMusic
    MusicTimer = MusicTimer + 1
    If MusicTimer = 60 Then
        Sound 110, 1
    ElseIf MusicTimer = 120 Then
        Sound 165, 1
        MusicTimer = 0
    End If
End Sub

Sub UpdatePlayer
    Dim i As Integer
    If _KeyDown(19200) Then Player.x = Player.x - Player.speed
    If _KeyDown(19712) Then Player.x = Player.x + Player.speed
    If _KeyDown(18432) Then Player.y = Player.y - Player.speed
    If _KeyDown(20480) Then Player.y = Player.y + Player.speed

    If Player.x < 0 Then Player.x = 0
    If Player.x > SCREEN_WIDTH - Player.w Then Player.x = SCREEN_WIDTH - Player.w
    If Player.y < 0 Then Player.y = 0
    If Player.y > SCREEN_HEIGHT - Player.h Then Player.y = SCREEN_HEIGHT - Player.h

    If Player.cooldown > 0 Then Player.cooldown = Player.cooldown - 1

    If (_KeyDown(32) Or qa) And Player.cooldown = 0 Then
        For i = 1 To MAX_BULLETS
            If Bullets(i).active = 0 Then
                Bullets(i).active = 1
                Bullets(i).w = 4
                Bullets(i).h = 15
                Bullets(i).x = Player.x + Player.w / 2 - Bullets(i).w / 2
                Bullets(i).y = Player.y
                Bullets(i).speed = 12
                Player.cooldown = 10
                Sound 880, 1
                Exit For
            End If
        Next i
    End If
End Sub

Sub UpdateBullets
    Dim i As Integer
    For i = 1 To MAX_BULLETS
        If Bullets(i).active = 1 Then
            Bullets(i).y = Bullets(i).y - Bullets(i).speed
            If Bullets(i).y < -Bullets(i).h Then Bullets(i).active = 0
        End If
    Next i
End Sub

Sub UpdateEnemies
    Dim spawnChance As Integer, i As Integer, typeRand As Integer
    spawnChance = 2 + Player.level
    If Not qa And Int(Rnd * 100) < spawnChance Then
        For i = 1 To MAX_ENEMIES
            If Enemies(i).active = 0 Then
                Enemies(i).active = 1
                Enemies(i).w = 25 + Int(Rnd * 25)
                Enemies(i).h = Enemies(i).w
                Enemies(i).x = Rnd * (SCREEN_WIDTH - Enemies(i).w)
                Enemies(i).y = -Enemies(i).h

                typeRand = Int(Rnd * 3) + 1
                Enemies(i).enemyType = typeRand

                Select Case typeRand
                    Case 1
                        Enemies(i).speedy = 3 + (Rnd * 3) + (Player.level * 0.5)
                        Enemies(i).speedx = 0
                        Enemies(i).hp = 1
                    Case 2
                        Enemies(i).speedy = 1 + (Rnd * 2) + (Player.level * 0.2)
                        Enemies(i).speedx = 0
                        Enemies(i).hp = 3
                    Case 3
                        Enemies(i).speedy = 2 + (Player.level * 0.3)
                        Enemies(i).speedx = (Rnd * 4) - 2
                        Enemies(i).hp = 2
                End Select
                Exit For
            End If
        Next i
    End If

    For i = 1 To MAX_ENEMIES
        If Enemies(i).active = 1 Then
            Enemies(i).y = Enemies(i).y + Enemies(i).speedy

            If Enemies(i).enemyType = 3 Then
                Enemies(i).x = Enemies(i).x + Enemies(i).speedx
                If Enemies(i).x < 0 Or Enemies(i).x > SCREEN_WIDTH - Enemies(i).w Then
                    Enemies(i).speedx = -Enemies(i).speedx
                End If
            End If

            If Enemies(i).y > SCREEN_HEIGHT Then
                Enemies(i).active = 0
            End If
        End If
    Next i
End Sub

Sub CheckCollisions
    Dim b As Integer, e As Integer
    Dim hitX As Single, hitY As Single, hitW As Integer, hitH As Integer

    For b = 1 To MAX_BULLETS
        If Bullets(b).active = 1 Then
            For e = 1 To MAX_ENEMIES
                If Enemies(e).active = 1 Then
                    If CheckBoxCollision(Bullets(b).x, Bullets(b).y, Bullets(b).w, Bullets(b).h, Enemies(e).x, Enemies(e).y, Enemies(e).w, Enemies(e).h) Then
                        Bullets(b).active = 0
                        Enemies(e).hp = Enemies(e).hp - 1
                        Sound 300, 1
                        If Enemies(e).hp <= 0 Then
                            Enemies(e).active = 0
                            Player.score = Player.score + (50 - Enemies(e).w)
                            Sound 150, 3
                        End If
                        Exit For
                    End If
                End If
            Next e
        End If
    Next b

    For e = 1 To MAX_ENEMIES
        If Enemies(e).active = 1 Then
            hitX = Player.x + 5
            hitY = Player.y + 5
            hitW = Player.w - 10
            hitH = Player.h - 10
            If CheckBoxCollision(hitX, hitY, hitW, hitH, Enemies(e).x, Enemies(e).y, Enemies(e).w, Enemies(e).h) Then
                Enemies(e).active = 0
                Sound 100, 5
                Player.health = Player.health - 20
            End If
        End If
    Next e
End Sub

Function CheckBoxCollision (x1 As Single, y1 As Single, w1 As Integer, h1 As Integer, x2 As Single, y2 As Single, w2 As Integer, h2 As Integer)
    If x1 < x2 + w2 And x1 + w1 > x2 And y1 < y2 + h2 And y1 + h1 > y2 Then
        CheckBoxCollision = -1
    Else
        CheckBoxCollision = 0
    End If
End Function

Sub DrawGame
    Dim pCol As _Unsigned Long, eCol As _Unsigned Long, hCol As _Unsigned Long
    Dim i As Integer
    Cls
    DrawStars

    pCol = _RGB32(0, 255, 0)
    If Player.health <= 30 Then pCol = _RGB32(255, 0, 0)

    Line (Player.x + Player.w / 2, Player.y)-(Player.x + Player.w, Player.y + Player.h), pCol
    Line (Player.x + Player.w, Player.y + Player.h)-(Player.x, Player.y + Player.h), pCol
    Line (Player.x, Player.y + Player.h)-(Player.x + Player.w / 2, Player.y), pCol

    If _KeyDown(18432) Then
        Line (Player.x + Player.w / 2 - 5, Player.y + Player.h)-(Player.x + Player.w / 2, Player.y + Player.h + Int(Rnd * 15) + 5), _RGB32(255, 165, 0)
        Line (Player.x + Player.w / 2, Player.y + Player.h + Int(Rnd * 15) + 5)-(Player.x + Player.w / 2 + 5, Player.y + Player.h), _RGB32(255, 165, 0)
    End If

    For i = 1 To MAX_BULLETS
        If Bullets(i).active = 1 Then
            Line (Bullets(i).x, Bullets(i).y)-(Bullets(i).x + Bullets(i).w, Bullets(i).y + Bullets(i).h), _RGB32(255, 255, 0), BF
        End If
    Next i

    For i = 1 To MAX_ENEMIES
        If Enemies(i).active = 1 Then
            Select Case Enemies(i).enemyType
                Case 1
                    eCol = _RGB32(255, 100, 100)
                    Circle (Enemies(i).x + Enemies(i).w / 2, Enemies(i).y + Enemies(i).h / 2), Enemies(i).w / 2, eCol
                Case 2
                    eCol = _RGB32(150, 150, 255)
                    Line (Enemies(i).x, Enemies(i).y)-(Enemies(i).x + Enemies(i).w, Enemies(i).y + Enemies(i).h), eCol, B
                    Line (Enemies(i).x + 5, Enemies(i).y + 5)-(Enemies(i).x + Enemies(i).w - 5, Enemies(i).y + Enemies(i).h - 5), eCol, BF
                Case 3
                    eCol = _RGB32(255, 100, 255)
                    Line (Enemies(i).x + Enemies(i).w / 2, Enemies(i).y)-(Enemies(i).x + Enemies(i).w, Enemies(i).y + Enemies(i).h / 2), eCol
                    Line (Enemies(i).x + Enemies(i).w, Enemies(i).y + Enemies(i).h / 2)-(Enemies(i).x + Enemies(i).w / 2, Enemies(i).y + Enemies(i).h), eCol
                    Line (Enemies(i).x + Enemies(i).w / 2, Enemies(i).y + Enemies(i).h)-(Enemies(i).x, Enemies(i).y + Enemies(i).h / 2), eCol
                    Line (Enemies(i).x, Enemies(i).y + Enemies(i).h / 2)-(Enemies(i).x + Enemies(i).w / 2, Enemies(i).y), eCol
            End Select
        End If
    Next i

    Color _RGB32(255, 255, 255)
    _PrintString (10, 10), "SCORE: " + LTrim$(Str$(Player.score))
    _PrintString (10, 30), "LEVEL: " + LTrim$(Str$(Player.level))

    Color _RGB32(255, 255, 255)
    _PrintString (SCREEN_WIDTH - 150, 10), "HEALTH"
    Line (SCREEN_WIDTH - 150, 30)-(SCREEN_WIDTH - 50, 45), _RGB32(100, 100, 100), B
    If Player.health > 0 Then
        hCol = _RGB32(0, 255, 0)
        If Player.health < 50 Then hCol = _RGB32(255, 255, 0)
        If Player.health < 25 Then hCol = _RGB32(255, 0, 0)
        Line (SCREEN_WIDTH - 149, 31)-(SCREEN_WIDTH - 150 + Player.health, 44), hCol, BF
    End If
End Sub

' -------------------------------------------------------------------------
' STATE: GAME OVER
' -------------------------------------------------------------------------
Sub UpdateGameOver
    UpdateStars
    If _KeyDown(32) Then
        GameState = "MENU"
        While InKey$ <> "": Wend
    End If
End Sub

Sub DrawGameOver
    Dim txt As String
    Cls
    DrawStars

    Color _RGB32(255, 0, 0)
    txt$ = "GAME OVER"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 250), txt$

    Color _RGB32(255, 255, 255)
    txt$ = "FINAL SCORE: " + LTrim$(Str$(Player.score))
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 300), txt$

    txt$ = "Press SPACE to Return to Menu"
    _PrintString (SCREEN_WIDTH / 2 - Len(txt$) * 4, 350), txt$
End Sub

' -------------------------------------------------------------------------
' UTILITIES
' -------------------------------------------------------------------------
Sub UpdateStars
    Dim i As Integer
    For i = 1 To MAX_STARS
        Stars(i).y = Stars(i).y + Stars(i).speed
        If Stars(i).y > SCREEN_HEIGHT Then
            Stars(i).y = 0
            Stars(i).x = Rnd * SCREEN_WIDTH
        End If
    Next i
End Sub

Sub DrawStars
    Dim i As Integer
    For i = 1 To MAX_STARS
        PSet (Stars(i).x, Stars(i).y), Stars(i).col
    Next i
End Sub
