# Bundled game test suite

The compiler includes nine selectable examples: WAV Raiders, Langton's Ants,
Simple test, and six independently authored open-source projects added on
2026-12-05. Click their buttons under **Try a demo**, or use the IDs below with
the EXE's `--headless --demo` option. Adjacent assets and licenses are included
automatically. No game download is needed after extracting the compiler ZIP.

| Imported project / ID | License | Additional test coverage | Default controls |
| --- | --- | --- | --- |
| [Snake](snake/README.md) / `snake` | MIT | Indexed graphics, arrays, score-file persistence, BEEP, menus | Start twice, then D-pad; Home exits |
| [Nishikihebi](nishikihebi/README.md) / `nishikihebi` | BSD-3-Clause | Text-mode colors, `INKEY$`, dynamic arrays, collisions | Any button starts; tap A to advance; Home exits |
| [Box Zombies](box-zombies/README.md) / `box-zombies` | GPL-3.0 | Timer callbacks, structures, mouse aiming, 32-bit drawing | D-pad moves; trackball aims; A fires at pointer, B above player; Home exits |
| [Galactic Defender](galactic-defender/README.md) / `galactic-defender` | MIT | Arcade shooting, collisions, structures, synthesized sound | D-pad moves; Space starts/fires; Home exits |
| [Lineup Minesweeper](lineup-minesweeper/README.md) / `lineup-minesweeper` | MIT | Text graphics, flood reveal, flags, win/loss logic | Start three times; D-pad moves; A opens, B flags, X chords |
| [Desert Rally](desert-rally/README.md) / `desert-rally` | MIT | PNG sprites, scrolling terrain, mouse aiming | Left/right steer; A mouse shot, B forward shot; Home exits |

Desert Rally is an unfinished driving/shooting prototype without scoring or collisions.
Lineup Minesweeper is silent; Galactic Defender uses synthesized sound.

Box Zombies and Desert Rally are the GSG trackball examples: both automatically
suggest A = Mouse left, B = Space, Trackball = Mouse, and spinner disabled.
Older saved profiles are preserved; use **Configure controls > Use suggested
controls**, save and rebuild to adopt these settings. Adjust **Trackball speed**
under **Trackball / spinner** if needed. Box Zombies is a prototype without a
game-over screen. Nishikihebi and
Box Zombies are silent; WAV Raiders remains the audio playback stress case.

Original imports, pinned commit IDs and SHA-256 digests are recorded in
`imported-games.json`. Each game README lists console changes and provenance.
For Box Zombies binary redistribution, include the compiler's matching
`Source.zip` as described in its README.

## Repeatable internal checks

From Linux/WSL in the source tree, after compiler prerequisites are installed:

```
python3 tools/console/tests/test-imported-games.py
```

This builds native SDL versions and runs each with `--qa` in a fresh temporary
working directory. Every game must exit normally within 45 seconds and produce
its gameplay success marker. The harness verifies original source and license
hashes. Reports/logs are saved under `.build/imported-games/`.

To compile all six using the Windows app and verify packages:

```
powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/tests/test-imported-games.ps1
```

Then run those actual ARM binaries with the additional `--go-packages` option
on a Linux host with qemu-arm and ARM SDL/graphics libraries installed:

```
python3 tools/console/tests/test-imported-games.py --go-packages .build/imported-games/packages
```

These checks cover translation, linking, packaging, startup and bounded game
logic. They do not certify physical GSG/iiRcade input, audible sound, display
timing or suspend/resume. On a device, play Snake until it saves a score and
relaunch; tap through Nishikihebi; then move and shoot a Box Zombies enemy after
its five-second spawn delay. Confirm Home exits each game.
