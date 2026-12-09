' lineup v3.0.0 - ASCII minesweeper
' compile: ./qb64 -x lineup.bas -o lineup
' built together with Claude (Anthropic), 2026-08-15 SAT.

CONST BOARDTOP = 6
DIM SHARED qa AS INTEGER
qa = (LCASE$(COMMAND$) = "--qa")

DIM SHARED nRows AS INTEGER, nCols AS INTEGER, nMines AS LONG
DIM SHARED mineArr() AS INTEGER
DIM SHARED stArr() AS INTEGER
DIM SHARED curR AS INTEGER, curC AS INTEGER
DIM SHARED flagsLeft AS LONG
DIM SHARED revealedSafe AS LONG
DIM SHARED totalSafe AS LONG
DIM SHARED gameResult AS INTEGER ' 0=playing 1=win 2=lose
DIM SHARED lastHitR AS INTEGER, lastHitC AS INTEGER
DIM SHARED rowLabelW AS INTEGER, boardLeft AS INTEGER
DIM SHARED numColor(1 TO 8) AS INTEGER
DIM SHARED restartRequested AS INTEGER
DIM SHARED firstMoveDone AS INTEGER
DIM SHARED bxH AS STRING, bxV AS STRING, bxTL AS STRING, bxTR AS STRING, bxBL AS STRING, bxBR AS STRING
DIM SHARED bxDH AS STRING, bxDV AS STRING, bxDTL AS STRING, bxDTR AS STRING, bxDBL AS STRING, bxDBR AS STRING

numColor(1) = 9: numColor(2) = 10: numColor(3) = 12: numColor(4) = 1
numColor(5) = 4: numColor(6) = 3: numColor(7) = 5: numColor(8) = 7

bxH = CHR$(196): bxV = CHR$(179): bxTL = CHR$(218): bxTR = CHR$(191): bxBL = CHR$(192): bxBR = CHR$(217)
bxDH = CHR$(205): bxDV = CHR$(186): bxDTL = CHR$(201): bxDTR = CHR$(187): bxDBL = CHR$(200): bxDBR = CHR$(188)

RANDOMIZE TIMER

DIM defRows AS LONG, defCols AS LONG, defMines AS LONG
defRows = 7
defCols = 20
defMines = INT(defRows * defCols * 0.14)
IF defMines < 1 THEN defMines = 1

DIM ans AS STRING, choice AS STRING
DIM askParams AS INTEGER
askParams = -1

DO
    IF askParams THEN CALL ShowTitleAndGetParams(defRows, defCols, defMines)
    REDIM SHARED mineArr(1 TO nRows, 1 TO nCols) AS INTEGER
    REDIM SHARED stArr(1 TO nRows, 1 TO nCols) AS INTEGER
    CALL NewGame
    CALL DrawBoard
    IF qa THEN CALL RunQa

    restartRequested = 0
    DO
        CALL PumpKeys
        _LIMIT 60
    LOOP UNTIL gameResult <> 0 OR restartRequested <> 0

    IF restartRequested <> 0 THEN
        askParams = 0
    ELSE
        CALL DrawBoard
        CALL ShowEndMessage

        defRows = nRows
        defCols = nCols
        defMines = nMines

        CALL FlushKeyboard
        LOCATE BOARDTOP + nRows + 7, 1
        COLOR 15, 0
        PRINT "Play again? (S)ame settings / (N)ew settings / (Q)uit [S]: ";
        DO
            _LIMIT 60
            ans = INKEY$
            IF ans = CHR$(27) THEN SYSTEM
        LOOP UNTIL ans <> ""
        choice = UCASE$(LEFT$(ans + " ", 1))

        IF choice = "Q" THEN
            EXIT DO
        ELSEIF choice = "N" THEN
            askParams = -1
        ELSE
            askParams = 0
        END IF
    END IF
LOOP

SYSTEM

