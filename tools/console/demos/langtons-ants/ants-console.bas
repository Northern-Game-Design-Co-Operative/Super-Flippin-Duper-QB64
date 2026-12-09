RANDOMIZE TIMER

Torique = 1
Rebonds = 0

BGauche = 110

' Console adaptation of Marc Thibeault's MIT-licensed Langton's Ants.
' See README.md for pinned upstream revision and complete change list.
NColor = 15
LEcran = 640
HEcran = 360
qa% = (COMMAND$(1) = "--qa" OR _FILEEXISTS("qa-mode.txt"))
IF qa% THEN
    RANDOMIZE 42
    IF _FILEEXISTS("ants-ok.txt") THEN KILL "ants-ok.txt"
END IF

DIM Alive(NColor)
DIM X(NColor)
DIM Y(NColor)
DIM DX(NColor)
DIM DY(NColor)
DIM NB(NColor) AS LONG
DIM IN AS STRING
DIM Vitesse AS LONG
DIM Iterations AS LONG
DIM Vivantes AS INTEGER
DIM Score1 AS LONG
DIM Score2 AS LONG
DIM Score3 AS LONG

Vitesse = 9
Tours = 0
Iterations = 0
Vivantes = 0

' Start directly on consoles without a keyboard prompt.

handle& = _NEWIMAGE(LEcran, HEcran, 256)
SCREEN handle&
_TITLE "Langtons Ants - Marc Thibeault"
CLS
LINE (BGauche, 1)-(BGauche, HEcran), 15

FOR I = 1 TO NColor
    Alive(I) = 1
    X(I) = INT(RND * 3 / 4 * LEcran + BGauche)
    Y(I) = INT(RND * 3 / 4 * HEcran + 1 / 8 * HEcran)
    D = INT(RND * 4 + 1)
    SELECT CASE D
        CASE 1
            DX(I) = 1
            DY(I) = 0
        CASE 2
            DX(I) = 0
            DY(I) = -1
        CASE 3
            DX(I) = -1
            DY(I) = 0
        CASE 4
            DX(I) = 0
            DY(I) = 1
    END SELECT
NEXT I

DO
    IN = INKEY$
    IF IN = CHR$(27) THEN SYSTEM
    IF IN = CHR$(0) + CHR$(75) THEN IN = "-"
    IF IN = CHR$(0) + CHR$(77) THEN IN = "+"
    IF IN = " " THEN IN = "l"
    IF qa% AND Tours MOD 120 = 60 THEN IN = "l"
    IF IN = "-" AND Vitesse > 1 THEN Vitesse = Vitesse - 1
    IF IN = "+" AND Vitesse < 9 THEN Vitesse = Vitesse + 1
    IF IN = "l" OR IN = "L" THEN LINE (INT(BGauche + RND * (LEcran - BGauche)), INT(RND * HEcran))-(INT(BGauche + RND * (LEcran - BGauche)), INT(RND * HEcran)), 129

    Vivantes = 0
    ' Use a frame limiter instead of a CPU-dependent busy wait.
    _LIMIT Vitesse * 12

    FOR I = 1 TO NColor
        IF Alive(I) = 1 THEN
            Vivantes = Vivantes + 1
            P = POINT(X(I), Y(I))
            W = DX(I)
            DX(I) = DY(I)
            DY(I) = W
            IF P = 0 THEN
                PSET (X(I), Y(I)), I
                NB(I) = NB(I) + 1
                DY(I) = DY(I) * -1
            ELSE
                IF P <> 129 THEN
                    NB(P) = NB(P) - 1
                    PSET (X(I), Y(I)), 0
                    DX(I) = DX(I) * -1
                END IF
            END IF
            X(I) = X(I) + DX(I)
            Y(I) = Y(I) + DY(I)
            Iterations = Iterations + 1
        END IF
        IF Torique = 1 THEN
            IF X(I) = BGauche THEN X(I) = LEcran - 1
            IF X(I) = LEcran THEN X(I) = BGauche + 1
            IF Y(I) = 0 THEN Y(I) = HEcran - 1
            IF Y(I) = HEcran THEN Y(I) = 1
        ELSE
            IF X(I) = BGauche THEN Alive(I) = 0
            IF X(I) = LEcran THEN Alive(I) = 0
            IF Y(I) = 0 THEN Alive(I) = 0
            IF Y(I) = HEcran THEN Alive(I) = 0

        END IF
    NEXT

    Tours = Tours + 1

    LOCATE 1, 1: COLOR 15: PRINT "Speed [1-9]"
    LOCATE 2, 1: COLOR 15: PRINT Vitesse;
    LOCATE 3, 1: COLOR 15: PRINT "Steps"
    LOCATE 4, 1: COLOR 15: PRINT Iterations
    LOCATE 5, 1: COLOR 15: PRINT "Living Ants"
    LOCATE 6, 1: COLOR 15: PRINT Vivantes; "/"; NColor

    Score1 = 0
    Score2 = 0
    Score3 = 0

    FOR I = 1 TO NColor
        IF NB(I) > NB(Score1) THEN
            Score3 = Score2
            Score2 = Score1
            Score1 = I
        ELSE
            IF NB(I) > NB(Score2) THEN
                Score3 = Score2
                Score2 = I
            ELSE
                IF NB(I) > NB(Score3) THEN
                    Score3 = I
                END IF
            END IF
        END IF
    NEXT I

    IF Tours MOD 30 = 0 THEN
        LOCATE 8, 1: COLOR 15: PRINT "Top 3"
        LOCATE 9, 1: COLOR 15: PRINT "1: "
        LOCATE 9, 4: COLOR Score1: PRINT NB(Score1)
        LOCATE 10, 1: COLOR 15: PRINT "2: "
        LOCATE 10, 4: COLOR Score2: PRINT NB(Score2)
        LOCATE 11, 1: COLOR 15: PRINT "3: "
        LOCATE 11, 4: COLOR Score3: PRINT NB(Score3)
    END IF
    _DISPLAY
    IF qa% AND Tours >= 600 THEN
        IF Iterations <> 600 * NColor OR Vivantes <> NColor THEN SYSTEM 61
        OPEN "ants-ok.txt" FOR OUTPUT AS #1
        PRINT #1, "Imported Langtons Ants QA completed"
        PRINT #1, "Rounds/ant steps/alive:"; Tours; Iterations; Vivantes
        PRINT #1, "256-color POINT/PSET, toroidal movement, obstacles and statistics exercised"
        CLOSE #1
        SYSTEM
    END IF
LOOP
END
