# Console compilation audit

## iiRcade compiler-app audit — 2026-12-05

- User confirmed Chromecast is working without issues. This supports the shared
  Android runtime; it does not establish physical iiRcade cabinet compatibility.
- Audited GUI/headless iiRcade target selection, name, assets, controller analysis
  and profiles, APK output, WSL/tool preparation and target switching. Added
  handler tests for Chromecast direct-install to iiRcade APK export, including
  actual serialized build and Prepare tools requests; the TV device never carries
  into the iiRcade request. Removed a hidden Chromecast delivery choice from the
  iiRcade selector and clarified target help.
- The iiRcade manifest now explicitly marks touchscreen, fake-touch and gamepad
  features optional. It keeps its normal Android launcher and no Leanback
  requirement. Both ABIs and minimum API 23 / target API 28 remain unchanged.
  Android's implicit touch-feature filtering is documented at
  https://developer.android.com/guide/topics/manifest/uses-feature-element .
- Windows desktop/headless checks, controller-profile checks, 37 control-analysis
  checks, 40 Python build regressions and the JVM asset-staging test passed.
- The real compiler EXE built WAV Raiders for iiRcade in 143 seconds. Independent
  APK inspection confirmed the custom launcher label, all six generated assets,
  both ARM ELF architectures for libmain/SDL2, SDK 23/28, optional touch/gamepad
  features, no Leanback dependency, and valid APK signing. Build-time native
  alignment and ZIP checks also passed. The actual iiRcade Prepare tools command
  passed against the installed toolchain without downloading/installing packages.
  Evidence: `.build/iircade-app-audit/` (`build.log`, `prepare-tools.log`,
  `apk-audit.json`, `apk-badging.txt`, `apk-signature.txt`). APK SHA-256:
  `9d2cb85c5e99163d8f95d9ea305f67aea5905590546e7ec880571cef06cf1dbe`.
- No cabinet was connected and no APK was installed over the user's working
  Chromecast games. Cabinet button order/player inputs, installation method,
  firmware behavior, audio routing and sustained performance remain hardware QA.

## Direct Chromecast deployment — 2026-12-05

- Added **Install and run on Chromecast** to the GUI with a paired-device list
  and editable Wireless debugging IP:port. The same worker is exposed headlessly
  as `--target chromecast --delivery device --device IP:PORT`, with no output
  picker required. The compiled APK is retained locally; an explicit headless
  `--output` can also export it before installation.
- Windows ADB is resolved from the installed Android SDK, PATH or `QB64_ADB`.
  Deployment checks authorization and Android TV support before compilation,
  reconnects/checks before installation, always passes the selected device via
  `-s`, installs with `-r`, and launches the package named by the build metadata.
  Failed installs never trigger uninstall/data clearing. Pairing remains an ADB
  setup step; the compiler does not store codes or scan the network.
- Native fake-ADB regression tests passed for discovery, APK paths with spaces
  and ampersands, selected-device routing, retained local output, install/update,
  launch, non-TV rejection, signature failures and launch failures. Desktop and
  EXE validation passed for the delivery selector and device/port requirements.
  These checks establish software behavior, not a physical-device result.
- The headless EXE completed a real dual-ABI Snake compilation followed by the
  deployment path against a simulated ADB device, with no output filename supplied.
  The APK and metadata were retained and the worker reported success in 135 seconds.
  Evidence: `.build/chromecast-direct-validation/worker.log`. The GUI's hidden
  handler test also verified the actual worker request carries the Chromecast
  target, delivery mode, explicit device and launcher name without an output picker.
- Live validation found the old ADB 34.0.5 unable to rediscover the paired device.
  Official Platform Tools 37.0.3 automatically discovered its stable mDNS identity
  and connected to Chromecast HD. Updated the installed SDK tools with a complete
  backup under `platform-tools-before-chromecast-20261205-162153`, and synchronized
  package metadata. Device selection can now use its stable name instead of a
  changing IP:port; the worker waits for that specific device on ADB startup.
- A real Snake build reached installation on the Chromecast. Android/Play Protect
  returned `INSTALL_FAILED_VERIFICATION_FAILURE`; device logs record verification
  rejection. No app was installed or launched, and no verification setting was
  disabled. The compiler now wakes the TV, announces the possible prompt, uses
  standard non-incremental installation, and reports this rejection explicitly.
  Native regression tests cover this case without retries or data removal.
  Live evidence is `.build/chromecast-direct-validation/live-snake.log`.

## Chromecast desktop target and interface parity — 2026-12-05

- Added Chromecast with Google TV to the Windows target selector, build plan,
  tool preparation, Android SDK discovery, restored target settings, gamepad
  configuration, APK export and target-specific testing help. Its saved controls
  and build output are isolated from iiRcade and GSG.
- Both Android targets now expose their launcher display name in the window;
  GSG filename restrictions apply only to GSG. Headless `--share-compiler`
  uses the same release-sharing worker as the GUI, with explicit overwrite
  protection. The developer launcher also forwards tool preparation and sharing.
- Documented the GUI/headless feature matrix in `README.md`. Both modes cover
  all three targets, demos, assets, names, control profiles, package export,
  GSG SD/install bundles and artwork, tools and compiler sharing. Interactive
  control editing and automation-only check/setup switches remain deliberate
  interface differences. Low-level Android ABI/API/package overrides are outside
  both desktop modes.
- Windows PowerShell 5.1 desktop/headless, EXE, controller profile and 37 control
  analysis checks passed, including the hidden WinForms lifecycle and all three
  target selections. GSG delivery/rollback tests passed with temporary card
  folders; the junction fixture was skipped because Windows denied creating it.
- A real headless EXE WAV Raiders build for Chromecast completed in 144 seconds.
  APK signing, ZIP alignment and native ELF validation passed. `aapt2` confirmed
  the exact launcher label `WAV Raiders TV & Demo`, Leanback launch activity,
  optional touchscreen/gamepad and both ARM32/ARM64 libraries. Evidence:
  `.build/chromecast-desktop-validation/build.log` and `WAV Raiders TV.apk`;
  APK SHA-256 `d0fb284b66ebe4b65b9752b66feca736ef70b7d51e0ea802b3f1df42c5c45e20`.
  This build has not been installed on the Chromecast; launcher artwork and full
  hardware qualification remain pending as described in `CHROMECAST.md`.

## WAV Raiders speaker retest compiler — 2026-12-05

- User requested an end to listening probes and a compiler rebuild for their own
  GSG retest. Updated the demo's generated melody to fundamental/third/fifth
  harmonics with weights 0.50/0.30/0.20. Notes, envelopes, timing, stereo placement,
  BASIC playback gain, runtime and device mixer settings are unchanged.
- The tone replay was heard as quiet 220 Hz, clear 440 Hz and uncertain 880 Hz;
  a separate six-second 880 Hz replay was audible. The user heard something in
  the subsequent original/candidate music comparison but did not identify which
  version. That comparison alone did not confirm the fix; after rebuilding and
  installing with the revised compiler, the user confirmed: "It works!"