SUB ShowTitleAndGetParams (defR AS LONG, defC AS LONG, defM AS LONG)
    DIM r AS LONG, c AS LONG, m AS LONG, maxM AS LONG
    DIM titleText AS STRING, innerW AS INTEGER

    IF qa THEN
        nRows = 7: nCols = 20: nMines = 19
        EXIT SUB
    END IF
    CLS
    COLOR 15, 0
    titleText = "l i n e u p   -   Minesweeper v3.0.0"
    innerW = LEN(titleText) + 4
    PRINT bxDTL; STRING$(innerW, bxDH); bxDTR
    PRINT bxDV; "  "; titleText; "  "; bxDV
    PRINT bxDBL; STRING$(innerW, bxDH); bxDBR
    PRINT

    COLOR 7, 0
    DO
        r = ReadPositiveLong("Rows", defR)
        c = ReadPositiveLong("Cols", defC)
        IF r >= 2 AND r <= 10 AND c >= 2 AND c <= 35 THEN EXIT DO
        PRINT "Use 2-10 rows and 2-35 columns to fit the console screen."
    LOOP

    maxM = CLNG(r) * CLNG(c) - 1
    IF defM < 1 THEN defM = 1
    m = ReadPositiveLong("Mines", defM)
    IF m > maxM THEN m = maxM
    IF m < 1 THEN m = 1

    nRows = r
    nCols = c
    nMines = m
END SUB

FUNCTION ReadPositiveLong& (prompt AS STRING, defVal AS LONG)
    DIM s AS STRING, v AS LONG
    DO
        PRINT prompt; " ["; LTRIM$(STR$(defVal)); "]: ";
        LINE INPUT s
        IF s = "" THEN
            v = defVal
            EXIT DO
        END IF
        v = VAL(s)
        IF v > 0 THEN EXIT DO
        PRINT "Please enter a positive whole number."
    LOOP
    ReadPositiveLong = v
END FUNCTION

SUB FlushKeyboard
    ' drop any keys buffered while polling _KEYHIT during play, so they
    ' don't spill into the next LINE INPUT prompt
    DIM dummy AS LONG
    _KEYCLEAR
    DO
        dummy = _KEYHIT
    LOOP WHILE dummy <> 0
    DO WHILE INKEY$ <> ""
    LOOP
END SUB

SUB NewGame
    ' mines are placed on the first reveal instead of here, so the very
    ' first cell opened can never be a mine
    firstMoveDone = 0

    curR = 1
    curC = 1
    flagsLeft = nMines
    revealedSafe = 0
    totalSafe = CLNG(nRows) * CLNG(nCols) - nMines
    gameResult = 0
    lastHitR = 0
    lastHitC = 0

    rowLabelW = LEN(LTRIM$(STR$(nRows)))
    IF rowLabelW < 1 THEN rowLabelW = 1
    boardLeft = rowLabelW + 1
END SUB

SUB PlaceMines (exR AS INTEGER, exC AS INTEGER)
    DIM placed AS LONG, r AS INTEGER, c AS INTEGER
    DIM dr AS INTEGER, dc AS INTEGER, nr AS INTEGER, nc AS INTEGER, cnt AS INTEGER

    placed = 0
    DO WHILE placed < nMines
        r = INT(RND * nRows) + 1
        c = INT(RND * nCols) + 1
        IF mineArr(r, c) <> -1 AND (r <> exR OR c <> exC) THEN
            mineArr(r, c) = -1
            placed = placed + 1
        END IF
    LOOP

    FOR r = 1 TO nRows
        FOR c = 1 TO nCols
            IF mineArr(r, c) <> -1 THEN
                cnt = 0
                FOR dr = -1 TO 1
                    FOR dc = -1 TO 1
                        IF dr <> 0 OR dc <> 0 THEN
                            nr = r + dr
                            nc = c + dc
                            IF nr >= 1 AND nr <= nRows AND nc >= 1 AND nc <= nCols THEN
                                IF mineArr(nr, nc) = -1 THEN cnt = cnt + 1
                            END IF
                        END IF
                    NEXT dc
                NEXT dr
                mineArr(r, c) = cnt
            END IF
        NEXT c
    NEXT r
END SUB

