# Chromecast with Google TV: experimental target

Initial hardware: the user's **Chromecast with Google TV HD**. This target builds
a native Android TV APK using the existing SDL2/QB64 Android runtime. It does not
implement a Cast sender/receiver and does not support older, cast-only Chromecasts.

The Windows compiler offers **Chromecast with Google TV** alongside GSG and
iiRcade. The headless EXE uses `--target chromecast`. Both paths share asset
generation, control analysis, saved controller profiles and APK packaging.

After direct-install testing, the user reported that everything was working on
the Chromecast without issues. Earlier installation-verification problems in the
audit log were resolved in their testing. This is user-confirmed Chromecast
operation, not a physical iiRcade cabinet qualification.

The first test APK is ready at `dist/QB64-Chromecast-HD-Test-2026.12.05.apk`.
Both ARM variants built and package checks passed; it has not run on hardware yet.

The separate **iiRcade-target WAV Raiders** APK was subsequently installed and
tested on this Chromecast HD (Android 14, ARM32). Gameplay, injected pause/exit,
relaunch and score persistence passed; the user confirmed audible music and
effects. Evidence is in `.build/chromecast-iircade-validation/`; see `QA.md`.
This does not yet qualify the Chromecast-specific launcher or iiRcade hardware.

## Build on Windows

Open `SuperFlippinDuperQB64.exe`, choose your BASIC source (or WAV Raiders), select
**Chromecast with Google TV**, and set the game name and controls. Under Destination,
choose **Install and run on Chromecast**. Click **Refresh devices** to select a
connected device, or enter the full **IP:port** from the Chromecast's main Wireless
debugging screen. Click **Compile + run on TV**. The compiler checks the connection,
builds the APK, installs it and launches the game. Select another demo and repeat.
The compiler wakes the TV before installing. Watch for Android's app-verification
prompt; a declined verification stops installation and is reported in the build
details. The compiler leaves that decision to you and retains the APK for retry.

Prefer the automatically discovered `adb-..._adb-tls-connect._tcp` entry when
available: it identifies the paired Chromecast across connection-port changes.
The GUI remembers it after a build. Keep Android Platform Tools current for reliable
automatic discovery; the old 34.0.5 installation did not discover this Chromecast,
while 37.0.3 did. A remembered device is given time to reconnect when ADB starts.

This requires a paired Windows ADB connection (see below). Android Platform Tools
must be installed in `%LOCALAPPDATA%/Android/Sdk/platform-tools`, an Android SDK
named by `ANDROID_HOME` / `ANDROID_SDK_ROOT`, or on PATH. `QB64_ADB` can point to
another `adb.exe`. The compiler does not store pairing codes or scan your network.
The connection port may change when wireless debugging or the Chromecast restarts.
An IP address alone is not sufficient for paired wireless debugging.

Each source normally has its own Android package ID, so the included demos can
coexist. Rebuilding a game updates its app while preserving saves. A signature
conflict is reported without uninstalling the existing game. Keep the original
signing key to continue updating it. The compiled APK remains in the package folder,
including if installation fails (its path is in the build details).
After success, **Open package folder** opens that local folder.

Choose **Save APK** instead for a file you can install manually. Use **Prepare tools**
under Build options to download the Android build tools ahead of time.

The same build without a window:

```powershell
& .\SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target chromecast --name 'WAV Raiders TV' --output '.\WAV Raiders TV.apk' | Out-Host
```

Use `--source` instead of `--demo` for your own game, and `--controls-file` for a
reviewed custom mapping. Otherwise both interfaces use the same saved profile
for this source and target, falling back to automatic control analysis.

To build, install and launch directly, replace the example address with the
current connection endpoint from your Chromecast:

```powershell
& .\SuperFlippinDuperQB64.exe --headless --demo wav-raiders --target chromecast --delivery device --device 'IP:PORT' | Out-Host
```

No `--output` is needed for direct installation; supply one if you also want a
copy at a particular location. `--check` validates the connection and build inputs
without installing or launching a game. Automatic analysis maps a gamepad; the
stock remote does not provide every action needed by the examples.

Run from this repository with an existing Debian-based WSL distribution:

