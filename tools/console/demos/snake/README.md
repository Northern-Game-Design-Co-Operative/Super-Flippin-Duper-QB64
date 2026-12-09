# Snake

Imported from [SkyQuest's SnakeGameCopyQB64](https://github.com/SkyQuest99/SnakeGameCopyQB64),
commit `f330d06c2c5d794248ab3bb7c38916c36b1e4e14`, on 2026-12-05.
Copyright 2023 SkyQuest; MIT license in `assets/LICENSE`. The original BASIC
source and README are preserved in `upstream/`. Source/license hashes are in
`../imported-games.json`.

Choose **Snake** in the compiler, or use `--headless --demo snake`. With the
default controls, press Start twice for Easy and no on-screen keypad; use the
D-pad to move and Home to exit. Keyboard: 1/2/3 selects difficulty, Enter/Space
selects Easy, Y/N selects the on-screen mouse keypad, arrows/WASD moves, Escape
exits. The original mouse menus and optional on-screen controls still work.
High scores persist in `data.txt` in the game's writable working directory.

## Console adaptation

`snake.bas` keeps the original game and score-file format. The Windows icon,
external title picture and browser-launch shortcut were removed; a plain title
replaces the picture. No upstream image assets are redistributed. Keyboard menu
shortcuts, menu frame limits and Escape exit were added. The body uses CP437
character 219 explicitly. The score-string scan starts at 1, and the body array
has a spare element with a 500-segment cap to avoid the original overrun.
Initial and newly grown body segments receive valid coordinates before drawing,
including after a collision restarts the game.
New tail segments are initialized before drawing, fixing the original invalid
text coordinates when the snake eats its first fruit.

`--qa` skips the menus, places the first fruit directly ahead, and runs 90 frames.
It requires growth, a positive score and successful score-file readback before
writing `snake-ok.txt`; failure exits 62. Normal builds remain interactive.
This covers indexed graphics, text, keyboard/mouse code, arrays, BEEP and file I/O.
It does not validate physical buttons, speakers or long-term gameplay balance.
