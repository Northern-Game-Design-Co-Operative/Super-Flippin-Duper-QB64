# Desert Rally

Imported from [w84death/qbasic](https://github.com/w84death/qbasic),
commit `37a75b087ad511040fd4c1132d6af36a3958aa74`, on 2026-12-05.
MIT license: `assets/LICENSE`. Unmodified source is preserved in `upstream/`;
source, license and original asset hashes are recorded in `../imported-games.json`.

Choose **Desert Rally** in the compiler or use `--headless --demo desert-rally`.

A scrolling driving/shooting prototype, not a finished racing game: no enemies, score, collisions or finish line. Left/right arrows or Z/X steer; Space shoots straight ahead; mouse/trackball aims and mouse-left fires. Escape / Home exits. Automatic controls prioritize mouse-left on A and Space on B; review Configure controls for your device. The original sprites are included under the MIT license. Console changes flatten asset paths, add arrow/Space/Escape controls, and fix the terrain index and TerrainShift typo so the road scrolls. --qa checks steering both ways and firing over 90 frames.

The 2026-12-06 update starts the crosshair above the car. GSG builds now bridge
the firmware's LiteStar joystick-ball events to QB64 mouse movement. A fires at
the crosshair; B fires straight ahead. For an older saved profile, choose
**Configure controls > Use suggested controls**, save, and rebuild.

The bounded `--qa` check covers software behavior only. Physical console controls,
audio and display timing still need device play testing.