- Rebuilt the root EXE and `dist/SuperFlippinDuperQB64-Windows.zip`, with dated
  copy `SuperFlippinDuperQB64-Windows-2026.12.05.3.zip`. Packaged generator matches
  the source. The root EXE completed a real headless GSG WAV Raiders build.
- Verified new music remains four seconds, 44.1 kHz, stereo 16-bit PCM. Its peak
  and RMS are lower than the old file (7914/3359 versus 10320/4665), not boosted.
  Effects, artwork and license assets are byte-identical. The finished game ZIP
  contains music SHA-256
  `4602caf1a12613a7025651df400165d6241e8f66c781c5ad84973fb7430508f7`.
- Evidence: `.build/gsg-speaker-music/compiler-retest-build.log`,
  `retest-assets.json`, and `WAV-Raiders-speaker-retest.zip`. User confirmation
  establishes GSG speaker music playback with the revised demo. Other games'
  audio is unaffected.

## GSG speaker-only missing music investigation — 2026-12-05

- User confirmed WAV Raiders music works through headphones; speaker effects
  work but speaker music does not. User explicitly ruled out gain/volume changes
  as an acceptable workaround. No playback-gain, mixer or production-asset edits
  were made in this investigation.
- Connected to the actual GSG over its existing authenticated SSH connection.
  Installed `music.wav` matches the Android asset SHA-256 recorded below. Its
  recent game log reports ALSA, 48 kHz, stereo. Headphone-detect was 0 and the
  mixer selected SPK during speaker tests.
- Temporary RAM-only WAV probes preserve BASIC's 0.45 music / 0.6 laser gain.
  The first unattended test is excluded. On the replay the user heard neither
  original stereo nor averaged-mono music through native `aplay -D default`.
  In the next test the user heard the two laser effects, but neither left-only
  music nor music with reversed right-channel polarity. The failure therefore
  reproduces outside QB64 and is not fixed by these channel variants.
- Three equal-amplitude 220/440/880 Hz tones were played next; the listening
  result is pending. A temporary harmonic-content candidate was generated but
  has NOT been played or installed. Its measured peak/RMS are below the original
  probe, not boosted. Cause and corrective change remain unconfirmed.
- An attempted actual-game ALSA file capture produced no capture file; do not
  count it as captured PCM. The game exited 0, the temporary launch-script bind
  was removed, the original launcher hash matched, and mixer snapshots matched.
  Later observed volume was 99/99 versus initial 50/50; this investigation only
  read mixer settings and did not make that change.
- Evidence and diagnostic sources: `.build/gsg-speaker-music/`. Test assets on
  the handheld are confined to `/tmp/qb64-speaker-check/`.

## iiRcade APK on Chromecast HD — 2026-12-05

- Built fresh WAV Raiders with the actual `iircade` target, unchanged Android
  activity/manifest, generated assets and a separate test package ID:
  `com.jdvideogameproductions.qb64.iircade_validation`.
- Paired over wireless ADB after Ethernet wireless-debugging enablement failed.
  The connected Chromecast HD reports Android 14/API 34, `armeabi-v7a,armeabi`
  and a 1280x720 display. Its OS uses the APK's ARM32 libraries.
- APK installation and cold launch succeeded. Screenshots verify gameplay,
  ARM32, injected Enter pause, and a saved best score of 160 after injected Back
  and a new process/cold relaunch. Android AAudio opened/started successfully.
  The user explicitly confirmed audible music AND sound effects from the TV.
- Evidence: `.build/chromecast-iircade-validation/` contains the build log,
  APK/ABI metadata, first-launch process log, and gameplay/pause/relaunch images.
  Driver property-access warnings, a swap-behavior warning and startup skipped
  frames occurred; sustained frame pacing was not measured.
- This validates shared Android behavior on Chromecast only. Physical iiRcade
  firmware, cabinet controls, ARM64 execution, sleep/wake and long-session
  performance still require their own checks.
- During this comparison the user reported GSG effects are audible but background
  music is missing. Cause remains unconfirmed. The locally retained December 4
  GSG WAV Raiders `music.wav` and the fresh Android asset match SHA-256
  `af580e0397c838bbaed654d5cd624c7e56b12169253176b99252fedcf02524d2`.
  This does not establish which package/assets are currently installed on GSG.

## Chromecast with Google TV HD scaffold — 2026-12-05

- Added the experimental `chromecast` target to the Linux builder and Windows
  PowerShell wrapper. Android tool preparation, doctor, ABI/API options and APK
  packaging reuse the existing Android pipeline; iiRcade keeps its own manifest.
- Added a TV launcher manifest declaring Leanback and optional touch/gamepad
  hardware, plus a dedicated D-pad/tone BASIC smoke test and `CHROMECAST.md`.
- All 40 `test_build.py` regressions passed in `Forbidden7800-Go-Build` WSL,
  including TV manifest isolation, Android input validation and existing builds.
  Bash/PowerShell syntax checks and the Windows wrapper's Chromecast doctor and
  `-Check` preflight passed. `git diff --check` passed for changed tracked files.
- Built the smoke APK for both ARM ABIs. ELF architecture/ARM64 16 KB alignment,
  APK signing and ZIP alignment checks passed. `aapt2 dump badging` confirmed the
  Leanback activity, optional touchscreen and both native ABIs. Exported and
  SHA-256-verified `dist/QB64-Chromecast-HD-Test-2026.12.05.apk` (10,717,504 bytes).
  Build log: `.build/chromecast-build.log`.
- No Chromecast was connected. Remote/gamepad input, audio, launch/lifecycle,
  scaling and HD-device performance remain unverified. Launcher artwork, GUI
  integration and a rebuilt Windows distribution are deferred.

## Automatic BASIC control analysis — 2026-12-05

- Opening/reopening a source and changing targets now launch a hidden, bounded
  analysis worker. Setup stays locked with a marquee and elapsed-time message;
  a 45-second timeout, close cleanup and manual/retry recovery prevent stuck UI.
  No WSL, Python or network service is needed for the analysis itself.
- New profiles use deterministic suggestions; saved mappings/light overrides
  win. The Analysis tab includes source evidence, missing coverage, combinations
  and limitations. Reapplying suggestions changes keys/pointer settings but
  preserves lights. Windows headless builds use the same analysis unless an
  explicit controls file is supplied. Direct Linux builders retain their defaults.
- `tests/test-control-analysis.ps1` passed 35 checks covering comments/strings,
  constants and procedure scope, aliases, extended INKEY strings, normalization,
  case-sensitive keys, combinations, menu ranges, includes/cycles/conditions,
  missing/oversized files, unsupported/computed inputs, repeatability, physical
  target availability and all five game demos. Opposite D-pad combinations gain
  an extra button where possible. Pointer games retain a real click even when
  the source provides a keyboard alternative with aiming side effects.
- Windows profile, desktop lifecycle and rebuilt EXE suites passed. UI checks
  exercise the actual async worker, full setup lock, saved profile preservation,
  suggested-profile application, timeout, retry and worker cleanup. Main window,
  busy state and analysis dialog were rendered and inspected. Existing 56 Python
  packaging/controller regressions passed in WSL.
