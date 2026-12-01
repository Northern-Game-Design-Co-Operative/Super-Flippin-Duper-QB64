# Build QB64 games for the consoles

The Linux host compiler translates a BASIC program to C++. The game runtime
then builds for the selected console and uses SDL2 and OpenGL ES for its window,
graphics and input. The original QB64 project is the source for the compiler,
language and runtime. [QB64Official/qb64](https://github.com/QB64Official/qb64/tree/391983b6dad84cd59ed314281636aa5e88e8b540)

## Quick start

On x86-64 Windows with a Debian-based WSL distribution, run the setup once.
Then choose a target and pass your BASIC source file.

```powershell
.\build-console.ps1 setup
.\build-console.ps1 go .\tools\console\smoke.bas
.\build-console.ps1 iircade .\tools\console\smoke.bas
```

Use `-Distro` if you want a WSL distribution other than the default. Optional
Windows parameters include `-Assets`, `-Output`, `-Name` and `-AppId`.

On x86-64 Debian Linux, run the corresponding commands.

```sh
bash tools/console/build.sh setup
bash tools/console/build.sh go tools/console/smoke.bas
bash tools/console/build.sh iircade tools/console/smoke.bas
```

The wrapper builds the host compiler if needed and caches pinned toolchains
in `.build/console/toolchains`. Build results go to
`.build/console/<source-name>-<target>`. Use `game-station-go.zip` for the Go
or the debug-signed `game.apk` for iiRcade.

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
updates signed with the same key. The activity copies packaged assets into the
app's private files directory on first use. Package the same relative filenames
that the BASIC program opens. [SDL2 Android runtime](https://wiki.libsdl.org/SDL2/README-android)

## Atari GameStation Go

Build for ARMv7 hard-float Linux with Zig 0.15.2 and Debian's ARM hard-float SDL2
development library. On Debian multiarch the packages are `libsdl2-dev:armhf`,
`libgles-dev:armhf` and `libdrm-dev`. The build verifies the ELF interpreter, hard-float
flags and maximum glibc symbol version (2.22). The game uses the SDL2 and
OpenGL ES implementation on the Go. [GameStation Go firmware maintainer discussion](https://forums.atariage.com/topic/393082-linux-on-gamestation-go/)

```sh
python3 tools/console/build-game.py gamestation-go tools/console/smoke.bas \
    --zig /path/to/zig
```

The output includes a `game-station-go.zip` package. The launch script stages
the executable under `/tmp` and releases any inherited KMSDRM display before
the game starts. It restores display ownership when the game exits.

### Add a game to the community menu

1. Extract the ZIP into `bin/super-flippin-duper-qb64/<id>` on the SD card.
   Use letters, digits, hyphens or underscores for `<id>`.
2. Copy the bundled `go-menu.sh` to `bin/super-flippin-duper-qb64/go-menu.sh`.
   Back up the existing `start_local_sd_custom.sh` and append the line
   `. /sdcard/bin/super-flippin-duper-qb64/go-menu.sh` once.
3. Back up `bin/AGSG_CCF_FE/extensions_cfg.txt` and append
   `Super Flippin Duper QB64:qb64` once.
4. Create `Games/Super Flippin Duper QB64/Your Game.qb64` as a text file
   containing the same `<id>` on one line. Relaunch the community menu.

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
