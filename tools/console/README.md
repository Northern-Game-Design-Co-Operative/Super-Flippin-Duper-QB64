# Build QB64 games for the consoles

The Linux host compiler translates a BASIC program to C++. The game runtime
then builds for the selected console and uses SDL2 and OpenGL ES for its window,
graphics and input. The original QB64 project is the source for the compiler,
language and runtime. [QB64Official/qb64](https://github.com/QB64Official/qb64/tree/391983b6dad84cd59ed314281636aa5e88e8b540)

## Build the host compiler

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
development library. On Debian multiarch the packages are `libsdl2-dev:armhf`
and `libgles-dev:armhf`. The build verifies the ELF interpreter, hard-float
flags and maximum glibc symbol version (2.22). The game uses the SDL2 and
OpenGL ES implementation on the Go. [GameStation Go firmware maintainer discussion](https://forums.atariage.com/topic/393082-linux-on-gamestation-go/)

```sh
python3 tools/console/build-game.py gamestation-go tools/console/smoke.bas \
    --zig /path/to/zig
```

The output directory contains the ARM executable, its ELF report, runtime
licenses and a `launch.sh` script. Copy the directory as a unit. Invoke
`sh /path/to/launch.sh` from the community firmware's native application
hook or a shell with the launcher display released. The script stages the
executable under `/tmp` for SD cards mounted with `noexec` and uses KMSDRM
for the display. The launcher's existing display handoff remains necessary.
[GameStation Go community firmware](https://sites.google.com/view/agsg-community-firmware/firmware)

## Game compatibility

The console runtime supports QB64 drawing commands and uses the project's
miniaudio subsystem for sound. SDL game controllers map the D-pad to arrow
keys, A to Space, B to left Control, Start to Enter and Back to Escape.
On GameStation Go, the built-in GPIO joystick has a mapping for the D-pad,
primary button, secondary button and Home. Programs can also use the QB64
device interface. The smoke game exercises a 32-bit color screen, DATA, audio,
arrow-key movement and target-sized `_OFFSET` and `_MEM` values. Desktop OpenGL
`SUB _GL`, `$CONSOLE:ONLY` and desktop native library declarations require a
separate port. The build guide covers the console runtime and packaging.