- The rebuilt Windows app automatically analyzed Box Zombies and compiled a
  real GSG package: `.build/control-analysis-box-zombies.zip`. Its profile uses
  arrows, A=mouse click, B=Space, Back=Escape and trackball mouse mode; generated
  lighting enables the trackball, D-pad, A and B. Build evidence is in
  `.build/control-analysis-build.stdout.log` and
  `.build/desktop/runs/20261205-132227-91bc4762/`.
- These checks establish source-analysis and packaging behavior, not universal
  semantic understanding or physical gameplay acceptance. Computed/config-file
  bindings, indirect flow, raw devices and unresolved conditions still require
  review. No physical console test was performed for these new suggestions.

## Three imported open-source games — 2026-12-05

- Added Snake (SkyQuest, MIT), Nishikihebi (m-ushi, BSD-3-Clause) and Box Zombies
  (vivid-pixel, GPL-3.0) to the window and headless demo selector. Original
  sources, pinned commits and license hashes are in `demos/imported-games.json`.
  Game licenses are included automatically; Box Zombies also carries its
  adapted source and instructions for supplying the matching compiler Source.zip.
- Native SDL and actual app-built GSG ARM binaries under QEMU passed the same
  bounded gameplay checks: Snake rendered 90 frames, grew to length 2 and saved/
  reloaded score 1; Nishikihebi rendered 180 frames, advanced 111 times to row 3
  and exercised one death; Box Zombies rendered 420 frames, observed its timer
  spawn, hit the enemy and scored 10. Reports are `.build/imported-games/`'s
  `native-results.json` and `go-results.json`.
- The app also built all three iiRcade APKs containing ARM32 and ARM64 libraries.
  Package checks verified game licenses, GPL game source and absence of QA/save
  state. GSG packages are under `.build/imported-games/packages/`; Android
  packages/logs are under `.build/imported-games/android-packages/`.
- The imports exposed an original Snake first-growth rendering error. The
  adaptation initializes tail coordinates, corrects the score-string scan and
  bounds segment growth. Box Zombies now accepts arrows/Space, draws an aiming
  crosshair, ignores dead-enemy damage, bounds movement and floors health at 0.
  Each game README documents its changes; upstream copies remain untouched.
- Desktop/headless and EXE checks passed. An off-screen rendered window confirmed
  all six demo buttons fit in two rows. The full release test now includes all
  six examples, and `tests/test-imported-games.ps1` can test either target alone.
- No physical console test was performed for these imports. Android execution,
  mechanical controls, audible BEEP, device frame timing and suspend/resume
  remain separate acceptance checks. Box Zombies retains its upstream prototype
  behavior without a game-over screen; Nishikihebi and Box Zombies are silent.

## Per-game GSG Smart Lights — 2026-12-05

- Added a fifth controls tab with Automatic/On/Off for all 23 built-in GSG
  lights. Existing profiles gain Automatic without changing their mappings;
  keyboard presets preserve light overrides and the reset button changes only
  lighting. Settings use the existing per-source/per-target persistence and
  controls-file path, and are resolved into the generated launcher for every
  GSG delivery type. Automatic follows assigned mappings, not BASIC analysis.
- LED identities were checked against the downloaded community SD 2.8.9
  `bin/manage_leds.sh`: keypad 1–9, star, 0, hash; trackball; spinner; D-pad;
  A/B/X/Y; L1/L2/R1/R2. Home/Start/Select/Settings/Credit have no exposed GSG
  light. Wireless gamepad lighting is outside this feature.
- Trackball input retains its required sensor-enabling light even with an Off
  override. The dialog and build log explain how to disable trackball input to
  turn it off. Other light overrides do not change input mappings or keymode.
- All 56 Python regression tests passed, including execution of a packaged
  launcher against simulated sysfs and exact restoration of each original LED
  brightness/keymode on successful and failed game exits. Windows profile and
  rebuilt EXE self-tests passed. The Smart Lights tab was rendered and inspected.
- The extracted shareable release also passed EXE checks and compiled WAV Raiders
  to ARM32 with a custom profile. Inspection of the resulting ZIP confirmed only
  D-pad/A/B enabled (LEDs 15/16/17) and the remaining 20 lights off. Evidence:
  `.build/lights-real-build.stdout.log`, `.build/lights-review-controls.json`,
  `.build/WAV Raiders Smart Lights.zip`, `.build/smart-lights-ui.png`.
- Physical light selection and trackball behavior with these new profiles still
  require a GSG check. Earlier in this chat the user confirmed score persistence
  in WAV Raiders Test on the GSG; that build predates Smart Lights.

## Resumed GSG hardware qualification — 2026-12-05

- Fixed the extracted EXE self-test selecting a preset by its old numeric index.
  Presets now keep their previous order, and the UI test selects by name and checks
  the new Arrows + Space / B / X / Y preset's uppercase letter bindings.
- Live probing found 30 kernel keys on agpio-keys, but the firmware SDL library
  exposes 33 remapped button slots. Corrected native keypad and Settings detection,
  plus SDL fallback Credit (10), star (11), hash (12), and Settings (13). Native
  keypad keys are KP0-KP9 plus KEY_9/KEY_0; Settings is KEY_Q. The earlier
  assumption that upstream SDL enumeration described this firmware was incorrect.
- GSG startup now initializes SDL before the audio engine and consumes the initial
  joystick-added events before starting BASIC. This makes the initial `_DEVICES`
  list available before application input code runs.
- Repeated launches exposed a separate graphics teardown defect. An abrupt exit
  after creating a Mali/KMS window left subsequent games unable to initialize;
  the reported SDL udev-symbol error was misleading. A minimal SDL/GLES program
  reproduced the failure after abrupt exit, while three consecutive launches
  with context/window destruction and SDL shutdown passed. QB64 now performs
  that cleanup on the video thread after its current upload finishes. The
  shutdown regression checks the cleanup order and thread as well as exit status.
- On-device compiled BASIC passed synthetic kernel-input checks for D-pad,
  ABXY, shoulders/triggers, Start/Select, Settings/Credit, keypad and spinner;
  `INKEY$`, `_KEYHIT`, `_KEYDOWN`, `INP(&H60)`, simultaneous movement/fire and
  release; and independent raw `_BUTTON` / `_AXIS` input. Injected Home also
  returned successfully to the menu. The actual startup log reports 29 native
  button bindings, mode 25 and the compiled WASD/Z/X mappings.
- The initial logical device list is keyboard, mouse, agpio-keys, two LiteStar
  PC-GamePad interfaces and zadc-keys (six total). This SDL runtime uses its SDL
  joystick event bridge, not the desktop Gamepad_linux.c enumeration path.
  The physical role of each LiteStar interface was not inferred from its name.
- The full 53-test Python suite, SDL input/mapping/pointer/shutdown harnesses,
  Windows profile/desktop/EXE checks, real BASIC virtual-joystick regression,
  and native ALSA captured-audio regression passed after the code corrections.
  Native capture contained 343,927 nonzero samples; peak child RSS was 113,936 KiB.
- Device diagnostics used temporary RAM files and the existing menu's inherited
  display handoff, with a temporary bind overlay for the diagnostic launch.
  The original launch script's checksum was verified after unmounting; no games
  were installed or replaced. Control state and display ownership were restored.
