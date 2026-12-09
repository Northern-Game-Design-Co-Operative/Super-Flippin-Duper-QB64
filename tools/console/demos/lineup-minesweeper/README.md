# Lineup Minesweeper

Imported from [xenosoz/lineup-minesweeper](https://github.com/xenosoz/lineup-minesweeper),
commit `8fbf9230510ef5c18a2efff65277798515df6e80`, on 2026-12-05.
MIT license: `assets/LICENSE`. Unmodified source is preserved in `upstream/`;
source, license and original asset hashes are recorded in `../imported-games.json`.

Choose **Lineup Minesweeper** in the compiler or use `--headless --demo lineup-minesweeper`.

Press Enter three times to accept the default board. Arrow keys / D-pad move; Space reveals; Ctrl cycles flags; X chords or marks a question; Enter restarts; Escape exits. The default controller suggestions map A to Space, B to Ctrl, X to x and Start to Enter. Any button restarts after a win/loss (N requests new settings, Q quits). Console changes add these shortcuts, limit dimensions to fit the screen, and replace the replay text prompt with a key press. --qa checks safe first reveal, mine count, flags, winning all safe cells and losing to a mine.

The bounded `--qa` check covers software behavior only. Physical console controls,
audio and display timing still need device play testing.
