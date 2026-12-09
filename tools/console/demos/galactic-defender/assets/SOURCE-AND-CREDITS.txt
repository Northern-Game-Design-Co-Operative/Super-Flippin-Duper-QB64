# Galactic Defender

Imported from [Yoraikou/Galactic-Defender](https://github.com/Yoraikou/Galactic-Defender),
commit `342c3e955055a73464c0ab47d3a2b4a96fedb465`, on 2026-12-05.
MIT license: `assets/LICENSE`. Unmodified source is preserved in `upstream/`;
source, license and original asset hashes are recorded in `../imported-games.json`.

Choose **Galactic Defender** in the compiler or use `--headless --demo galactic-defender`.

Arrow keys / D-pad move; Space starts and fires. Escape / Home exits. The original single-player arcade template includes synthesized SOUND effects. The advertised two-player mode is not implemented upstream. The Windows icon and desktop placement directive were omitted. Integer fields in packed game structures were widened to LONG so floating-point members stay aligned on ARM. --qa fires at a fixed enemy and requires a positive score after 90 frames.

The bounded `--qa` check covers software behavior only. Physical console controls,
audio and display timing still need device play testing.