- The fresh extracted Windows release built the final ARM audio diagnostic.
  That binary passed ten consecutive physical GSG launches (five long-audio and
  five short-audio runs), each completing twelve simulated level loads. All ten
  exited successfully and restored the original mode/LED state. ALSA reported
  48 kHz stereo. Observed process high-water RSS peaked at 29,956 KiB for long
  music versus 29,972 KiB for the short baseline; the 60,184,800-byte MP3 did not
  cause a comparable resident-memory increase. This measures the diagnostic,
  not the friend's unavailable game. Volume was restored to 99/99, mode to 18,
  and DRM ownership to the menu; no game or test-tone process remained.
- Evidence: `.build/gsg-controls/controls-hardware-evidence.tar.gz`,
  `final-hardware-audio-evidence.tar.gz`, `final-hardware-audio/results.json`,
  `final-regression.log`, `startup-native-run.log`, and `startup-audio-results.json`.
  The user confirmed audible native WAV playback and the compiled QB64 WAV
  listening test; both were stopped afterward. This is not a speaker-quality
  or latency measurement. Physical switch/sensor actuation, trackball motion on
  hardware, and the friend's unavailable game remain separate acceptance checks.
  Reusable diagnostic sources are `tests/device-controls.bas`,
  `tests/inject-gsg-evdev.c`, and `tests/gsg-controls.json`.

## Long MP3 music — 2026-12-05

- GSG `_SNDOPEN` automatically streams files of at least 1 MiB, or smaller
  native audio files reaching 8 MiB decoded during a bounded probe. Explicit
  STREAM remains supported; MEMORY opts out for sample access. Streaming copies
  reopen independent handles. Existing stop/close semantics are preserved.
- Fixed custom-format detection reading the entire encoded file before rejecting
  MP3: RAD/MIDI now check their signatures first, and module detection uses libxmp
  read/seek callbacks. These changes are scoped to GSG builds.
- Generated original test tones: a 60,184,800-byte MP3 lasting roughly an hour,
  a highly compressed 103,680-byte long MP3, a short WAV, malformed input and
  MIDI/MOD/RAD compatibility fixtures. Twelve simulated level loads passed with
  looping, pause/resume, seeking, independent copies and stop/close. ALSA captured
  substantive PCM output; invalid/missing files returned failure without crashing.
- Native Linux peak process memory was 114,688 KiB for long music versus 113,804
  KiB for the short-sound baseline, including desktop graphics overhead. Before
  fixing format detection the long test peaked at 176,764 KiB. This is a host
  regression measurement, not a physical handheld memory or speaker measurement.
- Reproduction: `tests/make-large-audio.py`, `tests/large-audio.bas`, and
  `tests/capture-audio.py --marker large-audio-ok.txt --max-rss-mib 140`.
  Evidence is under `.build/gsg-controls/audio-*`. The friend's game remains
  unavailable; its crash cause is not established.

## Full GSG control mapping — 2026-12-05

- Replaced the six-input Go dialog with 35 configurable inputs and five motion
  settings across Buttons, Keypad, Trackball / spinner, and Motion keys tabs.
  Includes ABXY, D-pad, all four shoulders/triggers, Start/Select, Settings/Credit,
  Home, twelve keypad buttons and six motion directions. Home defaults to Exit.
  Keyboard and mouse-button destinations may be shared by multiple controls.
- Researched the manufacturer's control diagram, community firmware author's
  keymode notes, local SD 2.8.9 control/LED/autoconfiguration files, community
  frontend button indices and SDL's Linux enumeration. Sources and firmware
  restrictions are linked in README.md. Mode 21 selects keypad; mode 25 selects
  independent relative spinner. Trackball activation requires LED 13. The
  launcher restores the previous mode and all changed LEDs on exit/failure.
- Added raw SDL agpio joystick fallback when evdev is unavailable; this path is
  independent of BASIC's `_DEVICES` dependency. Startup logs report native input
  availability and the actual compiled movement keys. Unexpected device layouts
  are reported instead of assigning guessed keypad indices.
- Headless Windows profile/UI/EXE checks passed. Rendered all four mapping tabs;
  save/cancel remain outside scrolling content. Old profiles retain their original
  bindings and gain defaults for new controls. Added uppercase WASD preset.
- 53 Python tests and native SDL button, motion, pointer and shutdown checks passed,
  including keypad resolution, raw joystick fallback, shared held keys, shoulder
  triggers, reversal/idle release, dropped kernel events, mouse buttons, pointer
  speed/bounds, disabled input and launch-state restoration on game failure.
- A compiled BASIC game received a virtual 33-button agpio joystick and injected
  motion. `INKEY$`, `_KEYHIT`, `_KEYDOWN`, `INP(&H60)`, simultaneous WASD/fire holds,
  releases, keypad and motion keys passed. Fixture sources are in tests/; local
  logs, profiles, UI previews and binaries are under `.build/gsg-controls/`.
- Audio-enabled WAV Raiders built for ARM/GSG, including `miniaudio_impl.cpp.o`
  and linking. Native compilation completed in approximately 15 seconds on this
  host with its existing tool cache. This does not establish the friend's build
  timing or diagnose his particular game. Added five-second elapsed status during
  native game compilation so a quiet compiler does not leave one stale output line.
- The friend's source is unavailable. The saved GSG SSH address timed out during
  this run; no physical buttons, live trackball/spinner, or on-device mapping were
  qualified. Power and volume remain system controls; simultaneous keypad/spinner
  use is not offered by the documented firmware modes.

## Controller mapping — 2026-12-04

- Added the Controls section with four presets, custom keys, Unassigned, and
  separate saved profiles per BASIC source and target. The Go dialog exposes
  D-pad/A/B; Home remains Exit. The iiRcade dialog also exposes X/Y/Start/Back.
  GUI, worker and headless EXE pass the same validated profile into native builds.
- Windows profile and desktop tests passed: default compatibility, invalid-key
  rejection, duplicate bindings, saved-profile replacement, target isolation,
  both dialog layouts, preset/custom selection, embedded resources and EXE paths.
  Rendered and inspected the main window and Go mapping dialog. UI source/target
  switching retained the selected profile and forwarded it into the build plan.
- 51 Linux packaging/configuration tests passed. Default SDL input and shutdown
  checks passed. The custom input harness covered the Go kernel-input path and
  SDL controllers, shared bindings, keyboard coexistence, uppercase, modifiers,
  function keys, Unassigned, focus loss and Home exit.
- A native compiled BASIC fixture received injected SDL controller events and
  verified mapped held keys, uppercase, Enter and releases. An actual GSG build
  through the Windows EXE with `--controls-file` produced the requested ZIP and
  passed the existing ARM32/GLIBC qualification checks.
- Evidence is under `.build/controller-review/`; no physical controller or
  handheld was operated for this change. Android on-device mapping remains
  unverified. Mapping does not rewrite BASIC input logic or map raw joystick,
  trackball, spinner or keypad input.

## Compile-start crash and extracted-release validation — 2026-12-04

