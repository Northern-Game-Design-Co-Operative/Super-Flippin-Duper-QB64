# Imported Langton's Ants

This independent QB64 graphical simulation was written by **Marc Thibeault** and
released under the MIT license. The imported source simulates interacting colored
ants on a toroidal universe, with pixel-based movement and live ranked statistics.
It exercises a different path from WAV Raiders: a 256-color indexed framebuffer,
`POINT`/`PSET`, palette colors, dynamic arrays, text and line drawing.

## Provenance

- Repository: <https://github.com/MarcThibeault/Langtons-Ants-QB64>
- Pinned commit: `9deeb88613b38ec72209280318ab3672728fc7a6`
- Original source: [ants.bas at the pinned commit](https://github.com/MarcThibeault/Langtons-Ants-QB64/blob/9deeb88613b38ec72209280318ab3672728fc7a6/ants.bas)
- License: [author's MIT license](https://github.com/MarcThibeault/Langtons-Ants-QB64/blob/9deeb88613b38ec72209280318ab3672728fc7a6/LICENSE), copyright 2014 Marc Thibeault.
- Import date: 2026-12-02.

`upstream/ants.bas` and `upstream/README.md` preserve the downloaded originals.
`assets/LICENSE` preserves the author's license and is packaged with console builds.
The original `ants.bas` SHA-256 is
`008488df6f503f71247822c8795327327547c9649087ec966f880e31a53e8573`;
the license SHA-256 is
`a12176cdeabd0f4d8e427e67c5ba845dc6fe03714d5223cd6e67463f520ddb34`.
The historical upstream README contains old QB64 website links; current project
build instructions below are sufficient.

## Console changes

`ants-console.bas` retains the simulation and statistics logic. Changes are:

- Replace keyboard configuration prompts with 15 ants, a 640x360 universe and
  toroidal boundaries; start immediately at speed 9.
- Replace the CPU-dependent busy delay with `_LIMIT Vitesse * 12` and explicit
  `_DISPLAY`, retaining speed levels 1–9.
- Add left/right arrows for slower/faster, A/Space for a random obstacle line,
  and Escape/Back to exit. The original `-`, `+` and `L` keys still work.
- Add a window title and bounded QA mode with fixed random seed, periodic
  obstacle creation, iteration assertions and a completion marker.

## Build

From the repository root:

```powershell
.\build-console.ps1 go tools/console/demos/langtons-ants/ants-console.bas -Assets tools/console/demos/langtons-ants/assets
.\build-console.ps1 iircade tools/console/demos/langtons-ants/ants-console.bas -Assets tools/console/demos/langtons-ants/assets -Name "Langtons Ants"
```

Linux/WSL uses `bash tools/console/build.sh` and `--assets` instead. The simulation
has no runtime media dependencies; the assets argument carries its required MIT
notice into the resulting ZIP/APK.

Run with `--qa`, or package a separate assets directory containing `qa-mode.txt`,
to stop after 600 rounds (9,000 ant updates). The run writes `ants-ok.txt` only
after the iteration count and surviving ant count match; assertion failure exits
with code 61. QA also inserts five random obstacle lines. A successful marker
establishes execution of the imported simulation; inspect rendered graphics and
controls separately on each console. This simulation has no sound; WAV Raiders
provides the audio coverage.