SUB PumpKeys
    DIM k AS LONG, needRedraw AS INTEGER
    needRedraw = 0

    DO
        k = _KEYHIT
        IF k = 0 THEN EXIT DO
        needRedraw = -1

        SELECT CASE k
            CASE 18432, 119, 87, 107, 75 ' up: uparrow / w / W / k / K
                IF curR > 1 THEN curR = curR - 1
            CASE 20480, 115, 83, 106, 74 ' down: downarrow / s / S / j / J
                IF curR < nRows THEN curR = curR + 1
            CASE 19200, 97, 65, 104, 72 ' left: leftarrow / a / A / h / H
                IF curC > 1 THEN curC = curC - 1
            CASE 19712, 100, 68, 108, 76 ' right: rightarrow / d / D / l / L
                IF curC < nCols THEN curC = curC + 1
            CASE 121, 89 ' y / Y : up-left
                IF curR > 1 THEN curR = curR - 1
                IF curC > 1 THEN curC = curC - 1
            CASE 117, 85 ' u / U : up-right
                IF curR > 1 THEN curR = curR - 1
                IF curC < nCols THEN curC = curC + 1
            CASE 98, 66 ' b / B : down-left
                IF curR < nRows THEN curR = curR + 1
                IF curC > 1 THEN curC = curC - 1
            CASE 110, 78 ' n / N : down-right
                IF curR < nRows THEN curR = curR + 1
                IF curC < nCols THEN curC = curC + 1
            CASE 44, 32 ' comma / Space: reveal (controller A)
                CALL RevealCell(curR, curC)
            CASE 46, 100306, 100305 ' period / Ctrl: cycle flag (controller B)
                CALL CycleFlag(curR, curC)
            CASE 102, 70, 109, 77 ' f / F / m / M : mark flag
                CALL SetMark(curR, curC, 2)
            CASE 48, 99, 67 ' 0 / c / C : clear mark
                CALL SetMark(curR, curC, 0)
            CASE 47, 120, 88 ' slash / x / X : chord on a revealed number, mark question otherwise
                IF stArr(curR, curC) = 1 THEN
                    CALL ChordOpen(curR, curC)
                ELSE
                    CALL SetMark(curR, curC, 3)
                END IF
            CASE 82, 114, 13 ' R / r / Enter : start a new game now
                restartRequested = -1
            CASE 27 ' ESC
                SYSTEM
        END SELECT

        IF gameResult <> 0 OR restartRequested <> 0 THEN EXIT DO
    LOOP

    IF needRedraw THEN CALL DrawBoard
END SUB

SUB RevealCell (r AS INTEGER, c AS INTEGER)
    IF stArr(r, c) <> 0 THEN EXIT SUB

    IF firstMoveDone = 0 THEN
        CALL PlaceMines(r, c)
        firstMoveDone = -1
    END IF

    CALL RevealOne(r, c)

    ' mine-hit detection is checked first: a loss from this reveal must never
    ' be overwritten by a win, even though RevealOne can only set gameResult
    ' to 2 (never resets it), this mirrors the same rule ChordOpen relies on
    IF gameResult <> 2 THEN
        IF revealedSafe >= totalSafe THEN gameResult = 1
    END IF
END SUB

' reveals a single hidden/question cell (mine or safe) without deciding
' win/lose - callers batch these up (see ChordOpen) and settle the result once
SUB RevealOne (r AS INTEGER, c AS INTEGER)
    IF mineArr(r, c) = -1 THEN
        stArr(r, c) = 1
        lastHitR = r
        lastHitC = c
        gameResult = 2
        EXIT SUB
    END IF

    IF mineArr(r, c) = 0 THEN
        CALL FloodReveal(r, c)
    ELSE
        stArr(r, c) = 1
        revealedSafe = revealedSafe + 1
    END IF
END SUB

SUB ChordOpen (r AS INTEGER, c AS INTEGER)
    ' "chord": if a revealed number's flagged-neighbor count matches the
    ' number, press all of its still-hidden/question neighbors at once.
    DIM dr AS INTEGER, dc AS INTEGER, nr AS INTEGER, nc AS INTEGER, flagCount AS INTEGER

    IF stArr(r, c) <> 1 THEN EXIT SUB
    IF mineArr(r, c) <= 0 THEN EXIT SUB

    flagCount = 0
    FOR dr = -1 TO 1
        FOR dc = -1 TO 1
            IF dr <> 0 OR dc <> 0 THEN
                nr = r + dr
                nc = c + dc
                IF nr >= 1 AND nr <= nRows AND nc >= 1 AND nc <= nCols THEN
                    IF stArr(nr, nc) = 2 THEN flagCount = flagCount + 1
                END IF
            END IF
        NEXT dc
    NEXT dr

    IF flagCount <> mineArr(r, c) THEN EXIT SUB

    ' reveal every non-flagged, non-revealed neighbor; RevealOne never
    ' resets gameResult, so a mine hit here can't be masked by a later
    ' neighbor completing the board - mine detection always wins
    FOR dr = -1 TO 1
        FOR dc = -1 TO 1
            IF dr <> 0 OR dc <> 0 THEN
                nr = r + dr
                nc = c + dc
                IF nr >= 1 AND nr <= nRows AND nc >= 1 AND nc <= nCols THEN
                    IF stArr(nr, nc) <> 1 AND stArr(nr, nc) <> 2 THEN
                        CALL RevealOne(nr, nc)
                    END IF
                END IF
            END IF
        NEXT dc
    NEXT dr

    IF gameResult <> 2 THEN
        IF revealedSafe >= totalSafe THEN gameResult = 1
    END IF
