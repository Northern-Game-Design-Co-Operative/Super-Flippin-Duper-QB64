' MP3 Visualizer. The bundled techno loop and its CC0 notice are in assets/.
OPTION _EXPLICIT
CONST ScreenWidth = 640, ScreenHeight = 360
CONST FFTSize = 1024, BandCount = 24
CONST Pi2 = 6.283185307179586#

DIM pcm AS _MEM, music AS LONG, qaMode AS INTEGER, paused AS INTEGER
DIM frameBytes AS _OFFSET, totalFrames AS _OFFSET, firstFrame AS _OFFSET
DIM sampleAddress AS _OFFSET, sampleRate AS LONG
DIM duration AS DOUBLE, position AS DOUBLE
DIM framesRendered AS LONG, furthest AS DOUBLE, strongest AS SINGLE
DIM peakBin AS LONG, initialPeakBin AS LONG, spectrumChanged AS INTEGER
DIM i AS LONG, j AS LONG, k AS LONG, bit AS LONG, hit AS LONG
DIM span AS LONG, halfSpan AS LONG, stride AS LONG, oddIndex AS LONG
DIM band AS LONG, x AS LONG, y AS LONG, lastY AS LONG, leftX AS LONG, height AS LONG
DIM sample AS SINGLE, realPart AS SINGLE, imagPart AS SINGLE
DIM power AS SINGLE, peakPower AS SINGLE, magnitude AS SINGLE
DIM waveform(FFTSize - 1) AS SINGLE, taper(FFTSize - 1) AS SINGLE
DIM fftReal(FFTSize - 1) AS SINGLE, fftImag(FFTSize - 1) AS SINGLE
DIM reverseBits(FFTSize - 1) AS LONG, edge(BandCount) AS LONG
DIM twiddleReal(FFTSize \ 2 - 1) AS SINGLE, twiddleImag(FFTSize \ 2 - 1) AS SINGLE
DIM level(BandCount - 1) AS SINGLE, hold(BandCount - 1) AS SINGLE
DIM ink(BandCount - 1) AS _UNSIGNED LONG

SCREEN _NEWIMAGE(ScreenWidth, ScreenHeight, 32)
_TITLE "MP3 Visualizer"
qaMode = (COMMAND$(1) = "--qa")
music = _SNDOPEN("techno-loop.mp3")
IF music < 1 THEN music = _SNDOPEN("assets/techno-loop.mp3")
IF music < 1 THEN DemoError "Could not open techno-loop.mp3.", qaMode
pcm = _MEMSOUND(music, 0)
IF pcm.SIZE = 0 OR pcm.TYPE <> 4 OR pcm.ELEMENTSIZE < 4 THEN
    _SNDCLOSE music
    DemoError "Could not read the decoded MP3 samples.", qaMode
END IF
sampleRate = _SNDRATE
duration = _SNDLEN(music)
frameBytes = pcm.ELEMENTSIZE
totalFrames = pcm.SIZE \ frameBytes
IF sampleRate <= 0 OR duration <= 0 OR totalFrames < FFTSize THEN
    _SNDCLOSE music
    DemoError "The MP3 does not contain enough audio to visualize.", qaMode
END IF

' Prepare the Hann window, FFT input order and rotation factors once.
FOR i = 0 TO FFTSize - 1
    taper(i) = .5 - .5 * COS(Pi2 * i / (FFTSize - 1))
    reverseBits(i) = j
    bit = FFTSize \ 2
    DO WHILE bit > 0 AND (j AND bit) <> 0
        j = j XOR bit
        bit = bit \ 2
    LOOP
    j = j XOR bit
NEXT i
FOR i = 0 TO FFTSize \ 2 - 1
    twiddleReal(i) = COS(Pi2 * i / FFTSize)
    twiddleImag(i) = -SIN(Pi2 * i / FFTSize)
NEXT i
edge(0) = 1
FOR band = 0 TO BandCount - 1
    edge(band + 1) = INT((FFTSize \ 2) ^ ((band + 1) / BandCount))
    IF edge(band + 1) <= edge(band) THEN edge(band + 1) = edge(band) + 1
    ink(band) = _RGB32(36 + band * 8, 221 - band * 5, 236 + band \ 2)
NEXT band

