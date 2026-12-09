# WAV Raiders

An original playable QB64 integration demo added for this project. This is newly
authored source, artwork and music, not an imported third-party game. All files in
this directory and the assets produced by `make-assets.py` are available under the
MIT license in `LICENSE`.

The demo combines a scrolling star field, bitmap sprites, enemies, projectiles,
collision detection, alpha particles, shield animation, controller-compatible
keyboard input, a persistent high score, compression and target-sized memory.
It deliberately uses regular QB64 drawing and sound commands.

## Build and play

From the repository root in PowerShell (Python 3 plus the usual console setup):

```powershell
python tools/console/demos/wav-raiders/make-assets.py .build/wav-raiders-assets
.\build-console.ps1 go tools/console/demos/wav-raiders/wav-raiders.bas -Assets .build/wav-raiders-assets
.\build-console.ps1 iircade tools/console/demos/wav-raiders/wav-raiders.bas -Assets .build/wav-raiders-assets -Name "WAV Raiders"
```

The generator requires a new or empty directory. On Linux/WSL use `python3` and
`bash tools/console/build.sh go|iircade SOURCE --assets DIRECTORY` instead.
For a desktop SDL build, pass `sdl-linux` to `build-game.py`, then launch `game`
with the asset directory as the working directory.

D-pad/arrows move, A/Space fires, B/left Ctrl activates the shield, Start/Enter
pauses, and Escape/Back exits. The Go Home button also exits. Shoot enemies to
increase the saved score; this is an endless test arena with no game-over screen.
Music pauses with the game; short effects already in flight finish normally.

## WAV coverage

The generator uses only Python's standard library; no audio files are downloaded.
The original music is a four-second stereo arpeggio, with a mono laser, mono
explosion and stereo shield effect. WAV formats are signed 16-bit PCM at 22,050,
32,000, 44,100 and 48,000 Hz. The program verifies all four decoded durations,
loops music, adjusts volume and plays overlapping copies of effects. The scripted
run also pauses, resumes, seeks, stops and restarts the music.

The melody now includes third and fifth harmonics for the GSG speaker retest.
Notes, timing, envelopes, stereo placement and playback gain are unchanged; this
is a change to the demo's generated instrument sound, not a compiler volume boost
or a change to other games' audio. Click the Windows app's **WAV Raiders** demo
button and compile again to generate fresh assets. An explicitly selected old
assets folder overrides demo generation and will retain its old soundtrack.

These fixtures cover common uncompressed WAV files. They do not establish support
for every WAV codec, bit depth or channel layout. Sound-state flags and successful
decoding alone do not prove that speakers receive audio.

## Bounded QA

Run the executable with `--qa` from its assets directory. For Android/device
launchers without command-line arguments, generate a separate asset directory
using `make-assets.py DIRECTORY --qa` and package that directory. A `qa-mode.txt`
asset enables the same mode. It renders 360 frames at a limit of 60 FPS, moves and
fires automatically, forces reproducible collision coverage, and tests the save
file by reopening it. Successful completion creates `wav-raiders-ok.txt` beside
the score file; it records pointer size, counters and observed audio state.

The marker is removed at the start of each QA run. Exit codes 31–34 indicate
bitness/memory/compression failure, 41–46 asset/audio decode failure, 51 save
readback failure and 52 insufficient scripted gameplay coverage. QA records audio
state without requiring a real sound device, so listen or capture audio separately.
Remove `qa-mode.txt` for interactive play (on Android it is in the app's private
files after first installation; use a different QA package ID or clear QA app data).

Physical console acceptance still includes controls, audible music/effects,
pause/resume, suspend/resume, save persistence, exit and relaunch.

On Linux/WSL, the repository's ALSA capture harness can verify non-silent PCM from
the real decoder/mixer/backend without speakers. After building a desktop SDL
executable, run:

```sh
python3 tools/console/tests/capture-audio.py .build/demo-agent-sdl/game .build/wav-raiders-assets --marker wav-raiders-ok.txt --argument=--qa
```

Replace the binary path with your own build output. For the ARM32 Go executable,
add `--qemu-arm` (requires QEMU user emulation plus ARM SDL/GLES/ALSA libraries).
This captures Linux audio only; it does not verify Android's output or physical
console speakers. The initial native run completed all 360 frames with 40 shots,
27 collisions and four shields, and produced nonzero PCM with a peak below
16-bit clipping.