END SUB

SUB FloodReveal (startR AS INTEGER, startC AS INTEGER)
    DIM sp AS LONG, top AS LONG
    DIM r AS INTEGER, c AS INTEGER, dr AS INTEGER, dc AS INTEGER, nr AS INTEGER, nc AS INTEGER
    top = CLNG(nRows) * CLNG(nCols)
    DIM stackR(1 TO top) AS INTEGER
    DIM stackC(1 TO top) AS INTEGER

    sp = 1
    stackR(sp) = startR
    stackC(sp) = startC
    stArr(startR, startC) = 1
    revealedSafe = revealedSafe + 1

    DO WHILE sp > 0
        r = stackR(sp)
        c = stackC(sp)
        sp = sp - 1

        IF mineArr(r, c) = 0 THEN
            FOR dr = -1 TO 1
                FOR dc = -1 TO 1
                    IF dr <> 0 OR dc <> 0 THEN
                        nr = r + dr
                        nc = c + dc
                        IF nr >= 1 AND nr <= nRows AND nc >= 1 AND nc <= nCols THEN
                            IF stArr(nr, nc) = 0 THEN
                                stArr(nr, nc) = 1
                                revealedSafe = revealedSafe + 1
                                sp = sp + 1
                                stackR(sp) = nr
                                stackC(sp) = nc
                            END IF
                        END IF
                    END IF
                NEXT dc
            NEXT dr
        END IF
    LOOP
END SUB

SUB CycleFlag (r AS INTEGER, c AS INTEGER)
    ' cycle: hidden -> flagged -> question -> hidden ...
    SELECT CASE stArr(r, c)
        CASE 1
            ' revealed: no effect
        CASE 0
            CALL SetMark(r, c, 2)
        CASE 2
            CALL SetMark(r, c, 3)
        CASE 3
            CALL SetMark(r, c, 0)
    END SELECT
END SUB

SUB SetMark (r AS INTEGER, c AS INTEGER, newState AS INTEGER)
    ' directly set a hidden/flagged/question cell to newState (0/2/3);
    ' revealed cells are untouched, flagsLeft only tracks state 2
    IF stArr(r, c) = 1 THEN EXIT SUB
    IF stArr(r, c) = 2 AND newState <> 2 THEN flagsLeft = flagsLeft + 1
    IF stArr(r, c) <> 2 AND newState = 2 THEN flagsLeft = flagsLeft - 1
    stArr(r, c) = newState
END SUB

SUB CellVisual (r AS INTEGER, c AS INTEGER, sym AS STRING, fg AS INTEGER, bg AS INTEGER)
    DIM isCursor AS INTEGER
    isCursor = (r = curR AND c = curC)

    bg = 0
    IF isCursor THEN bg = 7

    IF gameResult = 2 AND mineArr(r, c) = -1 THEN
        sym = "*"
        IF r = lastHitR AND c = lastHitC THEN
            fg = 15
            bg = 4
        ELSE
            IF isCursor THEN fg = 0 ELSE fg = 12
        END IF
        EXIT SUB
    END IF

    IF gameResult = 1 AND mineArr(r, c) = -1 THEN
        sym = "F"
        IF isCursor THEN fg = 0 ELSE fg = 14
        EXIT SUB
    END IF

    SELECT CASE stArr(r, c)
        CASE 0
            sym = "."
            IF isCursor THEN fg = 0 ELSE fg = 8
        CASE 2
            sym = "F"
            IF isCursor THEN fg = 0 ELSE fg = 14
        CASE 3
            sym = "?"
            IF isCursor THEN fg = 0 ELSE fg = 11
        CASE 1
            IF mineArr(r, c) = 0 THEN
                sym = " "
                IF isCursor THEN fg = 0 ELSE fg = 7
            ELSE
                sym = LTRIM$(STR$(mineArr(r, c)))
                IF isCursor THEN fg = 0 ELSE fg = numColor(mineArr(r, c))
            END IF
    END SELECT
