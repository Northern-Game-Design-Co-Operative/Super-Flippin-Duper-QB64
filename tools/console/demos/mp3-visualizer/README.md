# MP3 Visualizer

Choose **MP3 Visualizer** under **Try a demo**, or build it from the command line.

```powershell
.\SuperFlippinDuperQB64.exe --headless --demo mp3-visualizer --target go --output "MP3 Visualizer.zip"
```

The demo loops an original 138 BPM techno track. It draws a waveform and a
24-band spectrum from the MP3's decoded samples at the current playback position.
Space or Start pauses and resumes playback. Escape or Home exits.

The compiler picks up `assets/techno-loop.mp3` automatically. The recording and
composition are dedicated to the public domain under [CC0 1.0](assets/LICENSE).
Run `python3 make-track.py` with `libmp3lame` installed to regenerate the MP3.
The checked-in MP3 is used directly during builds.

For headless playback tests, launch the compiled demo with `--qa` from its
runtime assets directory. It writes `mp3-visualizer-ok.txt` after confirming
that playback advanced and that the spectrum changed across rendered frames.
