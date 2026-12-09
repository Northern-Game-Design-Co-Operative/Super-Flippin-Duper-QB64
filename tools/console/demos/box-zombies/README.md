# Box Zombies

Imported from [vivid-pixel's Box Zombies](https://github.com/vivid-pixel/box-zombies),
commit `4aa6dba7bad027bc5681d6c51918b9f215f69182`, on 2026-12-05.
The upstream repository supplies GNU GPL version 3 in `assets/LICENSE`.
The unmodified BASIC source is preserved in `upstream/`; source/license hashes
are recorded in `../imported-games.json`.

Choose **Box Zombies**, or `--headless --demo box-zombies`. D-pad or WASD moves.
The GSG trackball aims the crosshair and A fires at it (Mouse left). B/Space
fires above the player. These mappings are suggested automatically. If you
have an older saved profile, choose **Configure controls > Use suggested controls**
and save before rebuilding. Home/Escape exits. This is an
upstream survival prototype: enemies spawn every five seconds, health and score
are displayed, but it has no game-over/restart screen. It has no sound.

## Console adaptation and source

`box-zombies.bas` retains the upstream timer-driven enemies, drawing and hit
logic. Changes dated 2026-12-05 add arrow keys, the Space firing alternative and
a visible crosshair; dead enemies no longer damage the player. Movement stays
inside the screen, and health stops at zero. `--qa` runs 420
frames, moves the player, aims at spawned enemies and checks timer events,
successful hits and scoring before writing `box-zombies-ok.txt`. Failure exits
63. This covers user-defined types, arrays of structures, `ON TIMER`, mouse
input, 32-bit graphics and collision/scoring paths. Physical input remains a
separate test.

The 2026-12-06 update starts the crosshair above the player and hides the desktop
cursor. GSG builds bridge LiteStar joystick-ball events to QB64 mouse movement.

The adapted game source is also copied into `assets/box-zombies.bas`, so it
travels with generated game packages. The compiler release's `Source.zip`
contains the compiler/runtime source, build scripts and this game. When
redistributing a built GPL game, supply that corresponding `Source.zip` with
the game, as well as the included game source and license. Build from the
compiler source tree using:

```
bash tools/console/build.sh go tools/console/demos/box-zombies/box-zombies.bas --assets tools/console/demos/box-zombies/assets
```
