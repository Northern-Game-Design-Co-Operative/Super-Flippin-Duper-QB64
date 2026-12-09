# Nishikihebi

Imported from [m-ushi's Nishikihebi](https://github.com/munet8/nishikihebi),
commit `35aebefa3a0ae8b60ddbae19db61b2e1569736b5`, on 2026-12-05.
Copyright 2025 m-ushi; BSD 3-Clause license in `assets/LICENSE`. The original
source and Japanese readme are preserved in `upstream/`; hashes are recorded in
`../imported-games.json`.

This reverses the invader role: advance a snake across the screen while the
defenders fire upwards. Choose **Nishikihebi**, or `--headless --demo nishikihebi`.
Press any button to start, then tap A (or another keyboard-producing button) to
advance one step per key event. Time movements to dodge the missiles. Home or
Escape exits. This game has no sound and needs no external artwork.

## Console adaptation

`nishikihebi.bas` preserves the original text-mode renderer, difficulty and game
logic; Escape uses `SYSTEM` to exit directly. `--qa` uses a fixed random seed,
supplies movement for 180 frames and checks accumulated movement, row progress
and a collision/death before writing
`nishikihebi-ok.txt`; failure exits 61. It covers SCREEN 0 text and colors,
`INKEY$`, dynamic arrays, collision logic and frame pacing. Scripted input does
not replace physical controller testing.