```powershell
.\build-console.ps1 doctor chromecast -Distro Forbidden7800-Go-Build
.\build-console.ps1 chromecast .\tools\console\chromecast-smoke.bas -Distro Forbidden7800-Go-Build -Name 'QB64 Chromecast HD Test' -AppId com.jdvideogameproductions.qb64.chromecast_smoke
```

The APK is `.build/console/chromecast-smoke-chromecast/game.apk`.
`android-build.json` records the target, package ID, ABIs and Android API levels;
`elf.txt` records the native-library checks.

Linux/WSL equivalents:

```sh
bash tools/console/build.sh doctor chromecast
bash tools/console/build.sh tools chromecast
bash tools/console/build.sh chromecast tools/console/chromecast-smoke.bas \
  --name 'QB64 Chromecast HD Test' \
  --app-id com.jdvideogameproductions.qb64.chromecast_smoke
```

`tools` prepares cached/downloaded Android tools without compiling a game.
On a new Linux host, `bash tools/console/build.sh setup chromecast` installs the
host prerequisites. The Windows wrapper's `setup` continues to prepare all targets.

The preview includes both `armeabi-v7a` and `arm64-v8a` libraries by default.
Do not infer the installed Android ABI from the chip's capabilities: inspect the
actual device first. `-AndroidAbi armeabi-v7a` / `--android-abi armeabi-v7a` can
produce a smaller 32-bit package after that check. The existing Android defaults
are retained: minimum API 23 and behavior target API 28, with the pinned NDK r27d
and SDK 34 tools. This is a sideload test build, not a Play Store release.
Android builds share the existing local `iircade-debug.keystore`; keep it to
continue updating test installations with the same signing identity.

For a game with data files, supply `-Assets` / `--assets`. Linux builds also accept
`--controls-file` with the existing controller mapping format. Gamepad mappings
are compiled into the APK. The stock remote has fewer buttons than a gamepad;
arbitrary BASIC games may need a paired controller or a game-specific mapping.

## Connect when the hardware is ready

Put the Chromecast and PC on the same network. Enable Developer options and
debugging on the Chromecast. Use the device's available debugging mode: if it
offers wireless pairing, pair using its displayed address/port and pairing code,
then connect to the separate debugging address/port. Firmware without that UI
may expose legacy network ADB after debugging is enabled; its endpoint must be
confirmed on the actual device. Do not assume port 5555 or scan the network.

Use Windows Android SDK Platform Tools (`adb.exe`) for the LAN connection. These
commands contain placeholders; replace them with the device's displayed values:

```powershell
adb pair IP:PAIRING_PORT
adb connect IP:DEBUG_PORT
adb devices -l
$device = 'IP:DEBUG_PORT'
adb -s $device shell getprop ro.product.model
adb -s $device shell getprop ro.build.version.release
adb -s $device shell getprop ro.build.version.sdk
adb -s $device shell getprop ro.product.cpu.abilist
adb -s $device shell wm size
adb -s $device install -r .build/console/chromecast-smoke-chromecast/game.apk
adb -s $device shell am start -W -n com.jdvideogameproductions.qb64.chromecast_smoke/com.jdvideogameproductions.qb64.GameActivity
```

Skip `adb pair` for legacy connections. Accept the authorization prompt on the TV
when shown. Select the device explicitly with `-s` so another connected Android
device is never chosen accidentally. The launch command also works while final
launcher artwork is pending. Capture startup failures with
`adb -s $device logcat -d -t 500`.

## First device pass

1. Confirm install and startup, and record model, Android version and ABI list.
2. Move the square using the remote D-pad. Press OK to request a tone. Verify the
   sound by listening; the on-screen counter only confirms the request.
3. Pair a gamepad: check D-pad and A, then disconnect/reconnect it.
4. Check Back, Home, relaunch, TV sleep/wake, and whether audio stops in background.
5. Check screen edges, scaling, frame pacing and sustained play on the HD device.
6. Build WAV Raiders with its generated assets and exercise real game controls/audio.

Still pending: full Chromecast-specific hardware qualification, launcher
icon/banner artwork, and any runtime changes that device evidence requires.
Remote OK/Back behavior is intentionally
being measured with the existing SDL runtime before adding Android key overrides.

References: [Android TV app setup](https://developer.android.com/training/tv/get-started/create),
[TV controllers](https://developer.android.com/training/tv/get-started/controllers),
[ADB connection and installation](https://developer.android.com/tools/adb).
