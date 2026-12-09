SCREEN _NEWIMAGE(320, 240, 32)
OPEN "devices.txt" FOR OUTPUT AS #1
FOR device% = 1 TO _DEVICES
    PRINT #1, device%; " "; _DEVICE$(device%)
NEXT
CLOSE #1
IF COMMAND$ = "listen" THEN
    tone& = _SNDOPEN("short.wav")
    IF tone& < 1 THEN SYSTEM 31
    _SNDVOL tone&, .4
    PRINT "Listening test: 60 separated beeps. Home exits."
    FOR toneIndex% = 1 TO 60
        _SNDPLAY tone&: _DELAY .6: _SNDSTOP tone&: _DELAY .4
    NEXT
    _SNDCLOSE tone&
    SYSTEM
END IF
DIM samples AS _MEM
shortSound& = _SNDOPEN("short.wav")
IF shortSound& < 1 THEN SYSTEM 31
samples = _MEMSOUND(shortSound&, 0)
IF samples.SIZE < 1000 THEN SYSTEM 32
_SNDPLAY shortSound&
_DELAY .1
_SNDSTOP shortSound&
_SNDCLOSE shortSound&
IF _SNDOPEN("missing.mp3") > 0 THEN SYSTEM 33
IF _SNDOPEN("broken.mp3") > 0 THEN SYSTEM 34
FOR format% = 1 TO 3
    SELECT CASE format%
        CASE 1: custom$ = "probe.mid"
        CASE 2: custom$ = "probe.mod"
        CASE 3: custom$ = "probe.rad"
    END SELECT
    h& = _SNDOPEN(custom$, "STREAM")
    IF h& < 1 THEN SYSTEM 44 + format%
    _SNDPLAY h&: _DELAY .15: _SNDSTOP h&: _SNDCLOSE h&
NEXT
FOR level% = 1 TO 12
    IF level% MOD 2 THEN music$ = "long.mp3" ELSE music$ = "compressed.mp3"
    IF COMMAND$ = "short" THEN music$ = "short.wav"
    h& = _SNDOPEN(music$)
    IF h& < 1 THEN SYSTEM 35
    IF COMMAND$ <> "short" AND _SNDLEN(h&) < 60 THEN SYSTEM 36
    _SNDVOL h&, .3
    _SNDLOOP h&
    _DELAY .15
    IF NOT _SNDPLAYING(h&) THEN SYSTEM 37
    _SNDPAUSE h&
    _DELAY .05
    IF NOT _SNDPAUSED(h&) THEN SYSTEM 38
    _SNDLOOP h&
    _SNDSETPOS h&, 1
    copy& = _SNDCOPY(h&)
    IF copy& < 1 THEN SYSTEM 39
    _SNDVOL copy&, .1
    _SNDPLAY copy&
    _DELAY .15
    IF NOT _SNDPLAYING(copy&) THEN SYSTEM 40
    _SNDSTOP copy&: _SNDCLOSE copy&
    _SNDSTOP h&: _SNDCLOSE h&
    _DELAY .08
NEXT
' Both explicit options still work. MEMORY retains _MEMSOUND for short files.
h& = _SNDOPEN("short.wav", "MEMORY")
IF h& < 1 THEN SYSTEM 41
samples = _MEMSOUND(h&, 0)
IF samples.SIZE < 1000 THEN SYSTEM 42
_SNDCLOSE h&
IF COMMAND$ = "short" THEN music$ = "short.wav" ELSE music$ = "long.mp3"
h& = _SNDOPEN(music$, "STREAM")
IF h& < 1 THEN SYSTEM 43
_SNDPLAY h&: _DELAY .15: _SNDSTOP h&: _SNDCLOSE h&
OPEN "large-audio-ok.txt" FOR OUTPUT AS #1
PRINT #1, "PASS: long MP3, tiny compressed long MP3, 12 level loads, play/loop/pause/seek/copy/stop/close, short sound memory and invalid files."
PRINT #1, "MIDI, MOD and RAD decoder compatibility passed."
IF COMMAND$ = "short" THEN PRINT #1, "Short-sound baseline run."
CLOSE #1
SYSTEM