- Fixed the graphical build-start failure reported as `The property 'Enabled'
  cannot be found`. PowerShell's case-insensitive dynamic scope resolved the
  Share compiler button to `Start-DesktopBuild`'s `ShareCompiler` switch. The
  control now has a distinct name. Controls enter their busy state before a
  worker starts, another click cannot launch a second worker, and any worker
  already started remains monitored if later startup handling fails.
- Expanded `--self-test` to exercise the real start/progress/completion handlers
  with a simulated process: duplicate clicks, progress/log display, successful
  completion, compiler failure and worker launch failure. No window opens and
  no real build starts in this lifecycle check. Reintroducing the old control
  name makes it fail with the exact reported Enabled-property exception.
- Added `test-release-builds.ps1` for actual end-to-end builds from an extracted
  release ZIP. All three GSG demos passed: WAV Raiders directly installed into
  a prepared card folder with all six artwork slots, Imported Ants exported as
  a manual ZIP, and Simple Test exported as a standalone installer ZIP. All
  three workers reported success and zero sound warnings. The installer EXE's
  hidden self-test passed, and its payload installed through the bundled
  installation engine into a second card folder. ARM32 ELF headers, installed
  manifest hashes, menu IDs, artwork hashes, original-setting backups and an
  unrelated game's save were verified. Evidence: `.build/e2e/b93f4610/`.
- Desktop/headless, EXE, delivery/rollback and release/resharing checks passed.
  Source ZIP validation now includes both desktop and headless entry points.
  These checks reused this PC's existing Debian 12 and Zig setup; the Linux
  QB64 compiler was built afresh inside the extracted release. They do not
  establish a fresh Windows installation or physical GSG gameplay.

## GSG SD installation, artwork and sharing — 2026-12-04

- Added destination modes for manual game ZIPs, direct SD installation and game
  installer ZIPs, plus a separate compiler-sharing action. Tooltips and accessible
  descriptions explain the controls; the artwork dialog displays six previews
  and explicit size/format requirements. Main and artwork windows were rendered
  for layout inspection without a visible interactive session.
- `test-gsg-delivery.ps1` checks exact image sizes, genuine PNG/JPEG formats,
  RGB/RGBA encoding, indexed-file rejection, truncation and corrupt PNG CRCs;
  preflight rejection, backups, idempotent registration, save preservation,
  obsolete asset removal, alternate cover cleanup, wrong theme, path traversal,
  rollback after a simulated sharing violation, artwork ZIPs and standalone
  installer startup. Junction fixture creation is denied by this sandbox, so
  that one dynamic check is skipped; linked-path rejection remains implemented.
- Existing desktop and native-EXE regression suites pass. Checks include the
  added destination selection, required tooltips and artwork dialog lifecycle.
- A real ARMv7 smoke build completed through `--delivery sd` into a prepared
  temporary card fixture, with menu integration and verified files. A second
  real build completed through `--delivery bundle --artwork-file`, producing
  `.build/gsg-delivery-review/Smoke installer.zip`. Worker records are under
  `.build/desktop/runs/20261204-171956-ac68ab11` (SD) and
  `.build/desktop/runs/20261204-172404-068a91de` (installer ZIP).
- Fresh worker execution exposed and fixed dependencies on module autoloading:
  SHA-256 now uses .NET directly and both ZIP assemblies load explicitly.
- The compiler-sharing worker builds the full release without replacing its
  running EXE. `test-gsg-release.ps1` verifies an extracted app, corresponding
  source and resharing from the release's explicit file inventory; generated
  caches and a deliberately added private game/log must be excluded.
- No physical card was written and no new handheld play test was performed.
  The installer requires an existing community card with the custom hook and
  frontend; system artwork uses the GSG theme. Unknown saves are preserved, but
  a game's save-format migration is outside the installer's scope. Card removal
  or power loss can prevent automatic rollback; on-card backups include recovery
  instructions and a changed-file list.