END SUB

SUB DrawBoard
    DIM r AS INTEGER, c AS INTEGER
    DIM sym AS STRING, fg AS INTEGER, bg AS INTEGER
    DIM label AS STRING

    LOCATE 1, 1
    COLOR 15, 0
    PRINT "lineup v3.0.0                                  "

    LOCATE 3, 1
    COLOR 14, 0
    IF gameResult = 1 THEN
        PRINT "Mines remaining: 0        "
    ELSE
        PRINT "Mines remaining: "; LTRIM$(STR$(flagsLeft)); "        "
    END IF

    LOCATE 5, boardLeft + 1
    COLOR 8, 0
    FOR c = 1 TO nCols
        PRINT CHR$(65 + ((c - 1) MOD 26)); " ";
    NEXT c

    LOCATE BOARDTOP, boardLeft
    COLOR 8, 0
    PRINT bxTL; STRING$(nCols * 2, bxH); bxTR

    FOR r = 1 TO nRows
        LOCATE BOARDTOP + r, 1
        COLOR 8, 0
        label = SPACE$(rowLabelW) + LTRIM$(STR$(nRows - r + 1))
        PRINT RIGHT$(label, rowLabelW); bxV;

        FOR c = 1 TO nCols
            CALL CellVisual(r, c, sym, fg, bg)
            COLOR fg, bg
            PRINT sym; " ";
        NEXT c
        COLOR 8, 0
        PRINT bxV
    NEXT r

    LOCATE BOARDTOP + nRows + 1, boardLeft
    COLOR 8, 0
    PRINT bxBL; STRING$(nCols * 2, bxH); bxBR

    LOCATE BOARDTOP + nRows + 3, 1
    COLOR 7, 0
    PRINT "move: arrows/wasd/hjkl+yubn"
    LOCATE BOARDTOP + nRows + 4, 1
    PRINT "Space open  Ctrl flag  X chord/?  Enter new  Esc quit"

    LOCATE BOARDTOP + nRows + 6, 1
    PRINT SPACE$(60)
    LOCATE BOARDTOP + nRows + 7, 1
    PRINT SPACE$(60)
END SUB

SUB ShowEndMessage
    LOCATE BOARDTOP + nRows + 6, 1
    COLOR 15, 0
    IF gameResult = 1 THEN
        PRINT "You win! All safe cells cleared.              "
    ELSE
        PRINT "Boom! You hit a mine. Game over.              "
    END IF
END SUB

' Bounded validation uses the original reveal, flag, win and loss routines.
SUB RunQa
    DIM r AS INTEGER, c AS INTEGER, mines AS INTEGER
    CALL RevealCell(curR, curC)
    IF mineArr(1, 1) = -1 OR revealedSafe < 1 THEN SYSTEM 62
    FOR r = 1 TO nRows
        FOR c = 1 TO nCols
            IF mineArr(r, c) = -1 THEN
                mines = mines + 1
                CALL CycleFlag(r, c)
                IF stArr(r, c) <> 2 THEN SYSTEM 62
            ELSE
                CALL RevealCell(r, c)
            END IF
        NEXT c
    NEXT r
    CALL DrawBoard
    _DISPLAY
    IF mines <> nMines OR flagsLeft <> 0 OR gameResult <> 1 THEN SYSTEM 62
    FOR r = 1 TO nRows
        FOR c = 1 TO nCols
            IF mineArr(r, c) = -1 THEN
                CALL SetMark(r, c, 0)
                CALL RevealCell(r, c)
                IF gameResult <> 2 THEN SYSTEM 62
                OPEN "lineup-minesweeper-ok.txt" FOR OUTPUT AS #1
                PRINT #1, "frames=2 safe="; revealedSafe; " mines="; mines; " win-and-loss=ok"
                CLOSE #1
                SYSTEM
            END IF
        NEXT c
    NEXT r
    SYSTEM 62
END SUB
