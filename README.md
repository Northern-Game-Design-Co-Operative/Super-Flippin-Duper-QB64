# Super Flippin Duper QB64

Super Flippin Duper QB64 builds existing QBasic and QB64 games for the Atari
GameStation Go, iiRcade, and Chromecast with Google TV. It uses the compiler,
BASIC language, and runtime developed by Galleon and the QB64 Team. This fork
adds a Windows build app, a console runtime, and tools to package games, map
controls, and install them. [Original QB64 project](https://github.com/QB64Official/qb64)

| Target | What the compiler produces |
| --- | --- |
| Atari GameStation Go | ARMv7 Linux game ZIP with its launcher, assets, and a generated `.qb64` menu entry for community firmware. The Windows app can also install to a prepared SD card or make a shareable Windows game installer. |
| iiRcade | Android APK with ARM32 and ARM64 builds by default. Android API levels and ABIs are configurable from the build tools. |
| Chromecast with Google TV | Experimental Android TV APK with a TV launcher entry. The Windows app can also install and launch it on a paired device over wireless debugging. |

## Build your first game on Windows

1. From a source checkout, double-click **Open Super Flippin Duper QB64.cmd**.
   If you received the Windows compiler ZIP, extract it and open
   **SuperFlippinDuperQB64.exe** with the `compiler` folder beside it.
2. Choose **WAV Raiders** to try a bundled demo, or use **Open .bas...** to
   select your game's main BASIC file. Keep its `$INCLUDE` files in their
   expected locations.
3. Choose a target. **Game name** sets the GameStation Go executable name or
   the Android launcher label. Use **Configure controls** to review the
   suggested mappings for your game and target.
4. Pick a destination and click **Compile**. Use **Save as...** for a ZIP or
   APK, or choose one of the target's install options. **Open package folder**
   opens the result and **How to test** shows the steps for that device.

The app requires x86-64 Windows 10 build 19041 or newer, hardware virtualization,
and Internet access for initial setup. On the first build it can provision WSL2,
a dedicated Debian 12 distribution, and the selected target's tools. Setup may
request administrator approval and a restart. **Build options > Prepare tools**
runs setup before you build a game. [Detailed setup and troubleshooting](tools/console/README.md)

- **GameStation Go** installs use an SD card already set up for community
  firmware. The Windows installer can be shared with players who have no
  compiler or WSL. [SD card installation and optional menu artwork](tools/console/README.md#gsg-build-directly-to-an-sd-card)
- **Chromecast with Google TV** direct deployment uses Android Platform Tools
  and wireless debugging. [Pairing and deployment guide](tools/console/CHROMECAST.md)
- **Demos** cover graphics, controls, saves, and audio. WAV Raiders generates
  its own artwork and sound. Box Zombies and Desert Rally are GameStation Go
  trackball examples. [Demo catalogue and credits](tools/console/demos/README.md)

## How the compiler works

The Windows app runs the QB64 host compiler in Linux under WSL2. QB64
translates your BASIC source to C++, using the destination's pointer size for
conditional compilation. The selected toolchain then cross-compiles the generated
code with the SDL2-based runtime for the device. GameStation Go uses Zig to build
an ARM Linux executable. iiRcade and Chromecast use the Android NDK and package
the native code in an APK. Builds select parallel workers based on available
CPU and memory and reuse unchanged native objects. The shareable Windows compiler
ZIP includes Zig and a prebuilt QB64 host compiler for compatible WSL installations.

An `assets` folder beside the main BASIC file is included automatically.
Use **Game files > Choose folder** to select another folder, and keep paths
relative to it. For example, open `assets/music/theme.mp3` in BASIC as
`music/theme.mp3`. GameStation Go builds can also pick up audio files named
directly in `_SNDOPEN` or `_SNDPLAYFILE`. Put files with names computed at
runtime in the game files folder. **Check dependencies** reports missing files,
includes, and paths that need review.

The app suggests control mappings by scanning BASIC input calls and saves
profiles per source and target. The console runtime can translate controls to
BASIC keyboard and mouse input and also exposes raw joystick inputs. Review
menu and gameplay controls on your device before sharing a build. Desktop-only
features such as `SUB _GL`, `$CONSOLE:ONLY`, and desktop native libraries
require porting. [Controller and platform details](tools/console/README.md#game-compatibility)

## Build from the command line

The Windows EXE has a headless mode. This PowerShell example builds WAV Raiders
for GameStation Go. Use `--source '.\My Game\game.bas'` to build your own game,
or choose `--target iircade` or `--target chromecast` with an APK output filename.

```powershell
& .\SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target go --output '.\WAV Raiders.zip' | Out-Host
```

Use `--help` for the options, `--check` to check inputs and installed tools
without building, and `--overwrite` when replacing an existing package.
On Debian Linux, run `bash tools/console/build.sh --help` or
`bash tools/console/build.sh go tools/console/smoke.bas` after setting up the
toolchain. [Command-line options and Linux setup](tools/console/README.md#command-line)

Build the shareable Windows ZIP from a source checkout with Windows PowerShell.
The ZIP is written to `dist/SuperFlippinDuperQB64-Windows.zip` and includes
`Source.zip` with the corresponding compiler source.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/package-desktop.ps1 -Package
```

## License

Original additions owned by this project are available under the Zero-Clause
BSD license (0BSD), which allows use, modification, and redistribution without
an attribution requirement. Inherited QB64 code is MIT-licensed. Bundled
libraries, demos, and assets carry their own license terms and notices.
[Project license](LICENSE) · [QB64 and library notices](licenses/COPYING.TXT) · [Demo licenses](tools/console/demos/README.md)