_SNDVOL music, .7
_SNDLOOP music
DO
    hit = _KEYHIT
    IF hit = 27 THEN EXIT DO
    IF hit = 13 OR hit = 32 THEN
        paused = NOT paused
        IF paused THEN _SNDPAUSE music ELSE _SNDLOOP music
    END IF

    position = _SNDGETPOS(music)
    firstFrame = INT(position * sampleRate)
    IF firstFrame < 0 THEN firstFrame = 0
    IF firstFrame > totalFrames - FFTSize THEN firstFrame = totalFrames - FFTSize
    sampleAddress = pcm.OFFSET + firstFrame * frameBytes
    FOR i = 0 TO FFTSize - 1
        sample = _MEMGET(pcm, sampleAddress, SINGLE)
        IF frameBytes >= 8 THEN sample = (sample + _MEMGET(pcm, sampleAddress + 4, SINGLE)) * .5
        waveform(i) = sample
        fftReal(reverseBits(i)) = sample * taper(i)
        fftImag(reverseBits(i)) = 0
        sampleAddress = sampleAddress + frameBytes
    NEXT i

    span = 2
    DO WHILE span <= FFTSize
        halfSpan = span \ 2
        stride = FFTSize \ span
        FOR i = 0 TO FFTSize - 1 STEP span
            FOR j = i TO i + halfSpan - 1
                oddIndex = j + halfSpan
                k = (j - i) * stride
                realPart = fftReal(oddIndex) * twiddleReal(k) - fftImag(oddIndex) * twiddleImag(k)
                imagPart = fftReal(oddIndex) * twiddleImag(k) + fftImag(oddIndex) * twiddleReal(k)
                fftReal(oddIndex) = fftReal(j) - realPart
                fftImag(oddIndex) = fftImag(j) - imagPart
                fftReal(j) = fftReal(j) + realPart
                fftImag(j) = fftImag(j) + imagPart
            NEXT j
        NEXT i
        span = span * 2
    LOOP

    CLS , _RGB32(8, 13, 24)
    COLOR _RGB32(231, 244, 255)
    _PRINTSTRING (24, 16), "MP3 VISUALIZER"
    _PRINTSTRING (24, 38), "Techno Loop / 138 BPM"
    IF paused THEN _PRINTSTRING (552, 16), "PAUSED"
    LINE (24, 73)-(615, 204), _RGB32(16, 27, 43), BF
    FOR y = 99 TO 204 STEP 26
        LINE (24, y)-(615, y), _RGB32(36, 52, 69)
    NEXT y

    peakPower = 0
    FOR band = 0 TO BandCount - 1
        magnitude = 0
        FOR k = edge(band) TO edge(band + 1) - 1
            power = fftReal(k) * fftReal(k) + fftImag(k) * fftImag(k)
            IF power > magnitude THEN magnitude = power
            IF power > peakPower THEN peakPower = power: peakBin = k
        NEXT k
        magnitude = SQR(magnitude) * 4 / FFTSize
        height = INT(132 * LOG(1 + 60 * magnitude) / LOG(61))
        IF height > 130 THEN height = 130
        IF height < 1 THEN height = 1
        level(band) = level(band) * .54 + height * .46
        hold(band) = hold(band) - 1.5
        IF hold(band) < level(band) THEN hold(band) = level(band)
        leftX = 25 + band * 24
        LINE (leftX, 203)-(leftX + 18, 203 - level(band)), ink(band), BF
        LINE (leftX, 203 - hold(band))-(leftX + 18, 203 - hold(band)), _RGB32(229, 239, 255)
    NEXT band

    LINE (24, 224)-(615, 304), _RGB32(16, 27, 43), BF
    LINE (24, 264)-(615, 264), _RGB32(36, 52, 69)
    lastY = 264 - 37 * waveform(0)
    FOR x = 25 TO 615
        i = (x - 24) * (FFTSize - 1) \ 591
        y = 264 - 37 * waveform(i)
        LINE (x - 1, lastY)-(x, y), _RGB32(36, 228, 193)
        lastY = y
    NEXT x
    LINE (24, 316)-(615, 319), _RGB32(36, 52, 69), BF
    IF position > 0 AND position <= duration THEN
        LINE (24, 316)-(24 + 591 * position / duration, 319), _RGB32(36, 228, 193), BF
    END IF
    _PRINTSTRING (24, 333), "Space / Start: Pause     Esc / Home: Exit"
    _DISPLAY

    IF qaMode THEN
        framesRendered = framesRendered + 1
        IF position > furthest THEN furthest = position
        IF peakPower > strongest THEN strongest = peakPower
        IF peakPower > 1 THEN
            IF initialPeakBin = 0 THEN initialPeakBin = peakBin
            IF peakBin <> initialPeakBin THEN spectrumChanged = -1
        END IF
        IF framesRendered = 90 THEN EXIT DO
    END IF
    _LIMIT 30
LOOP

_SNDSTOP music
_SNDCLOSE music
IF qaMode THEN
    IF furthest < 1 OR strongest < 1 OR NOT spectrumChanged THEN SYSTEM 2
    OPEN "mp3-visualizer-ok.txt" FOR OUTPUT AS #1
    PRINT #1, "PASS: MP3 playback advanced and the spectrum changed across rendered frames."
    CLOSE #1
END IF
SYSTEM

SUB DemoError (message AS STRING, testMode AS INTEGER)
    COLOR _RGB32(255, 150, 133)
    _PRINTSTRING (24, 32), message
    _DISPLAY
    IF NOT testMode THEN _DELAY 4
    SYSTEM 1
END SUB
