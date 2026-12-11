# Build QB64 games for the consoles

The Linux host compiler translates a BASIC program to C++. The game runtime
then builds for the selected console and uses SDL2 and OpenGL ES for its window,
graphics and input. The original QB64 project is the source for the compiler,
language and runtime. [QB64Official/qb64](https://github.com/QB64Official/qb64/tree/391983b6dad84cd59ed314281636aa5e88e8b540)

## Faster compilation

Builds use **Automatic** compilation workers by default: the CPU count available
inside Linux/WSL, limited by available memory (1 GiB reserved, roughly 2 GiB per
worker). Set a worker count in **Build options**, with `--jobs N` on the EXE or
Linux builder, or `-Jobs N` on PowerShell wrappers. `auto` restores the default;
`1` is useful on memory-constrained systems. Release optimization is unchanged.

Shared Windows packages include a checksummed, translation-tested Debian 12 x86-64
QB64 host compiler. Compatible installations use it instead of compiling QB64 on
first use. Incompatible, changed or corrupt bundles fall back to a parallel source
bootstrap. Linux setup and tool downloads may still take time on a new computer.

The build uses Linux-native source snapshots and ccache to reuse unchanged native
objects, including audio, fonts and Android SDL. Header, compiler and flag changes
invalidate objects automatically. Controller mappings are compiled separately so
changing buttons does not rebuild audio. BASIC translation no longer builds
unused desktop libraries. Generated game files and output publication stay isolated.

The cache lives in `~/.cache/sfd-qb64/build` (override with `QB64_BUILD_CACHE` in
Linux). ccache objects are bounded to 4 GiB and evicted automatically. Source and
verified host snapshots remain available for installed compiler versions. Caches
contain build inputs: they are private local files and excluded from sharing ZIPs.
Use `--no-build-cache` / `-NoBuildCache` to bypass compiled objects and host compiler
reuse for diagnosis; downloaded toolchains are retained. `--check` remains read-only.
Logs report the worker count, stage timings, cache hits and completed build steps.

## Quick start

**Chromecast with Google TV HD:** an experimental `chromecast` target in the Windows app and headless compiler
reuses the Android pipeline with a TV launcher manifest. See the
[Chromecast setup guide](CHROMECAST.md). Full hardware qualification is still pending.

### Windows app

Double-click **SuperFlippinDuperQB64.exe** in the repository root or extracted
Windows release. Share `dist/SuperFlippinDuperQB64-Windows.zip`, which contains
the EXE, its `compiler` support folder, a short start guide and `Source.zip`.
No loose PowerShell scripts are part of the user-facing release. Application
scripts are embedded in the EXE and materialized into its private build cache
when needed; the user never has to run them.
Open the main `.bas` file and choose GSG, iiRcade or Chromecast with Google TV. For GSG, **Game name** sets
the executable filename inside the ZIP and defaults to the BASIC filename without
its extension. For Android targets it sets the launcher display name. The ZIP/APK filename is chosen separately with **Save as...**.
Choose a destination and click **Compile**. GSG also offers **Install on SD card**
and **Share game installer ZIP** (see below). Changing source or target clears the destination.
The demo buttons load ready-to-build examples. WAV Raiders' assets are generated
with Linux Python automatically; Langton's Ants includes its license automatically.
**Snake**, **Nishikihebi** and **Box Zombies** add three independently authored
open-source games for internal tests. Their licenses travel with game packages;
see the [game suite guide](demos/README.md) for controls, provenance and repeatable
native/GSG checks. Snake saves high scores; Nishikihebi exercises text mode;
Box Zombies exercises timer callbacks and trackball/mouse aiming.
Box Zombies and Desert Rally both suggest trackball mouse movement with A as
left-click and B as Space. GSG firmware reports the LiteStar relative axes as
SDL joystick-ball events; the runtime opens those interfaces without requiring
`_DEVICES` and bridges their motion to `_MOUSEINPUT`, `_MOUSEX` and `_MOUSEY`.
`_MOUSEMOVE` repositions the same pointer used by mapped mouse buttons. The
trackball's Mouse, Mapped direction keys, Disabled and speed settings apply to
both the firmware bridge and SDL mouse motion. Older saved profiles remain
unchanged until **Use suggested controls** is selected and saved.
For other sources, an adjacent `assets` directory is selected when present.
**Game files > Choose folder** lets you select a different assets folder.
**Build options** contains the WSL settings.

### Game dependency diagnostics

Use **Game files > Check dependencies...** to troubleshoot sounds, images,
fonts, data files and BASIC includes. The report lists source locations and
flags missing files, absolute PC paths and filenames computed at runtime.
Use **Rescan** after changing the source or adding files. The report is
read-only and optional. Choose an assets folder and use game-relative paths
in BASIC to fix packaging issues. QB64 reports missing includes during compilation.

Export the same report from the Windows app without starting WSL.

```text
SuperFlippinDuperQB64.exe --analyze-dependencies --source "game.bas" --target go --dependencies-file "game-dependencies.json"
```

PowerShell wrappers accept `-AnalyzeDependencies` and `-DependenciesFile`.
For Linux and WSL, use the diagnostics command.

```sh
bash tools/console/build.sh analyze-dependencies game.bas --target iircade --output dependencies.json
```

### GSG: build directly to an SD card

1. Insert your GSG community-firmware SD card into the PC.
2. Open a game or demo, select GSG, then choose **Install on SD card**.
3. Click **SD card...** and choose the card root, for example `E:\`, containing
   `Games`, `bin/AGSG_CCF_FE`, and `start_local_sd.sh`.
4. Optionally choose **Menu images...**, then **Compile + install**.
5. Review the destination, wait for success, safely eject the card, and restart
   the GSG community menu. The game appears under **Super Flippin Duper QB64**.

The card must already have community firmware with `start_local_sd_custom.sh`
support. A blank card is rejected with preparation guidance; this app does not
format cards or install firmware. The compiler runs on the PC and installs only
after a successful build. It copies the game and menu entry, updates the shared
launcher hook, and adds the system extension mapping without duplicating it.

Changed originals are backed up under `SFDQB64 Backups/<date-id>/originals`.
Each backup contains `RESTORE.txt` and `changes.json`; keep it until you have
tested the update. Incoming files are staged there before replacement and copied
files are verified with SHA-256. An ordinary write failure restores changed
files; a disconnected/unwritable card can prevent automatic recovery, in which
case the error names the backup and tells you to reconnect and restore it.

Keep the game name unchanged for updates. Unknown save files are preserved;
obsolete unmodified files from a previous managed install are removed. A matching
older manual install can be upgraded, but its untracked files are kept. A folder
collision without a matching menu entry is rejected. If a game changes its save
format, its author must still provide a migration. Files sharing a new package
filename are replaced with originals retained in the backup.

### GSG menu images

**Menu images...** has clickable previews, **Replace...** and **Clear** for each
slot. Every slot displays its exact width, height and format, with tooltips.
These are fixed import canvases for this app's GSG artwork profile:

| Slot | Width x height | Format |
| --- | --- | --- |
| Game box cover | 330 x 435 | PNG or JPEG |
| Game screenshot | 324 x 243 | PNG |
| Game marquee | 410 x 102 | PNG |
| SFDQB64 carousel | 700 x 360 | PNG |
| SFDQB64 logo | 550 x 130 | PNG |
| SFDQB64 background | 1024 x 600 | PNG |

Use RGB 24-bit or RGBA 32-bit images, at most 16 MB each. PNG transparency is
accepted. Indexed, grayscale and CMYK files are rejected. The file's actual
format must match its extension. The app checks dimensions, encoded color,
decoding and PNG chunk checksums; it reports the observed size and how to correct
the file. Renaming a JPEG to `.png` does not convert it. Nothing is resized or
converted automatically, and a rejected selection preserves the previous image.

Selections are copied into `.build/desktop/artwork/<build-key>` and remembered
per BASIC source. **Clear** stops including that replacement; it does not delete
an image already on the card. System images require the card's selected **GSG**
theme; the error explains how to switch themes or omit those slots. The GSG theme
prioritizes screenshots over box covers, so choose only a cover for a cover-led
display. These menu images are separate from images loaded by your BASIC game.
Manual game ZIPs include selected images and `MENU IMAGES.txt` copy instructions.

### Share the compiler or a game

- **Share compiler...** creates a complete Windows compiler ZIP: EXE, compiler
  support files, demos, bundled Zig, licenses, corresponding `Source.zip`, and
  start guide. Share that ZIP with developers, who extract the entire folder.
  The release's explicit file inventory excludes personal games, logs, build
  caches, credentials and signing keys. First-time compilation still needs the
  Windows/WSL prerequisites described above.
- **Share game installer ZIP** compiles the chosen game and packages it with
  **Install game.exe**, selected artwork and `START HERE.txt`. Recipients extract
  the entire ZIP, open the installer, choose their prepared card, review the game,
  destination and replacement counts, and click **Install**. The installer needs
  Windows, but no compiler, WSL, Python, Internet or administrator access.
  `game.zip` also remains available for manual installation.

Hover over controls for help. Game/runtime licenses remain in the game ZIP;
check that your game, music and artwork may be redistributed, and play-test on
the GSG before sending a release to others.

### Command line

The Windows app's complete workflow also works without desktop interaction:

| Feature | Window | Headless EXE |
| --- | --- | --- |
| GSG, iiRcade, Chromecast with Google TV | Target selector | `--target go`, `iircade`, `chromecast` |
| Source and bundled demos | Open .bas / demo buttons | `--source` / `--demo` |
| GSG executable name / Android launcher label | Game name | `--name` |
| Automatic or selected game assets | Game files | Automatic, or `--assets` |
| Control analysis and saved profiles | Automatic; Configure controls | Same saved profile or analysis; `--controls-file` overrides |
| ZIP / APK export | Save as | `--output` |
| Chromecast install and launch | Install and run on Chromecast / device selector | `--delivery device --device IP:PORT` |
| GSG direct install / game installer ZIP | Destination selector | `--delivery sd --sd-card` / `--delivery bundle` |
| GSG menu artwork | Menu images | `--artwork-file` |
| Replace an existing output | Confirmation dialog | `--overwrite` |
| WSL selection and tool preparation | Build options / Prepare tools | `--distro` / `--prepare-tools` |
| Share the complete compiler | Share compiler | `--share-compiler --output Compiler.zip` |

Both interfaces use the same worker, generated demo assets, per-source/per-target
controller profiles, progress and errors. Interactive control editing lives in
the window; headless mode accepts a mapping JSON. `--check` and `--no-setup` are
additional automation controls. GSG artwork and SD delivery remain GSG-only.
Low-level `build-console.ps1` / `build.sh` additionally expose Android package ID,
ABI and API overrides for development; these are not exposed by either desktop mode.

```powershell
& .\SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target go --output '.\WAV Raiders.zip' | Out-Host
& .\SuperFlippinDuperQB64.exe --headless --source '.\My Game\game.bas' --target iircade --output '.\My Game.apk' | Out-Host
& .\SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target chromecast --name 'WAV Raiders TV' --output '.\TV Game.apk' | Out-Host
& .\SuperFlippinDuperQB64.exe --share-compiler --output '.\Compiler.zip' | Out-Host
& .\SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target go --output '.\WAV Raiders.zip' --check | Out-Host
& .\SuperFlippinDuperQB64.exe --prepare-tools --target go | Out-Host
& .\SuperFlippinDuperQB64.exe --self-test | Out-Host
& .\SuperFlippinDuperQB64.exe --headless --demo smoke --delivery sd --sd-card 'E:\' --overwrite | Out-Host
& .\SuperFlippinDuperQB64.exe --headless --demo smoke --delivery bundle --output '.\My game installer.zip' | Out-Host
```

`--self-test` runs without showing a window. It checks the actual window handlers
for starting a worker, blocking duplicate clicks, showing progress, and recovering
after success, compiler failure or worker startup failure. It does not compile a
game. For full release validation, run
`powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/tests/test-release-builds.ps1`.
That check extracts the release ZIP, compiles all six GSG examples through its
headless EXE, and verifies direct installation, artwork and game-installer output
using temporary card folders under `.build`; it does not write to a physical card.

Headless mode skips the native window entirely, automatically
prepares demo assets on real builds, streams progress to the terminal and returns
0 on success, 3010 when Windows needs a restart, or another nonzero code on failure.
First setup can display a Windows administrator prompt. `--assets` and `--distro` override automatic asset selection and the WSL
distribution. `--output FILE` is required for ZIP/APK builds/checks; SD installs
instead use `--delivery sd --sd-card ROOT`. `--delivery bundle` makes a game
installer ZIP. Optional `--artwork-file FILE.json` maps slot keys `Cover`,
`Screenshot`, `Marquee`, `System`, `Logo`, `Background` to image paths; relative
paths are resolved beside the JSON file. Use `--overwrite`
to authorize replacement. Standalone `--prepare-tools` needs no source/output.
The Linux equivalent is `bash tools/console/build.sh tools go`, `tools iircade`, or `tools chromecast`.
Downloads of WSL, Debian rootfs, .deb packages, Zig and Android tools probe known
sources concurrently and use up to eight segment connections per file. Debian
packages use two concurrent files across Debian's CDN, ftp.debian.org and the
Waterloo Debian mirror where available. Zig uses its community mirror list.
Microsoft/GitHub and Google artifacts use their official sources; arbitrary
third-party rehosts are not trusted. Unsupported ranges or failed segments fall
back to full transfers, still verified before use. WSL MSI and Debian rootfs have
pinned SHA-256 values; MSI execution additionally requires a Microsoft signature.
APT's signed metadata supplies .deb SHA-256 values. APT fetches repository metadata
with its own transport. Windows prefetches even the initial Python/TLS packages
in segments; standalone Linux setup uses APT for that small bootstrap.
Android archives retain their upstream pinned checksums (SHA-1 for the platform
archive, SHA-256 otherwise). Bundled Zig is verified before extraction.
`--no-setup` prevents installing Windows/WSL and Linux system packages; toolchain
downloads may still happen on a real build. `--check` performs no setup, downloads,
asset generation or compilation (it saves a request and log). Check mode requires
the compiler/toolchain already installed. Use `--help` for all options.
The EXE's `--self-test` constructs and checks the UI without showing a window,
including clean shutdown after a handled validation error. `| Out-Host` makes
interactive PowerShell wait for the GUI-subsystem EXE; automation should wait for
the process and inspect its exit code.

For scripted use, invoke `tools/console/desktop-start.ps1 -Headless` with the
same options, or use the lower-level wrapper below. Tests and automated work
should use headless mode; interactive desktop checks are a separate opt-in step.

On x86-64 Windows with a Debian-based WSL distribution, run the setup once.
Then choose a target and pass your BASIC source file.

```powershell
.\build-console.ps1 help
.\build-console.ps1 setup
.\build-console.ps1 doctor
.\build-console.ps1 go .\tools\console\smoke.bas
.\build-console.ps1 iircade .\tools\console\smoke.bas
```

`setup` installs system prerequisites; `doctor` checks them without installing
or downloading anything. The first build also downloads the selected target's
pinned toolchains (the Android NDK is a large download), then caches them.
Later builds reuse the cache. Use `-Distro` to select a Debian-based WSL
distribution other than the default; use the same distribution for setup and builds.

For a game with files it opens at runtime:

```powershell
.\build-console.ps1 go ".\My Game\game.bas" -Assets ".\My Game\assets" -Name "My Game" -Output ".\builds\my-game-go"
.\build-console.ps1 iircade ".\My Game\game.bas" -Assets ".\My Game\assets" -Name "My Game" -AppId com.example.mygame -Output ".\builds\my-game-iircade"
```

Quote paths and names containing spaces. `-Name` sets the GSG executable filename
or the Android launcher name. For Android, `-AppId` sets the stable package ID.
An asset at `assets/music/theme.ogg` is opened by the BASIC program as
`music/theme.ogg`. For GSG builds, literal filenames in `_SNDOPEN` and
`_SNDPLAYFILE` are checked in the selected assets folder, beside the main BASIC
file, and in its `assets` folder. Available sounds are copied automatically and
missing sounds are logged as warnings. If a literal sound path includes the
selected folder's name, the runtime can open the packaged sound via that path
while the ZIP stores the sound once. Put other files, including assets with
computed names, in the game files folder with the expected directory structure.
The desktop QB64 IDE's F5/F11 commands build desktop programs.
Empty asset subdirectories are rejected because the two package formats do not
preserve them consistently; create writable save directories in BASIC instead.

GSG builds automatically stream large or long audio opened with `_SNDOPEN`,
including MP3 music, instead of decoding the whole track into RAM. Files of at
least 1 MiB stream immediately; smaller files are checked with a fixed buffer
and an 8 MiB decoded-data ceiling, so highly compressed long tracks are covered
too. Short effects retain the buffered path. This is a GSG runtime change; it
does not modify your music files or require changes to ordinary music playback.
Playback, volume, pause, loop, seek and independent `_SNDCOPY` handles work with
streamed music. The runtime log reports automatic streaming and failed opens.
Format detection also checks custom decoder headers without reading the entire
MP3 into a temporary buffer.

An explicit `"STREAM"` request still works. Code that needs direct sample access
through `_MEMSOUND` must use buffered audio: `_SNDOPEN(path$, "MEMORY")` opts out
of automatic streaming on GSG and requests decoded data. Use that only when the
decoded sound fits in memory. As before, stop looping music with `_SNDSTOP`
before `_SNDCLOSE` when changing levels; closing a playing sound lets it finish,
so an unstopped loop stays alive. Streaming does not fix leaked handles, invalid
assets, or other causes of a level-load crash.

The underlying behavior is described in the [miniaudio streaming documentation](https://miniaud.io/docs/manual/).
Validation uses generated long MP3s and measured headless playback; physical SD
latency, speakers and the friend's particular game remain separate checks.

On x86-64 Debian Linux, run the corresponding commands.

```sh
bash tools/console/build.sh --help
bash tools/console/build.sh setup
bash tools/console/build.sh doctor
bash tools/console/build.sh go tools/console/smoke.bas
bash tools/console/build.sh iircade tools/console/smoke.bas
```

Linux equivalents of the Windows options are `--assets`, `--output`, `--name`
and `--app-id`. You can call the script by its full path from another directory;
source, asset and output paths are relative to your current directory.

The wrapper builds the host compiler if needed and caches pinned toolchains
in `.build/console/toolchains`. Build results go to
`.build/console/<source-name>-<target>`. The final `Package:` line identifies
the file to use: `game-station-go.zip` for the Go or the debug-signed `game.apk`
for iiRcade. The Go ZIP includes a `.qb64` menu file and `INSTALL.txt` with
the SD-card install path for that game.

Use a dedicated output folder: each successful build replaces its complete
contents, removing obsolete assets. Failed builds retain the previous result.
Do not store source files, saves or other work in a build output folder. The
builder marks the folders it owns and refuses to replace a nonempty, unmarked
folder. **For outputs created by older versions of this builder, choose a new
`-Output` / `--output` directory** or move the old result aside yourself.

## Manual toolchains

Use Linux or WSL2. The Debian package names for the common build are
`g++ binutils pkg-config libgl-dev libglu1-mesa-dev libx11-dev zlib1g-dev
python3 cmake ninja-build`. On a Linux environment without a display, install
`xvfb xauth` and put `xvfb-run -a` before the Python build command if the
upstream host compiler needs an X display.

```sh
bash tools/console/build-host.sh
```

The build command uses `./qb64` by default. `--qb64` selects another Linux
build of this QB64 source. Give it a BASIC source path and optionally an
`--assets` directory for files the game opens at runtime. Paths are
case-sensitive on both targets. Build results go to
`.build/console/<source-name>-<target>` unless you pass `--output`.

## iiRcade

In the Windows app, choose **iiRcade**, set **Game name**, review **Configure
controls**, select game assets if needed, then **Save as** an `.apk` and **Compile**.
**Build options > Prepare tools** prepares the Android toolchain for iiRcade.
The GUI and headless EXE share the same worker, assets and controller profiles;
Chromecast and iiRcade retain separate per-source mappings and build folders.
iiRcade offers APK export, not the Chromecast-specific install-and-run flow.

Desktop builds include ARM32 and ARM64 with minimum API 23 / target API 28.
Advanced ABI/API/package-ID overrides remain in the lower-level wrappers below,
not in either desktop interface. The iiRcade manifest uses the ordinary Android
launcher and explicitly makes touchscreen/fake-touch/gamepad features optional;
it does not require Android TV's Leanback feature.

Chromecast validation exercises the shared QB64/SDL Android runtime, graphics,
audio and asset staging. Cabinet input enumeration/button order, installation,
firmware behavior and performance still need an actual iiRcade test. SDL button
labels in Configure controls are not a claim about the cabinet's physical button
order; verify its six action buttons, both players where used, Start and exit.

Use a Linux Android NDK (tested toolchain r27d), an Android SDK platform JAR
such as API 34, Linux Android SDK Build Tools 34.0.0, JDK 17, `zip`, and the
SDL2 2.30.12 source tree. The APK includes both `armeabi-v7a` and
`arm64-v8a` libraries. The cabinet manuals list Android 9 for the original
IRORO1 and Gold hardware. The build uses min SDK 23 and target SDK 28.
[Original cabinet manual](https://www.notice-facile.com/en/manual/2593159/iircade%2Biroro1-128c190ga)
[Gold cabinet manual](https://manuals.plus/iircade/iroro2-pcba-gold-pcba-manual.pdf)
[Android ABIs](https://developer.android.com/ndk/guides/abis)

```sh
python3 tools/console/build-game.py iircade tools/console/smoke.bas \
    --ndk /path/to/android-ndk-r27d \
    --android-tools /path/to/android-sdk/build-tools/34.0.0 \
    --android-jar /path/to/android-sdk/platforms/android-34/android.jar \
    --sdl /path/to/SDL2-2.30.12 \
    --app-id com.jdvideogameproductions.qb64smoke
```

The resulting `game.apk` is debug-signed for development installation. The
default package name comes from the BASIC filename. Use `--app-id` to choose a
stable package name and keep the local debug keystore to install
updates signed with the same key. The keystore lives at
`.build/console/iircade-debug.keystore`; preserve it when cleaning build caches.
The activity copies packaged assets into the app's private files directory
on first use. Existing files are retained on later launches and APK updates,
including saved games and previously installed assets. Updating packaged asset
content therefore requires an explicit game migration, or clearing app data
(which also removes saves). Package the same relative filenames
that the BASIC program opens. [SDL2 Android runtime](https://wiki.libsdl.org/SDL2/README-android)

## ARM and Android version choices

GSG is an ARMv7 hard-float Linux target; a 64-bit Linux executable will not run
in its 32-bit userspace. Android builds support ARMv7 (`armeabi-v7a`) and ARM64
(`arm64-v8a`), and include both by default. QB64 translates separately for each
pointer size, including `$IF 32BIT` / `$IF 64BIT`, `_OFFSET` and `_MEM`.

The iiRcade default remains minimum API 23 (Android 6) and target API 28
(Android 9). You can lower the minimum to API 21 (Android 5), select one ABI,
or choose a newer target behavior level:

```powershell
.\build-console.ps1 iircade .\game.bas -AndroidAbi arm64-v8a -AndroidMinApi 21 -AndroidTargetApi 34
```

```sh
bash tools/console/build.sh iircade game.bas --android-abi arm64-v8a --android-min-api 21 --android-target-api 34
```

Repeat `--android-abi` for both ABIs, or pass a PowerShell array to `-AndroidAbi`.
Omitting that option includes both. The minimum controls installation eligibility
and native/Dex API requirements; the target opts into Android behavior changes.
A newer OS can run an APK with a lower target subject to that OS's installation
rules. These switches do not certify every Android version or device.
[Android native API guidance](https://developer.android.com/ndk/guides/common-problems)

ARM64 libraries are linked for 16 KB page compatibility and the builder checks
both `libmain.so` and `libSDL2.so` ELF segments. Native libraries remain compressed
in the APK and are extracted at install time. This avoids requiring 16 KB ZIP
offset alignment; it does not replace a test on a 16 KB Android device.
`android-build.json` and `elf.txt` record the selected settings and ELF evidence.
[Android page-size guidance](https://developer.android.com/guide/practices/page-sizes)

## Atari GameStation Go

Build for ARMv7 hard-float Linux with Zig 0.15.2 and Debian's ARM hard-float SDL2
development library. On Debian multiarch the packages are `libsdl2-dev:armhf`,
`libgles-dev:armhf`, `libdrm-dev` and `zlib1g-dev:armhf`. The build verifies the ELF interpreter, hard-float
flags and maximum glibc symbol version (2.22). The game uses the SDL2 and
OpenGL ES implementation on the Go. [GameStation Go firmware maintainer discussion](https://forums.atariage.com/topic/393082-linux-on-gamestation-go/)

```sh
python3 tools/console/build-game.py gamestation-go tools/console/smoke.bas \
    --zig /path/to/zig
```

The output includes a `game-station-go.zip` package. Its launch script uses the
chosen executable filename, stages it under `/tmp`, and releases any inherited KMSDRM display before
the game starts. It restores display ownership when the game exits.

### Add a game to the community menu

1. Extract the ZIP into the SD-card folder listed in the game's `INSTALL.txt`.
2. Copy the generated `.qb64` menu file named in `INSTALL.txt` to
   `Games/Super Flippin Duper QB64/` on the SD card. It already contains the
   ID of the game's install folder.
3. Copy the bundled `go-menu.sh` to `bin/super-flippin-duper-qb64/go-menu.sh`.
   Back up the existing `start_local_sd_custom.sh` and add
   `. /sdcard/bin/super-flippin-duper-qb64/go-menu.sh` on its own line at the end.
   Skip it if already present.
4. Back up `bin/AGSG_CCF_FE/extensions_cfg.txt` and add
   `Super Flippin Duper QB64:qb64` on its own line. Skip it if already present.
5. Relaunch the community menu.

After a failed launch, check `bin/super-flippin-duper-qb64/last-launch.log`
on the SD card. It records the selected menu entry, reports a mismatched install
folder and points to the game's `last-run.log` if it reached the game. When
upgrading from an older version, copy the new shared `go-menu.sh` in step 3.

To add custom system artwork, use the active theme under
`bin/AGSG_CCF_FE/themes/` on the card. Save the carousel image as
`systems/Super Flippin Duper QB64.png`, the logo as
`logos/Super Flippin Duper QB64.png`, or the background as
`bg/Super Flippin Duper QB64.png` inside that theme.

[GameStation Go community firmware](https://sites.google.com/view/agsg-community-firmware/firmware)

## Game compatibility

The console runtime supports QB64 drawing commands and uses the project's
miniaudio subsystem for sound. SDL game controllers map the D-pad to arrow
keys, A to Space, B to left Control, Start to Enter and Back to Escape.
On GameStation Go, the built-in D-pad maps to the arrow keys, A maps to
Space, B maps to left Control, and Home requests exit. Programs can also use the QB64
device interface. The smoke game exercises a 32-bit color screen, DATA, audio,
arrow-key movement and target-sized `_OFFSET` and `_MEM` values. Desktop OpenGL
`SUB _GL`, `$CONSOLE:ONLY` and desktop native library declarations require a
separate port. The build guide covers the console runtime and packaging.
The current Android manifest does not enable Internet access; network-dependent
programs need a separate Android permission/configuration review.

## Troubleshooting and QA

### Playable WAV demo

[WAV Raiders](demos/wav-raiders/README.md) is an original integration demo with
sprites, scrolling stars, collision detection, particles, saved scores, looping
stereo WAV music and overlapping effects. Its asset generator makes four PCM WAVs
at different sample rates using only Python's standard library. Follow its guide
to build either console package, play with a controller, or run bounded QA.

On Linux/WSL, check that WAV playback actually produces nonzero PCM with:

```sh
python3 tools/console/tests/capture-audio.py .build/console/wav-raiders-go/wav-raiders .build/wav-raiders-assets --qemu-arm --marker wav-raiders-ok.txt --argument=--qa
```

This requires QEMU ARM and ARM ALSA libraries, plus Xvfb and the GSG runtime
dependencies. Omit `--qemu-arm` for a native `sdl-linux` build. The harness captures
the real miniaudio ALSA output into a paced file sink, rejects silence, and verifies
the demo's completion marker. It does not test speakers, device latency or Android
audio. Common PCM WAV playback is supported; other WAV codecs need their own tests.

### Imported graphics demo

[Langton's Ants](demos/langtons-ants/README.md) imports Marc Thibeault's MIT-licensed
QB64 simulation at a pinned upstream commit, preserving the original source and
license. Its console adaptation adds controller controls and bounded QA while
retaining the interacting-ant simulation. It exercises a 256-color framebuffer,
`POINT`/`PSET`, arrays and live statistics independently of the new WAV demo.
Build instructions and the exact upstream revision are in its guide.

See the [audit results](QA.md) for completed checks and remaining device acceptance.

Run `doctor` first for missing host dependencies. Invalid source paths, asset
folders, toolchain paths and output folders are reported before compilation.
For a custom toolchain, `python3 tools/console/build-game.py --help` lists all
options; `--check` validates its inputs and required files without compiling.
Keep the full build output if a compiler step fails; a package path is printed
only after successful packaging and validation.

The repository regression checks run on Linux/WSL:

```sh
bash tools/console/test.sh
```

For the SDL input harness, install native `libsdl2-dev` and use
`bash tools/console/test.sh --runtime`. To build the graphics smoke game for a
local rendered-frame check (requires native SDL2/GLES headers and Xvfb):

```sh
xvfb-run -a python3 tools/console/build-game.py sdl-linux tools/console/smoke.bas --output .build/qa-sdl
bash tools/console/tests/smoke-runtime.sh .build/qa-sdl/game
```

The broader fixture covers font/image/WAV loading, compression, controller
discovery and target bitness. Generate its local assets using a TrueType font
you have installed; the example uses Debian's DejaVu font:

```sh
python3 tools/console/tests/make-feature-assets.py .build/feature-assets --font /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf
bash tools/console/build.sh go tools/console/tests/features.bas --assets .build/feature-assets
bash tools/console/build.sh iircade tools/console/tests/features.bas --assets .build/feature-assets
```

The asset generator requires a new or empty output directory. The fixture runs
for one second and writes `features-ok.txt` after its checks pass.

Cross-compilation checks ELF architecture, the Go hard-float ABI and glibc ceiling,
and the Android APK signature. These checks do not establish device behavior.
Human acceptance remains outstanding. For each target, test launch, readable
graphics, all controls, audible sound, exit and relaunch, asset loading and save
persistence. On Go, also verify that the community menu regains display control.
On iiRcade, verify installation and update with the same package ID/signing key.