Windows checks (Windows PowerShell):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/tests/test-desktop.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/tests/test-desktop-exe.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/tests/test-gsg-delivery.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tools/console/tests/test-gsg-release.ps1
```

## Timestamped Windows build logs — 2026-12-04

- Worker entries include local date/time, milliseconds, UTC offset and monotonic
  elapsed seconds since worker startup. Multiline diagnostics timestamp each line;
  headless terminal output matches the saved entries. Progress parsing receives
  the original message so percentages and stage detection remain unchanged.
- Windows PowerShell 5.1 checks exercise the actual worker logger, multiline
  errors, progress snapshots, timestamps spanning more than a day, and saved
  error logs while a reader holds the file open.
- Timestamps mark output receipt, not exact operation start/end times: command
  buffering and parallel compilation must be considered when interpreting gaps.

## Game-named Windows logs — 2026-12-04

- New logs include the BASIC source basename, target and unique run identifier;
  tool setup uses `prepare-tools`. GUI monitoring and headless output use the
  same filename as the worker. Existing logs are unchanged.
- Windows PowerShell 5.1 checks cover game names, filename sanitization, tool
  preparation and worker error logging with a concurrent reader.

## Windows build-log sharing fix — 2026-12-04

- Reproduced the reported `build.log` sharing violation in Windows PowerShell
  5.1: `Add-Content` cannot append while a shared reader holds the log open.
  The GUI tails this file while the background worker writes it.
- Replaced that append with an explicit write-only append stream permitting
  shared reads and writes. Each UTF-8 line is flushed and the handles are closed.
- Windows PowerShell 5.1 desktop/headless checks pass, including 100 appends
  with a reader held open, live tail reads, UTF-8 preservation, retention of old
  lines, handle disposal, and worker error reporting with a concurrent reader.
- These checks reproduce the file-lock condition locally; the friend's Windows
  installation still needs a retry with the corrected package.

## First-build progress follow-up — 2026-12-02

- Tool extraction reports the percentage of archive entries processed, reserving
  100% until tar succeeds. The underlying tar extraction preserves executable
  permissions and symlinks.
- QB64 bootstrap reports four named steps and the percentage of completed steps.
  Quiet commands emit a status update every five seconds with elapsed step time.
  These percentages describe work items, not remaining time. Cached compiler use
  is announced explicitly. Both the GUI and headless logs receive these updates.
- All 36 Linux regressions and the Windows progress/parser checks pass, including
  failure exit codes, heartbeat output, and no false completion on extraction failure.
- A real Simple Test GSG compile rebuilt QB64 with 0/25/50/75/100% step
  reports and five-second updates, then saved `.build/output-ui-test/Progress smoke.zip`.
  The original bundled archive extracted with 19,312 entry counts and the resulting
  compiler reported Zig 0.15.2. Native EXE tests passed without opening windows.

## Progress, chosen output and bundled tools — 2026-12-02

- The GUI requires Save as (directory and filename) before enabling Compile.
  Headless builds require `--output FILE`; overwrites require confirmation or
  `--overwrite`. The requested package is exported atomically after a successful
  build. Tests cover extension validation, exact destination paths, and preserving
  existing files when replacement was not authorized.
- A stage progress bar reads atomic progress snapshots: download percentages,
  Ninja completed/total compilation steps, and indeterminate setup/translation/
  packaging stages. Progress parsing and the hidden UI lifecycle tests pass.
- A real headless WAV Raiders GSG build saved the requested
  `.build/output-ui-test/My WAV Raiders.zip` and finished with progress Ready/100.
- The release includes Zig 0.15.2's original 53,733,924-byte archive and pinned
  SHA-256. Unpacking was tested in a fresh cache with network proxies disabled;
  the included compiler reported 0.15.2. Linux OS prerequisites and Android tools
  remain separate first-time dependencies.
- Standalone preparation: `SuperFlippinDuperQB64.exe --prepare-tools --target go`
  or `bash tools/console/build.sh tools go`; substitute `iircade` for Android.
- Zig fallback downloads probe the upstream community mirror list snapshot,
  use four concurrent byte-range requests across fast sources, and verify the
  assembled SHA-256. The complete archive downloaded and verified in 9.6 seconds
  after probing in this test. All 33 Linux regression tests passed, including
  local HTTP fixtures for ranges, corrupt data and preservation of old downloads.

Mirrors: https://ziglang.org/download/community-mirrors/
Pinned archive SHA-256:
`02aa270f183da276e5b5920b1dac44a63f1a49e55050ebde3aecc9eb82f93239`.

## Portable Windows executable — 2026-12-02

`SuperFlippinDuperQB64.exe` is now the primary entry point. Double-clicking opens
the existing graphical compiler; `--headless` runs the same build workflow with
redirectable output and process exit codes. Application scripts are embedded
resources. The shareable ZIP contains the EXE, `compiler/` support files,
`START HERE.txt`, and the corresponding developer sources in `Source.zip`.
There are no loose `.ps1` files, build caches or signing keys in the ZIP.

Headless validation completed without displaying or controlling any windows:

- `--self-test` constructs the UI without showing it and checks initial state,
  demo selection, generated/licensed assets, target switching, invalid source
  handling and normal shutdown. This also exercises the corrected shutdown path
  after a handled error, which previously produced the empty-error-list dialog.
- EXE process tests verify help, argument quoting, errors, exit codes and clear
  failure when the EXE is separated from its compiler support folder.
- The ZIP was extracted to a different directory and its hidden UI check passed.
- That extracted package generated WAV Raiders assets, bootstrapped its own
  Linux QB64 compiler from the included sources, and produced a GSG ZIP with
  exit code 0. The installed WSL system packages and existing Zig cache were
  reused; a completely fresh Windows/WSL installation is still untested.
- The EXE's iiRcade `--check` passed. A trailing separator in the development
  executable's root exposed a Windows PowerShell/WSL quoting issue; application
  roots are now normalized before native invocation, and the check passed again.

Run `tools/console/tests/test-desktop-exe.ps1` after building the executable;
`test-desktop.ps1` checks the underlying scripts. Build the EXE and distributable
with `tools/console/package-desktop.ps1 -Package`. Both development and packaged
builds require Debian-based WSL; packaging does not remove that dependency.

## Windows compile window — 2026-12-02

Headless follow-up: the same root launcher now accepts `-Headless` first,
with `-Source` or `-Demo`, `-Target`, optional `-Assets`/`-Distro`, `-Check`
and `-NoSetup`. This path does not load the window host or open any dialogs.
Validated help and invalid-input exit codes, a no-build GSG check, and a complete
WAV Raiders GSG build through `-Headless -Demo wav-raiders -Target go -NoSetup`.
It generated assets, streamed its log and exited 0 with the finished ZIP.

An error observed when closing the original UI host came from indexing an empty
PowerShell error stream. The host now checks failed invocation state instead;
the corrected host compiles and starts. Further interactive close testing was
stopped when the user requested headless operation. Future desktop checks require
separate permission; automated validation should use the headless path.

Added the root `Open Super Flippin Duper QB64.cmd` launcher: open a main `.bas`,
choose GSG or iiRcade, and compile. The window prepares demo assets, runs the
existing builder in a background process, shows build details and opens the
finished package folder.

Validated in the current Windows/WSL environment:

- Normal launcher startup and native host compilation in a fresh test directory.
- File picker loading `ants-console.bas` and selecting its license assets.
- WAV Raiders selected and compiled through the UI for both GSG and iiRcade.
- Successful completion displayed in the UI; GSG package-folder button opened
  the expected folder. Changing the target invalidated the previous result.
- Desktop checks: script parsing, demo assets, adjacent asset discovery,
  explicit overrides, source/target output isolation, invalid input and worker
  error reporting. Run `powershell -NoProfile -ExecutionPolicy Bypass -File
  tools/console/tests/test-desktop.ps1` on Windows.
- All 30 existing console regression tests passed (`bash tools/console/test.sh`).

The GUI-generated packages are under
`.build/desktop/packages/wav-raiders-45e089e6828d/{go,iircade}` on this checkout;
build logs and requests are under `.build/desktop/runs`. Outputs are local and
ignored by Git. These packages were not installed on hardware in this workflow
check. Installing WSL and system packages on a completely fresh Windows machine
remains untested; the build machine already had the required Linux environment.

## Physical GSG follow-up — 2026-12-02

Installed both final packages on the user's GSG through its existing SSH connection,
under `/sdcard/bin/super-flippin-duper-qb64/wav-raiders` and `langtons-ants`.
The existing smoke test and launch hook were preserved. Both games appear in the
**Super Flippin Duper QB64** community-menu category. The previous game list and
menu hook are backed up at `/sdcard/.qb64-demo-backup.YrAK0I`.

- **Imported Ants:** launched through the real community menu, completed 600 rounds /
  9,000 updates / 15 surviving ants and returned to the menu. A second interactive
  launch displayed the simulation on the GSG's 1024x600 scanout. Input injected
  through the built-in controller event device added an obstacle with A and changed
  speed from 9 to 8 with Left. Home exited and restored launcher DRM ownership.
- **WAV Raiders:** completed all 360 frames, 40 shots, 27 collisions and four shields
  on hardware. Four WAV durations, play/pause flags, advancing playback position,
  32-bit pointers and save readback passed. It restored launcher display ownership
  on completion. Relaunch retained the score of 270. Physical framebuffer captures
  verified graphics, movement, an active shield and an A-button projectile.
- **Audio status:** the game owned the actual Rockchip playback PCM, configured as
  stereo signed 16-bit / 48 kHz with a 4,096-frame buffer. Speaker routing was SPK,
  volume 20%. These establish device playback initialization and progressing sound
  APIs, not audible speaker output. User listening confirmation remains pending.
  Reading the DMA mapping through `/proc/PID/mem` was unsupported, so no physical
  PCM sample-capture claim is made.

Temporary QA-mode files were removed from both installed asset directories.
WAV Raiders was left running interactively for the listening check. Mechanical
button actuation and suspend/resume are not covered by injected input events.
Evidence is local under `.build/gsg-hardware-20261202/`, with framebuffer captures
named `.build/gsg-ants-live.png`, `gsg-ants-controls.png`, `gsg-wav-live.png`,
`gsg-wav-shield.png` and `gsg-wav-fire2.png`. The earlier emulator-only limitations
below are historical; Android runtime validation is still outstanding.

## WAV Raiders, ARM and Android follow-up — 2026-12-02

Added the original, MIT-licensed [WAV Raiders demo](demos/wav-raiders/README.md).
Its generated bitmap and four PCM16 WAV assets exercise a playable shooter,
sprites, particles, collisions, shields, saved scores, compression and pointer-size
checks. This is newly authored integration coverage, not a third-party game import.

### Demo compilation

The independently authored [Langton's Ants](demos/langtons-ants/README.md) was also
imported from Marc Thibeault's MIT-licensed repository at commit
`9deeb88613b38ec72209280318ab3672728fc7a6`. Original source, license and SHA-256
provenance are retained; console changes replace keyboard setup prompts, map
controls and add bounded QA. It exercises indexed-color `POINT`/`PSET`, dynamic
arrays and live statistics, independently of WAV Raiders.

| Package | Configuration | Result |
| --- | --- | --- |
| `.build/console/wav-raiders-go/game-station-go.zip` | ARMv7 hard-float Linux, glibc <= 2.22 | Built; ELF/ABI and ZIP checks passed |
| `.build/console/wav-raiders-iircade/game.apk` | ARM32 + ARM64, min API23 / target API28 | Built; signatures, alignment, ABI and manifest checks passed |
| `.build/console/wav-raiders-android-modern/game.apk` | ARM64 only, min API21 / target API34 | Built through Windows wrapper; signatures, alignment, ABI and manifest checks passed |
| `.build/console/android-api21-check/game.apk` | Smoke fixture, ARM32 + ARM64, min API21 / target API34 | Built; signatures, alignment and manifest checks passed |
| `.build/console/langtons-ants-go/game-station-go.zip` | Imported simulation, GSG ARMv7 | Built; ten clean ARM/QEMU runs after shutdown fix |
| `.build/console/langtons-ants-iircade/game.apk` | Imported simulation, ARM32 + ARM64, min API23 / target API28 | Built; signatures and ABI/alignment checks passed |

Both ARM64 game and SDL2 libraries have 16 KB-aligned ELF LOAD segments. Native
libraries are compressed and extracted by Android at installation. Both final demo
APKs include the max/common-page-size linker settings. Package inspection confirmed
the exact WAV/bitmap/license payloads and absence of the automated-QA marker in the
playable releases. Generated files and detailed logs are local ignored artifacts.

### WAV output

The native SDL and GSG ARM32/QEMU demo binaries each completed 360 scripted frames,
40 shots, 27 collisions and four shields, including save readback. They validated
four WAV durations (22,050/32,000/44,100/48,000 Hz, mono/stereo), looping, overlapping
copies, volume, pause/resume, seek and stop/restart. Pointer sizes were 64 and 32 bits
respectively.

`tests/capture-audio.py` captured actual miniaudio ALSA output through a paced file
sink after the shutdown fix: native output had 573,063 nonzero samples; GSG/QEMU
had 573,075. A silent-WAV negative control was correctly rejected. Reports are
`.build/demo-audio-native.json` and `.build/demo-audio-go.json`. This goes beyond
successful sound API calls but does not measure physical speakers or latency.
No critical WAV decoder/mixer defect was found and no audio runtime patch was needed.

### Graphics shutdown defect found by the imported demo

The first ARM/QEMU Ants runs intermittently crashed after writing their successful
completion marker. A retained ARM core identified the exact cause: the rendering
thread was copying from the SDL upload vector while a worker's `exit()` destroyed
that vector. The faulting source address matched the destroyed vector's allocation.
This was a console runtime use-after-free, not a BASIC simulation failure.

Normal shutdown now publishes the exit status atomically and lets the primary SDL
thread exit between frames. Programs ending before window creation also honor the
request. A new regression requests worker shutdown in the middle of a 640x360 upload,
checks that every pixel remains valid, and verifies primary-thread destruction and
exit statuses 0 and 37. All final playable demo packages were rebuilt with this fix.
The pre-fix executable and debugger evidence are under `.build/android-audit/`.
After the fix, the final GSG Ants binary completed **ten consecutive clean runs**,
each with 600 rounds, 9,000 ant updates and 15 surviving ants. The final native and
GSG WAV Raiders builds also completed their audio captures and exited cleanly.
The repeated ARM run log is `.build/ants-arm-final.log`.

### Android runtime and remaining device checks

The existing Android 14 Google APIs emulator exposed ARM64 translation and accepted
both the smoke and full demo APK installs. Its activity manager reported startup,
but the emulator then failed during native startup and disconnected ADB, including
with software graphics and Vulkan disabled. No rendered-frame or completed-QA result
was obtained. Treat Android runtime/audio as **unverified**, not passed; the cause
of the emulator failure has not been isolated to the game, translation or renderer.
The emulator and network helper were stopped. No firewall access is needed for builds.

Android 5/6/9 device execution and 16 KB page-size runtime remain untested. GSG and
iiRcade still need physical tests of audio, controls, graphics, suspend/resume, save
persistence and menu return. API choices describe build compatibility, not certification
of every Android release. The final regression suite passed **30 tests plus the SDL
input and shutdown harnesses**. The diff whitespace check passes with the existing
upstream CRLF source format accounted for.

## Earlier console audit

Audited the console work introduced in `75389a8cd` and `163663e5c` in this
checkout. Validation used x86-64 Debian 12 under WSL, the pinned console
toolchains already present locally, and the Windows PowerShell entry point.

## Findings corrected

| Finding | Correction |
| --- | --- |
| `$IF 32BIT` / `$IF 64BIT` selected host branches during cross-compilation | Both compiler source and shipped bootstrap now set conditional flags from target pointer size. Smoke tests assert the selected branch. |
| GSG `_DEFLATE$` / `_INFLATE$` builds could not find `zlib.h` | Stage zlib headers when required; setup and prerequisite checks include ARM zlib development files. |
| Rebuilds left deleted assets in the extracted output | Publish a complete managed output directory. Refuse unowned nonempty folders and source/asset overlap. |
| Failed or interrupted publication could lose the last good output | Stage before replacement, serialize publication, restore on failure/cancellation, and retain a recoverable backup if restoration fails. |
| Cached host compiler only checked one source timestamp | Fingerprint bootstrap/runtime inputs, lock builds per checkout, and replace the host compiler only after a successful build. |
| Input releases could leave keys stuck or release another controller's hold | Track the emitted key per input source; release on focus loss/disconnection and preserve overlapping holds. |
| Android launched native code after asset installation failed | Route the failure through SDL's startup error handling before native startup. Keep existing save files intact. |
| Users had little guidance before a build failed | Add help, read-only `doctor`, `-Check` / `--check`, early argument/tool checks, explicit package paths, and bundled GSG installation instructions. |
| Empty asset directories behaved differently across packages | Reject empty subdirectories before compilation with instructions to create writable directories in BASIC. |

## Checks completed

- **Regression suite:** `bash tools/console/test.sh --runtime` passed 26 tests
  plus the C++ SDL input harness. Includes publication concurrency, cancellation,
  rollback, stale assets, argument validation, launcher cleanup/display restoration
  with mocked hardware, and Android asset behavior on a JVM.
- **Windows workflow:** compiled GSG and iiRcade using source, include, asset and
  output paths containing spaces; iiRcade also used a mixed-case target command
  and `QB64 QA & café` as the display name. Help, doctor, explicit distribution
  selection and check mode were exercised.
- **Compiler architecture:** isolated generated-code assertions passed for both
  32-bit and 64-bit conditional branches. Smoke programs also exercised DATA,
  `_OFFSET` and `_MEM` arrays.
- **GSG:** smoke and broader feature packages compiled, passed ELF/hard-float/
  glibc checks, and completed under QEMU ARM with Xvfb. The broader fixture loaded
  a bitmap, TrueType font and WAV, round-tripped compressed data and called
  `_DEVICES`.
- **iiRcade:** smoke and broader feature APKs compiled for both `armeabi-v7a`
  and `arm64-v8a`; APK signing verified. The smoke APK additionally passed
  zip alignment and payload/manifest inspection, including nested assets and
  Unicode display name.
- **Native SDL:** fresh smoke displayed the expected foreground/background
  pixels and wrote its completion marker; the broader feature fixture completed.
- **Failure paths:** actual invalid BASIC and unsupported `$CONSOLE:ONLY` builds
  failed without changing the previous successful output or reporting a package.

Reproduction commands and feature fixtures are in [the build guide](README.md)
and `tests/`. Detailed logs from this audit are local under `.build/audit/`;
they are ignored build artifacts, not repository content.

## Remaining acceptance

Human testing is outstanding. QEMU/Xvfb and JVM tests do not establish actual
console graphics, input mapping, audio quality, Android lifecycle behavior,
or community-menu display handoff. The QEMU environment has no sound card;
successful WAV loading/playback calls are not evidence of audible output.

The original GSG smoke port was reported successful before this audit. These
new builds have not been installed on either physical target during the audit.
Test launch, movement/buttons, sound, assets/saves, exit, relaunch and APK updates
on the devices. Fresh-machine package installation and fresh toolchain downloads
were not repeated; this audit used the existing WSL setup and caches.

Android retains existing copied assets and saves on APK updates; changing bundled
asset content requires migration or clearing app data. Internet access is not
enabled in the current manifest. Desktop `_GL`, `$CONSOLE:ONLY` and desktop
native libraries remain outside this console build workflow.

## 2026-12-04: automatic Windows prerequisites

The Windows app now provisions its own Debian 12 WSL2 distribution and target
prerequisites. Only the Windows feature/MSI helper elevates. Builds and WSL
registration retain the initiating Windows account. A required restart returns
3010 and the UI restores the previous build selections when reopened.

Validated on this host:

- Downloaded the 367,788,032-byte WSL 3.0.5 x64 MSI using eight range connections;
  pinned SHA-256 matched and Authenticode reported a valid Microsoft signature.
  The MSI was not installed because this host already has working WSL.
- Downloaded and verified the pinned 48,526,379-byte Debian 12 rootfs and imported
  a new `SFD-QB64-Debian12` WSL2 distribution. The existing
  `Forbidden7800-Go-Build` distribution remains the default.
- Installed prerequisites into that initially minimal Debian environment. Even
  the initial Python/TLS .deb files used the Windows segmented downloader;
  subsequent packages used authenticated APT SHA-256 plans and Debian mirrors.
  GSG preparation did not require Java. Selecting iiRcade installed Java 17.
- Built WAV Raiders from packaged compiler sources in that new environment:
  `.build/bootstrap-test/WAV-Raiders-fresh.zip`.
- Extracted the Windows release ZIP and passed its EXE interface/CLI tests.
  Its GSG tool preparation and complete iiRcade tool preparation passed using
  `/root/.cache/sfd-qb64/toolchains`, isolated from older distro-specific links.
- Fresh Zig download used seven responding sources and eight connections;
  53,733,924 bytes transferred in 4.2 seconds after probing. Extraction into the
  native Linux cache took about four seconds (versus about two minutes on NTFS).
  These are observations on this connection, not guaranteed download speeds.
- Android NDK, build tools and platform archives downloaded with eight segments
  from official Google endpoints and passed their pinned checksums. GitHub's SDL
  source endpoint refused byte ranges; verified full-transfer fallback passed.
- All 40 Python regression tests passed. Windows tests passed for UI/headless
  behavior, segmented transfers, verified cache reuse, non-range/malformed-range
  fallback, corrupt/truncated downloads, alternate-source retries, read-only
  checks, distro selection, UAC cancellation and required-restart control flow.

Limits: this host already had WSL enabled. Enabling Windows features, the real UAC
credential-switch flow, MSI installation and reboot on a Windows machine that has
never used WSL remain untested end to end; those branches were simulated. No
physical console testing was performed for this installer change. APT handles
signed repository metadata through its own transport; servers that refuse ranges
use verified full transfers. The app does not promise that every remote endpoint
supports segmentation or that all mirrors are reachable.

## 2026-12-06: GSG trackball bridge and QBasic compiler theme

Firmware input inspection and an ARM diagnostic showed that both LiteStar
PC-GamePad interfaces emit SDL_JOYBALLMOTION for relative X/Y movement.
The old runtime handled only SDL_MOUSEMOTION, losing those events. The bridge
now opens both LiteStar ball interfaces at startup (without _DEVICES), handles
hotplug/removal, and applies the existing mouse/key/disabled modes and speed.
_MOUSEMOVE updates the same virtual position used by trackball and mapped clicks.

Box Zombies (GPL-3.0) and Desert Rally (MIT) retain pinned upstream source and
license hashes. Both automatically suggest A=Mouse left, B=Space, trackball=Mouse,
spinner=Disabled. Their crosshairs now start in useful positions. Existing saved
profiles are preserved; Use suggested controls adopts the defaults explicitly.

Validation:
- 58 Python tests plus SDL input, controller, pointer and shutdown harnesses pass.
- Added joystick-ball routing, ignored unrelated devices, coordinate warps,
  mapped clicks, direction-key mapping and unplug-release regression coverage.
- 73 control-analysis checks and controller-profile checks pass.
- On the physical GSG, synthetic kernel relative input on event2 and event3 each
  produced exactly one (13,-7) motion through the firmware SDL and updated
  runtime. Both delivered pointer (333,193) and click/release at that position.
  Reusable harness: tests/test-gsg-trackball-device.cpp. It does not grab the
  display or change key mode; temporary diagnostic binaries were removed.
- Both demos compiled through the Windows EXE into ARM32 GSG ZIPs with licenses.
  QEMU gameplay checks: Box Zombies 420 frames, one timer spawn/hit, score 10;
  Desert Rally 90 frames, steering both ways, 58 shots.
- Main compiler and controller dialog were rendered and visually inspected.
  UI self-test passes, including analysis/build lifecycle and log warning colors.

Evidence: .build/trackball-hardware.log, .build/trackball-regression.log,
.build/trackball-demo-builds.log, .build/trackball-qemu.log,
.build/qbasic-ui-test.log, .build/qbasic-compiler.png, .build/qbasic-controls.png.
Physical trackball actuation, sensitivity/feel and human gameplay remain untested;
synthetic input on hardware and emulation do not establish those properties.
