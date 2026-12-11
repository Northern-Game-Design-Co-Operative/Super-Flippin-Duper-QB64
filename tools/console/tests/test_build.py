"""Fast Linux/WSL regressions; no toolchain downloads or target hardware needed."""

import contextlib
from concurrent.futures import ThreadPoolExecutor
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import threading
from types import SimpleNamespace
import unittest
import xml.etree.ElementTree as ET
from unittest import mock
import zipfile


TOOLS = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("console_build", TOOLS / "build-game.py")
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


class BuildTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="qb64-regression-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        patch = mock.patch.object(build, "WORK", self.root / "work")
        patch.start()
        self.addCleanup(patch.stop)
        self.source = self.root / "My Game.bas"
        self.source.write_text("SYSTEM\n")
        self.output = self.root / "package folder"
        self.result = self.root / "result"
        self.result.mkdir()
        (self.result / "game").write_text("new game")
        self.args = SimpleNamespace(source=self.source, assets=None, target="gamestation-go")

    def parse(self, *options):
        return build.parse_args(["sdl-linux", str(self.source), "--output", str(self.output), *options])

    def test_go_packs_literal_sounds_from_project_and_selected_folder(self):
        self.source.write_text(
            r'''music& = _SNDOPEN("intro.mp3")
' $INCLUDE: 'effects.bi'
IF play% THEN _SNDPLAYFILE "menu.wav" ELSE SYSTEM
''')
        (self.root / "effects.bi").write_text(r'''effect& = _SNDOPEN("Sounds\shoot.mp3", "stream")
_SNDPLAYFILE "assets/melody.ogg" ' Keep the program's assets prefix.
''')
        (self.root / "intro.mp3").write_bytes(b"intro")
        (self.root / "menu.wav").write_bytes(b"beside BASIC")
        (self.root / "assets").mkdir()
        (self.root / "assets/melody.ogg").write_bytes(b"melody")
        selected = self.root / "selected/Sounds"
        selected.mkdir(parents=True)
        (selected / "shoot.mp3").write_bytes(b"shoot")
        (selected / "menu.wav").write_bytes(b"selected folder wins")
        (selected / "image.png").write_bytes(b"other files stay in the package")
        (self.result / "go-display").touch()
        self.output.mkdir()
        sounds = build.go_sound_files(self.source, selected)
        build.package_go(self.result, SimpleNamespace(name="My Game", assets=selected), self.output, [], sounds)
        with zipfile.ZipFile(self.output / "game-station-go.zip") as package:
            self.assertEqual(package.read("assets/intro.mp3"), b"intro")
            self.assertEqual(package.read("assets/shoot.mp3"), b"shoot")
            self.assertNotIn("assets/Sounds/shoot.mp3", package.namelist())
            self.assertEqual(package.read("assets/.qb64-sound-paths"), b"Sounds/shoot.mp3\0shoot.mp3\0")
            self.assertEqual(package.read("assets/assets/melody.ogg"), b"melody")
            self.assertEqual(package.read("assets/menu.wav"), b"selected folder wins")
            self.assertIn("assets/image.png", package.namelist())

    def test_go_packages_one_copy_for_selected_folder_prefixed_sound_paths(self):
        (self.result / "go-display").touch()
        for prefix in ("assets", "resources"):
            with self.subTest(prefix=prefix):
                selected = self.root / prefix
                (selected / "music").mkdir(parents=True)
                (selected / "music/beat loop.mp3").write_bytes(b"track")
                self.source.write_text('music& = _SNDOPEN("music/beat loop.mp3")\n'
                                       f'_SNDPLAYFILE ".\\{prefix}\\music\\beat loop.mp3"\n')
                output = self.root / f"package-{prefix}"
                output.mkdir()
                sounds = build.go_sound_files(self.source, selected)
                build.package_go(self.result, SimpleNamespace(name="My Game", assets=selected), output, [], sounds)
                with zipfile.ZipFile(output / "game-station-go.zip") as package:
                    tracks = [path for path in package.namelist() if path.endswith(".mp3")]
                    self.assertEqual(tracks, ["assets/music/beat loop.mp3"])
                    self.assertEqual(package.read(tracks[0]), b"track")
                    self.assertEqual(package.read("assets/.qb64-sound-paths"),
                                     f"{prefix}/music/beat loop.mp3\0music/beat loop.mp3\0".encode())

    def test_missing_and_nonportable_sounds_warn_and_check_continues(self):
        self.source.write_text(r'''_SNDPLAYFILE "missing.mp3"
REM _SNDPLAYFILE "comment.wav"
s& = _SNDOPEN("C:\Users\example\sound.mp3")
t& = _SNDOPEN("../outside.wav")
u& = _SNDOPEN("dynamic/" + track$)
''')
        args = build.parse_args(['go', str(self.source), '--output', str(self.output), '--zig', '/tmp/zig', '--check',
                                 '--dependencies-file', str(self.root / 'obsolete-profile.json')])
        output = io.StringIO()
        with mock.patch.object(build, 'parse_args', return_value=args), mock.patch.object(build, 'check_tools') as check:
            with contextlib.redirect_stdout(output):
                build.main()
            check.assert_called_once_with(args)
        log = output.getvalue()
        self.assertIn('Sound file not found: missing.mp3', log)
        self.assertIn('C:/Users/example/sound.mp3', log)
        self.assertIn('../outside.wav', log)
        self.assertNotIn('dynamic/', log)
        self.assertNotIn('comment.wav', log)
        self.assertIn('Ready to build', log)
        self.assertFalse(self.output.exists())

    def test_sibling_assets_are_used_without_a_profile(self):
        assets = self.root / 'assets'
        assets.mkdir()
        (assets / 'image.png').write_bytes(b'game image')
        self.assertEqual(self.parse().assets, assets)

    def test_go_menu_entry_handles_names_that_need_a_fallback(self):
        (self.result / "go-display").touch()
        for index, (name, menu_name) in enumerate((("雪", "雪"), ("A" * 255, None))):
            with self.subTest(name=name):
                output = self.root / f"package-{index}"
                output.mkdir()
                build.package_go(self.result, SimpleNamespace(name=name, assets=None), output, [])
                with zipfile.ZipFile(output / "game-station-go.zip") as archive:
                    menu_file, = (path for path in archive.namelist() if path.endswith(".qb64"))
                    game_id = archive.read(menu_file).decode("ascii").strip()
                    self.assertRegex(game_id, r"^game-[a-f0-9]{12}$")
                    self.assertEqual(menu_file, f"{menu_name or game_id}.qb64")
                    self.assertIn(name, archive.namelist())

    def assert_parse_error(self, options, message):
        stderr = io.StringIO()
        with contextlib.redirect_stderr(stderr), self.assertRaises(SystemExit) as error:
            self.parse(*options)
        self.assertEqual(error.exception.code, 2)
        self.assertIn(message, stderr.getvalue())

    def test_spaces_and_default_display_name(self):
        args = self.parse()
        self.assertEqual(args.source, self.source)
        self.assertEqual(args.name, "My Game")
        self.assertEqual(args.app_id, "com.jdvideogameproductions.qb64.game_my_game")

    def test_go_name_validation_and_default(self):
        command = ["go", str(self.source), "--zig", str(self.root / "zig")]
        self.assertEqual(build.parse_args(command).name, "My Game")
        self.assertEqual(build.parse_args([*command, "--name=Morph Falls"]).name, "Morph Falls")
        for name in ("", "bad/name", "bad\\name", "bad\nname", "NUL.txt", "Game.",
                     "Game ", "LAUNCH.SH", "last-run.log", "licenses", "é" * 128):
            with self.subTest(name=name), contextlib.redirect_stderr(io.StringIO()) as errors:
                with self.assertRaises(SystemExit) as error:
                    build.parse_args([*command, f"--name={name}"])
                self.assertEqual(error.exception.code, 2)
                self.assertIn("game name", errors.getvalue().lower())
        reserved_source = self.source.with_name("go-display.bas")
        self.source.rename(reserved_source)
        command[1] = str(reserved_source)
        self.assertEqual(build.parse_args(command).name, "game")

    def test_unknown_option_is_actionable(self):
        self.assert_parse_error(["--asset", "missing", "--typo"], "unrecognized arguments")

    def test_missing_assets_rejected(self):
        self.assert_parse_error(["--assets", str(self.root / "missing")], "--assets must be a directory")

    def test_empty_asset_subdirectory_rejected_before_compiling(self):
        assets = self.root / "assets"
        (assets / "empty saves").mkdir(parents=True)
        self.assert_parse_error(["--assets", str(assets)], "Empty asset directory")

    def test_missing_source_rejected(self):
        self.source.unlink()
        self.assert_parse_error([], "BASIC source file not found")

    def test_output_must_not_contain_source(self):
        with self.assertRaisesRegex(ValueError, "source or assets"):
            build.validate_output(self.root, self.source, None)

    def test_output_must_not_be_repository(self):
        with self.assertRaisesRegex(ValueError, "project"):
            build.validate_output(build.ROOT, self.source, None)

    def test_output_must_not_overlap_assets(self):
        assets = self.root / "assets"
        assets.mkdir()
        for output in (assets, assets / "out", self.root):
            with self.subTest(output=output), self.assertRaises(ValueError):
                build.validate_output(output, self.source, assets)

    def test_existing_file_rejected(self):
        self.output.write_text("user data")
        with self.assertRaisesRegex(ValueError, "not a directory"):
            build.publish(self.result, self.output, self.args)
        self.assertEqual(self.output.read_text(), "user data")

    def test_unmanaged_directory_preserved(self):
        self.output.mkdir()
        existing = self.output / "notes.txt"
        existing.write_text("keep me")
        with self.assertRaisesRegex(ValueError, "not a managed build directory"):
            build.publish(self.result, self.output, self.args)
        self.assertEqual(existing.read_text(), "keep me")

    def test_wrong_marker_rejected(self):
        self.output.mkdir()
        (self.output / build.OUTPUT_MARKER).write_text('{"builder": "someone-else"}')
        with self.assertRaisesRegex(ValueError, "Unrecognized"):
            build.publish(self.result, self.output, self.args)

    def test_invalid_marker_data_rejected(self):
        self.output.mkdir()
        for data in ("[]", "null", '"text"', "not JSON"):
            with self.subTest(data=data):
                (self.output / build.OUTPUT_MARKER).write_text(data)
                with self.assertRaises(ValueError):
                    build.publish(self.result, self.output, self.args)

    def test_success_replaces_all_old_assets(self):
        (self.result / "assets").mkdir()
        (self.result / "assets/obsolete.txt").write_text("old asset")
        build.publish(self.result, self.output, self.args)
        (self.result / "assets/obsolete.txt").unlink()
        (self.result / "assets/current.txt").write_text("new asset")
        (self.result / "game").write_text("updated game")
        build.publish(self.result, self.output, self.args)
        self.assertFalse((self.output / "assets/obsolete.txt").exists())
        self.assertEqual((self.output / "assets/current.txt").read_text(), "new asset")
        self.assertEqual((self.output / "game").read_text(), "updated game")
        self.assertEqual(json.loads((self.output / build.OUTPUT_MARKER).read_text())["target"], "gamestation-go")

    def test_rebuild_without_assets_removes_previous_asset_directory(self):
        (self.result / "assets").mkdir()
        (self.result / "assets/obsolete.txt").write_text("old asset")
        build.publish(self.result, self.output, self.args)
        (self.result / "assets/obsolete.txt").unlink()
        (self.result / "assets").rmdir()
        build.publish(self.result, self.output, self.args)
        self.assertFalse((self.output / "assets").exists())

    def test_failed_staging_keeps_previous_output(self):
        build.publish(self.result, self.output, self.args)
        with mock.patch.object(build.shutil, "copytree", side_effect=OSError("disk full")):
            with self.assertRaisesRegex(OSError, "disk full"):
                build.publish(self.result, self.output, self.args)
        self.assertEqual((self.output / "game").read_text(), "new game")
        self.assertFalse(list(self.root.glob(".qb64-publish-*")))

    def test_failed_final_rename_restores_previous_output(self):
        build.publish(self.result, self.output, self.args)
        (self.result / "game").write_text("replacement")
        original = Path.rename

        def fail_publication(path, destination):
            if path.name == "new":
                raise OSError("rename denied")
            return original(path, destination)

        with mock.patch.object(Path, "rename", fail_publication):
            with self.assertRaisesRegex(OSError, "rename denied"):
                build.publish(self.result, self.output, self.args)
        self.assertEqual((self.output / "game").read_text(), "new game")
        self.assertFalse(list(self.root.glob(".qb64-publish-*")))

    def test_failed_rollback_keeps_recoverable_backup(self):
        build.publish(self.result, self.output, self.args)
        (self.result / "game").write_text("replacement")
        original = Path.rename

        def fail_publication_and_rollback(path, destination):
            if path.name in ("new", "previous"):
                raise OSError("rename denied")
            return original(path, destination)

        with mock.patch.object(Path, "rename", fail_publication_and_rollback):
            with self.assertRaisesRegex(ValueError, "previous build is safe") as error:
                build.publish(self.result, self.output, self.args)
        backups = list(self.root.glob(".qb64-publish-*/previous"))
        self.assertEqual(len(backups), 1)
        self.assertEqual((backups[0] / "game").read_text(), "new game")
        self.assertIn(str(backups[0]), str(error.exception))

    def test_cancelled_publication_restores_previous_output(self):
        build.publish(self.result, self.output, self.args)
        (self.result / "game").write_text("replacement")
        original = Path.rename

        def cancel_publication(path, destination):
            if path.name == "new":
                raise KeyboardInterrupt()
            return original(path, destination)

        with mock.patch.object(Path, "rename", cancel_publication):
            with self.assertRaises(KeyboardInterrupt):
                build.publish(self.result, self.output, self.args)
        self.assertEqual((self.output / "game").read_text(), "new game")
        self.assertFalse(list(self.root.glob(".qb64-publish-*")))

    def test_concurrent_publications_serialize_and_leave_complete_result(self):
        second_result = self.root / "second-result"
        second_result.mkdir()
        (second_result / "game").write_text("second game")
        first_entered = threading.Event()
        allow_first = threading.Event()
        second_attempted = threading.Event()
        second_entered = threading.Event()
        original_publish = build.publish_locked
        original_lock = build.fcntl.flock

        def pause_first(result, output, args):
            if result == self.result:
                first_entered.set()
                if not allow_first.wait(5):
                    raise RuntimeError("test timed out waiting to publish")
            else:
                second_entered.set()
            return original_publish(result, output, args)

        def observe_lock(lock, operation):
            if first_entered.is_set():
                second_attempted.set()
            return original_lock(lock, operation)

        with mock.patch.object(build, "publish_locked", pause_first), \
                mock.patch.object(build.fcntl, "flock", observe_lock), \
                ThreadPoolExecutor(max_workers=2) as workers:
            first = workers.submit(build.publish, self.result, self.output, self.args)
            try:
                self.assertTrue(first_entered.wait(5))
                second = workers.submit(build.publish, second_result, self.output, self.args)
                self.assertTrue(second_attempted.wait(5))
                self.assertFalse(second_entered.wait(0.1), "second publish bypassed output lock")
            finally:
                allow_first.set()
            first.result(timeout=5)
            second.result(timeout=5)
        self.assertTrue(second_entered.is_set())
        self.assertEqual((self.output / "game").read_text(), "second game")
        self.assertFalse(list(self.root.glob(".qb64-publish-*")))

    def test_missing_tools_reported_together(self):
        args = self.parse("--qb64", str(self.root / "missing-compiler"))
        with mock.patch.object(build.shutil, "which", return_value=None):
            with self.assertRaises(ValueError) as error:
                build.check_tools(args)
        self.assertIn("missing-compiler", str(error.exception))
        self.assertIn("cmake", str(error.exception))
        self.assertIn("readelf", str(error.exception))
        self.assertIn("setup", str(error.exception))

    def test_android_package_id_rejected_before_compiling(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            build.parse_args(["iircade", str(self.source), "--ndk", str(self.root),
                              "--sdl", str(self.root), "--android-tools", str(self.root),
                              "--android-jar", str(self.root / "android.jar"),
                              "--app-id", "not a.package", "--output", str(self.output)])
        self.assertEqual(error.exception.code, 2)

    def android_args(self, *options):
        return build.parse_args(["iircade", str(self.source), "--ndk", str(self.root),
                                 "--sdl", str(self.root), "--android-tools", str(self.root),
                                 "--android-jar", str(self.root / "android.jar"),
                                 "--output", str(self.output), *options])

    def test_android_default_and_selected_abi_api_manifest(self):
        defaults = self.android_args()
        self.assertEqual(defaults.android_abis, ["armeabi-v7a", "arm64-v8a"])
        self.assertEqual((defaults.android_min_api, defaults.android_target_api), (23, 28))
        selected = self.android_args("--android-abi", "arm64-v8a", "--android-min-api", "21",
                                     "--android-target-api", "34", "--name", 'Game & "Demo"')
        self.assertEqual(selected.android_abis, ["arm64-v8a"])
        manifest = ET.fromstring(build.android_manifest(selected))
        android = "{http://schemas.android.com/apk/res/android}"
        self.assertEqual(manifest.find("uses-sdk").get(android + "minSdkVersion"), "21")
        self.assertEqual(manifest.find("uses-sdk").get(android + "targetSdkVersion"), "34")
        self.assertEqual(manifest.find("application").get(android + "label"), 'Game & "Demo"')
        features = {f.get(android + "name"): f.get(android + "required")
                    for f in manifest.findall("uses-feature")}
        for name in ("android.hardware.touchscreen", "android.hardware.faketouch", "android.hardware.gamepad"):
            self.assertEqual(features[name], "false")
        self.assertNotIn("android.software.leanback", features)
        categories = [c.get(android + "name") for c in manifest.findall(".//category")]
        self.assertIn("android.intent.category.LAUNCHER", categories)
        self.assertNotIn("android.intent.category.LEANBACK_LAUNCHER", categories)

    def test_android_invalid_api_and_abi_rejected(self):
        for options in (("--android-min-api", "19"), ("--android-min-api", "29"),
                        ("--android-abi", "x86"), ("--android-target-api", "0")):
            with self.subTest(options=options), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as error:
                    self.android_args(*options)
                self.assertEqual(error.exception.code, 2)
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            build.parse_args(["sdl-linux", str(self.source), "--android-min-api", "23"])

    def test_chromecast_tv_manifest_and_android_options(self):
        args = build.parse_args(["chromecast", str(self.source), "--ndk", str(self.root),
                                 "--sdl", str(self.root), "--android-tools", str(self.root),
                                 "--android-jar", str(self.root / "android.jar"),
                                 "--android-abi", "armeabi-v7a", "--name", 'TV & "Game"'])
        self.assertEqual(args.android_abis, ["armeabi-v7a"])
        self.assertTrue(str(args.output).endswith("My Game-chromecast"))
        android = "{http://schemas.android.com/apk/res/android}"
        manifest = ET.fromstring(build.android_manifest(args))
        features = {f.get(android + "name"): f.get(android + "required")
                    for f in manifest.findall("uses-feature")}
        self.assertEqual(features["android.software.leanback"], "true")
        self.assertEqual(features["android.hardware.touchscreen"], "false")
        self.assertEqual(features["android.hardware.gamepad"], "false")
        self.assertEqual(manifest.find("application").get(android + "label"), 'TV & "Game"')
        categories = [c.get(android + "name") for c in manifest.findall(".//category")]
        self.assertIn("android.intent.category.LEANBACK_LAUNCHER", categories)
        arcade = build.android_manifest(self.android_args())
        self.assertNotIn("LEANBACK_LAUNCHER", arcade)

    def test_chromecast_requires_android_tools_and_valid_package_id(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            build.parse_args(["chromecast", str(self.source)])
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            build.parse_args(["chromecast", str(self.source), "--ndk", str(self.root),
                              "--sdl", str(self.root), "--android-tools", str(self.root),
                              "--android-jar", str(self.root / "android.jar"), "--app-id", "bad-id"])

    def test_android_elf_checks_architecture_and_every_load_alignment(self):
        arm64 = ("Class: ELF64\nMachine: AArch64\n"
                 "  LOAD 0x000000 0x000000 0x000000 0x00100 0x00100 R E 0x4000\n"
                 "  LOAD 0x004000 0x004000 0x004000 0x00100 0x00100 RW 0x4000\n")
        build.check_android_elf(arm64, "arm64-v8a", "test.so")
        build.check_android_elf(arm64.replace("ELF64", "ELF32").replace("AArch64", "ARM")
                                .replace("0x4000", "0x1000"), "armeabi-v7a", "test.so")
        for report in (arm64.replace("0x4000", "0x1000", 1),
                       arm64.replace("ELF64", "ELF32"), "Class: ELF64\nMachine: AArch64\n"):
            with self.subTest(report=report), self.assertRaises(ValueError):
                build.check_android_elf(report, "arm64-v8a", "test.so")

    def test_android_version_limits_prevent_silent_toolchain_clamping(self):
        (self.root / "meta").mkdir()
        (self.root / "meta/platforms.json").write_text('{"min": 21, "max": 35}')
        (self.root / "source.properties").write_text("AndroidVersion.ApiLevel=34\n")
        build.check_android_versions(self.android_args("--android-min-api", "21", "--android-target-api", "34"))
        for options in (("--android-min-api", "36", "--android-target-api", "36"),
                        ("--android-target-api", "35")):
            with self.subTest(options=options), self.assertRaises(ValueError):
                build.check_android_versions(self.android_args(*options))


class LauncherTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="qb64-launch-test-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name) / "Game Folder"
        self.root.mkdir()
        self.report = self.root / "report.txt"
        self.launcher = self.root / "launch.sh"
        self.launcher.write_bytes((TOOLS / "launch-go.sh").read_bytes().replace(b"\r\n", b"\n"))
        (self.root / "game").write_text(
            '#!/bin/sh\n'
            '{ printf "%s\\n" "$PWD" "$0" "$SDL_VIDEODRIVER" "$#"; '
            'printf "<%s>\\n" "$@"; } > "$QB64_TEST_REPORT"\n'
            'exit "${QB64_TEST_STATUS:-0}"\n'
        )

    def launch(self, *arguments, status=0, driver="x11"):
        return subprocess.run(["sh", str(self.launcher), *arguments], text=True,
                              capture_output=True, timeout=10, env={**os.environ,
                              "SDL_VIDEODRIVER": driver, "QB64_TEST_REPORT": str(self.report),
                              "QB64_TEST_STATUS": str(status)})

    def assert_cleaned(self):
        staged_game = Path(self.report.read_text().splitlines()[1])
        self.assertNotEqual(staged_game.parent, self.root)
        self.assertFalse(staged_game.parent.exists(), "temporary executable directory leaked")

    def test_argument_boundaries_spaces_and_cleanup(self):
        result = self.launch("argument with spaces", "", "*", "$HOME")
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = self.report.read_text().splitlines()
        self.assertEqual(lines[0], str(self.root))
        self.assertEqual(lines[2:], ["x11", "4", "<argument with spaces>", "<>", "<*>", "<$HOME>"])
        self.assert_cleaned()

    def test_assets_are_working_directory(self):
        assets = self.root / "assets"
        assets.mkdir()
        result = self.launch()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.report.read_text().splitlines()[0], str(assets))
        self.assert_cleaned()

    def test_gsg_mode_trackball_activation_and_restore_after_failure(self):
        sysroot = self.root / 'fake sys'
        mode = sysroot / 'devices/platform/usb_control/key_mode'
        mode.parent.mkdir(parents=True)
        mode.write_text('22\n')
        lights = []
        for index in range(1, 24):
            light = sysroot / f'class/leds/key_led{index}/brightness'
            light.parent.mkdir(parents=True)
            light.write_text('7\n')
            lights.append(light)
        game = self.root / 'game'
        original = game.read_text()
        observation = self.root / 'controls-during-game.txt'
        game.write_text(original.replace('exit "${QB64_TEST_STATUS:-0}"',
            'cat "$QB64_GO_SYS_ROOT/devices/platform/usb_control/key_mode" '
            '"$QB64_GO_SYS_ROOT/class/leds/key_led13/brightness" '
            '"$QB64_GO_SYS_ROOT/class/leds/key_led14/brightness" '
            '"$QB64_GO_SYS_ROOT/class/leds/key_led1/brightness" > "$QB64_CONTROL_OBSERVATION"\n'
            'exit "${QB64_TEST_STATUS:-0}"'))
        source = self.launcher.read_text()
        for selected, expected in ((21, ['21','255','0','255']), (25, ['25','255','255','0'])):
            self.launcher.write_text(source.replace('go_key_mode=21', f'go_key_mode={selected}'))
            with mock.patch.dict(os.environ, {'QB64_GO_SYS_ROOT': str(sysroot),
                                             'QB64_CONTROL_OBSERVATION': str(observation)}):
                result = self.launch(status=23)
            self.assertEqual(result.returncode, 23, result.stderr)
            self.assertEqual(observation.read_text().splitlines(), expected)
            self.assertEqual(mode.read_text(), '22\n')
            self.assertTrue(all(light.read_text() == '7\n' for light in lights))
            self.assert_cleaned()

    def test_named_zip_launches_executable_with_spaces_and_punctuation(self):
        build_dir = self.root / "build"
        package = self.root / "package"
        assets = self.root / "assets"
        for folder in (build_dir, package, assets):
            folder.mkdir()
        (self.root / "game").rename(build_dir / "game")
        (build_dir / "go-display").touch()
        (assets / "music.ogg").touch()
        name = "Morph Falls' $Deluxe & Friends"
        build.package_go(build_dir, SimpleNamespace(name=name, assets=assets), package, [])
        installed = self.root / "installed game"
        with zipfile.ZipFile(package / "game-station-go.zip") as archive:
            self.assertIn(name, archive.namelist())
            self.assertNotIn("game", archive.namelist())
            self.assertIn("assets/music.ogg", archive.namelist())
            self.assertEqual(archive.read(f"{name}.qb64"), b"morph-falls-deluxe-friends\n")
            instructions = archive.read("INSTALL.txt").decode("utf-8")
            self.assertIn(f'Copy "{name}.qb64"', instructions)
            self.assertIn("bin/super-flippin-duper-qb64/morph-falls-deluxe-friends", instructions)
            archive.extractall(installed)
        self.launcher = installed / "launch.sh"
        result = self.launch("one argument")
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = self.report.read_text().splitlines()
        self.assertEqual(lines[0], str(installed / "assets"))
        self.assertEqual(lines[3:], ["1", "<one argument>"])
        self.assert_cleaned()

    def test_packaged_smart_lights_apply_and_restore_on_success_and_failure(self):
        sysroot = self.root / 'fake sys'
        mode = sysroot / 'devices/platform/usb_control/key_mode'
        mode.parent.mkdir(parents=True)
        mode.write_text('18\n')
        lights = []
        for index in range(1, 24):
            light = sysroot / f'class/leds/key_led{index}/brightness'
            light.parent.mkdir(parents=True)
            light.write_text(f'{index}\n')
            lights.append(light)
        build_dir, package = self.root / 'build', self.root / 'package'
        build_dir.mkdir()
        package.mkdir()
        observation = self.root / 'lights-during-game.txt'
        original = (self.root / 'game').read_text()
        (build_dir / 'game').write_text(original.replace('exit "${QB64_TEST_STATUS:-0}"',
            'for i in $(seq 1 23); do cat "$QB64_GO_SYS_ROOT/class/leds/key_led$i/brightness"; done '
            '> "$QB64_LIGHT_OBSERVATION"\nexit "${QB64_TEST_STATUS:-0}"'))
        (build_dir / 'go-display').touch()
        controls, _ = build.controller_mapping()
        controls.update(GoMode='spinner', TrackballMode='disabled', LightA='off',
                        LightR2='on', LightKeypadStar='on')
        build.package_go(build_dir, SimpleNamespace(name='Light Test', assets=None, controls=controls), package, [])
        installed = self.root / 'installed'
        with zipfile.ZipFile(package / 'game-station-go.zip') as archive:
            archive.extractall(installed)
        self.launcher = installed / 'launch.sh'
        expected = [0] * 23
        # Manual star override, spinner, D-pad, B/X/Y and R2. Trackball is disabled.
        for led in (10, 14, 15, 17, 18, 19, 23): expected[led - 1] = 255
        for status in (0, 23):
            with mock.patch.dict(os.environ, {'QB64_GO_SYS_ROOT': str(sysroot),
                                             'QB64_LIGHT_OBSERVATION': str(observation)}):
                result = self.launch('one argument', status=status)
            self.assertEqual(result.returncode, status, result.stderr)
            self.assertEqual([int(value) for value in observation.read_text().splitlines()], expected)
            self.assertEqual(mode.read_text(), '18\n')
            self.assertEqual([light.read_text() for light in lights], [f'{i}\n' for i in range(1, 24)])
            self.assertEqual(self.report.read_text().splitlines()[3:], ['1', '<one argument>'])
            self.assert_cleaned()

    def test_game_failure_propagates_and_cleans_up(self):
        result = self.launch(status=23)
        self.assertEqual(result.returncode, 23, result.stderr)
        self.assert_cleaned()

    def test_display_restored_after_game_failure(self):
        display_log = self.root / "display.log"
        helper = self.root / "go-display"
        helper.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$QB64_TEST_DISPLAY_LOG"\n'
                          'if [ "$1" = release ]; then echo 14; fi\n')
        with mock.patch.dict(os.environ, {"QB64_TEST_DISPLAY_LOG": str(display_log)}):
            result = self.launch(status=23, driver="KMSDRM")
        self.assertEqual(result.returncode, 23, result.stderr)
        self.assertEqual(display_log.read_text().splitlines(), ["release", "restore 14"])
        self.assert_cleaned()


class GoMenuTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="qb64-menu-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.install = self.root / "sample"
        self.install.mkdir()
        self.entry = self.root / "Sample Game.qb64"
        self.menu_log = self.root / "last-launch.log"
        self.game_log = self.install / "last-run.log"
        self.hook = self.root / "go-menu.sh"
        script = (TOOLS / "go-menu.sh").read_text()
        self.hook.write_text(script.replace("/sdcard/bin/super-flippin-duper-qb64", str(self.root)))

    def run_hook(self):
        command = ["sh", "-c", '. "$1"', "sh", str(self.hook), "", "", str(self.entry)]
        env = dict(os.environ, GAME_PATH="/mnt/sdcard/games/superflippinduperqb64/samplegame.qb64")
        return subprocess.run(command, env=env, capture_output=True).returncode

    def test_windows_entry_runs_game_and_records_status(self):
        (self.install / "launch.sh").write_text("echo game started\nexit 7\n")
        for entry_bytes in (b"sample\n", b"\xef\xbb\xbfsample\r\n"):
            with self.subTest(entry_bytes=entry_bytes):
                self.entry.write_bytes(entry_bytes)
                self.assertEqual(self.run_hook(), 7)
                self.assertEqual(self.game_log.read_text(), "game started\n")
                message = self.menu_log.read_text()
                self.assertIn(str(self.game_log), message)
                self.assertIn("status 7", message)

    def test_setup_errors_are_logged_before_game_starts(self):
        self.assertEqual(self.run_hook(), 1)
        self.assertIn("Could not read", self.menu_log.read_text())
        self.entry.write_text("../bad\n")
        self.assertEqual(self.run_hook(), 1)
        self.assertIn("Invalid game ID", self.menu_log.read_text())
        self.entry.write_text("sample\n")
        self.assertEqual(self.run_hook(), 1)
        self.assertIn(f"Missing {self.install}/launch.sh", self.menu_log.read_text())
        self.assertFalse(self.game_log.exists())


if __name__ == "__main__":
    unittest.main()
