"""Controller profiles must be validated before entering the native build."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

TOOLS = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("controls_build", TOOLS / "build-game.py")
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


class ControllerTests(unittest.TestCase):
    def test_dpad_defaults_round_trip_and_build_options(self):
        defaults, keys = build.controller_mapping()
        self.assertEqual(build.dpad_options(defaults), '0,0,20,25,0')
        selected = dict(DpadAutoFire='on', DpadAutoFireRate=60, DpadAutoFireMode='taps',
                        DpadPressDurationMs=16, DpadRepeatDelayMs=350)
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'controls.json'
            path.write_text(json.dumps(selected))
            mapping, selected_keys = build.controller_mapping(path)
            self.assertEqual(selected_keys, keys)
            self.assertEqual(build.pointer_options(mapping), build.pointer_options(defaults))
            for key, value in selected.items():
                self.assertEqual(mapping[key], value)
            for target in ('go', 'build', 'sdl-linux'):
                with mock.patch.object(build, 'run') as run:
                    build.cmake(Path(directory), target, '', [], selected_keys, mapping)
                self.assertIn('-DQB64_DPAD_OPTIONS=1,0,60,16,350', run.call_args_list[0].args[0])
            mapping['DpadAutoFireMode'] = 'repeat'
            self.assertEqual(build.dpad_options(mapping), '1,1,60,16,350')

    def test_dpad_invalid_profiles(self):
        invalid = [
            {'DpadAutoFire': True}, {'DpadAutoFire': 'ON'}, {'DpadAutoFireMode': 'turbo'},
            *({'DpadAutoFireRate': value} for value in (0, 61, '20', 20.0, True, None)),
            *({'DpadPressDurationMs': value} for value in (0, 1000, '25', 25.0, False)),
            *({'DpadRepeatDelayMs': value} for value in (-1, 5001, '0', 0.0, False)),
            {'DpadAutoFireRate': 20, 'DpadPressDurationMs': 50},
        ]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'controls.json'
            for selected in invalid:
                with self.subTest(selected=selected):
                    path.write_text(json.dumps(selected))
                    with self.assertRaises(ValueError):
                        build.controller_mapping(path)
            # Press duration is retained but inactive in key-repeat mode.
            path.write_text(json.dumps(dict(DpadAutoFireMode='repeat', DpadAutoFireRate=60,
                                           DpadPressDurationMs=999, DpadRepeatDelayMs=5000)))
            self.assertEqual(build.controller_mapping(path)[0]['DpadPressDurationMs'], 999)

    def test_defaults_and_safe_catalogue(self):
        mapping, keys = build.controller_mapping()
        self.assertEqual(list(mapping)[:10], ["Left", "Right", "Up", "Down", "A", "B", "X", "Y", "Start", "Back"])
        self.assertEqual(keys.split(',')[:10], "SDLK_LEFT,SDLK_RIGHT,SDLK_UP,SDLK_DOWN,SDLK_SPACE,SDLK_LCTRL,SDLK_x,SDLK_y,SDLK_RETURN,SDLK_ESCAPE".split(','))
        self.assertEqual(len(keys.split(',')), 35)
        self.assertEqual(mapping['Home'], 'exit')
        self.assertEqual(build.pointer_options(mapping), '21,0,0,1,8')
        schema = json.loads((TOOLS / "controller-mapping.json").read_text())
        for key in schema["keys"]:
            self.assertRegex(key["sdl"], r"^(SDLK_[A-Za-z0-9_]+|-?[0-9]+)$")
        self.assertEqual(len({key["id"] for key in schema["keys"]}), len(schema["keys"]))

    def test_partial_profile_and_cmake_receives_selected_keys(self):
        with tempfile.TemporaryDirectory() as directory:
            stage = Path(directory)
            profile = stage / "my controls.json"
            profile.write_text(json.dumps({"Left": "a", "A": "upper_z", "B": "none"}), encoding="utf-8-sig")
            mapping, keys = build.controller_mapping(profile)
            self.assertEqual(mapping["Right"], "right")
            self.assertEqual(keys.split(",")[4:6], ["90", "SDLK_UNKNOWN"])
            with mock.patch.object(build, "run") as run:
                build.cmake(stage, "go", "DEPENDENCY_SCREENIMAGE", [], keys)
            self.assertIn("-DQB64_CONTROLLER_KEYS=" + keys, run.call_args_list[0].args[0])
            self.assertIn('Compiling game runtime', run.call_args_list[1].args[0])
            self.assertIn('--parallel', run.call_args_list[1].args[0])

    def test_invalid_profiles_fail_before_building(self):
        with tempfile.TemporaryDirectory() as directory:
            profile = Path(directory) / "controls.json"
            for content in ([], "wasd", {"InvalidButton": "x"}, {"A": "SDLK_z;bad"}, {"A": 32}, {"A": None}, {"a": "z"}, {"GoMode": "both"}, {"TrackballSensitivity": 2}, {"SpinnerMode": "space"}):
                with self.subTest(content=content):
                    profile.write_text(json.dumps(content))
                    with self.assertRaises(ValueError):
                        build.controller_mapping(profile)

    def test_presets_expand_to_complete_profiles(self):
        schema = json.loads((TOOLS / "controller-mapping.json").read_text())
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "preset.json"
            for preset in schema["presets"]:
                path.write_text(json.dumps(preset["map"]))
                mapping, keys = build.controller_mapping(path)
                self.assertEqual(len(keys.split(",")), 35)
                for button, key in preset["map"].items():
                    self.assertEqual(mapping[button], key)

    def test_full_gsg_profile_and_motion_settings(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'controls.json'
            selected = {f'Keypad{i}': f'upper_{chr(97+i)}' for i in range(10)}
            selected.update(X='mouse_left', Y='mouse_right', L1='f1', R1='f2',
                            L2='f3', R2='f4', Settings='tab', Credit='return',
                            Home='h', KeypadStar='z', KeypadHash='x',
                            GoMode='spinner', TrackballMode='keys', SpinnerMode='mouse_y',
                            TrackballLeft='a', TrackballRight='d', SpinnerSensitivity='16')
            path.write_text(json.dumps(selected))
            mapping, keys = build.controller_mapping(path)
            self.assertEqual(build.pointer_options(mapping), '25,1,3,1,16')
            for key, value in selected.items(): self.assertEqual(mapping[key], value)

    def test_smart_lights_defaults_overrides_and_input_safety(self):
        mapping, keys = build.controller_mapping()
        lights = build.go_light_values(mapping)
        self.assertEqual(len(lights), 23)
        self.assertEqual(lights[:12], [255] * 12)
        self.assertEqual(lights[12:19], [255, 0, 255, 255, 255, 255, 255])
        self.assertEqual(lights[19:], [0] * 4)  # Unassigned shoulders/triggers.
        mapping.update(GoMode='spinner', SpinnerMode='keys', SpinnerLeft='a',
                       TrackballMode='disabled', A='none', LightB='off', LightL1='on')
        lights = build.go_light_values(mapping)
        self.assertEqual(lights[:13], [0] * 13)
        self.assertEqual(lights[13:17], [255, 255, 0, 0])
        self.assertEqual(lights[19], 255)
        mapping.update(LightTrackball='off', TrackballMode='mouse')
        self.assertEqual(build.go_light_values(mapping)[12], 255)
        mapping['TrackballMode'] = 'disabled'
        self.assertEqual(build.go_light_values(mapping)[12], 0)
        mapping.update(LightKeypadStar='on', LightKeypad0='on', LightKeypadHash='on')
        self.assertEqual(build.go_light_values(mapping)[9:12], [255] * 3)

    def test_smart_light_profile_round_trip_and_native_input_unchanged(self):
        defaults, keys = build.controller_mapping()
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'lights.json'
            path.write_text(json.dumps({'LightA': 'off', 'LightR2': 'on'}))
            mapping, selected_keys = build.controller_mapping(path)
            self.assertEqual(selected_keys, keys)
            self.assertEqual(build.pointer_options(mapping), build.pointer_options(defaults))
            self.assertEqual(mapping['LightA'], 'off')
            self.assertEqual(mapping['LightDpad'], 'auto')
            for invalid in ({'LightA': True}, {'LightA': '255'}, {'LightHome': 'on'}):
                path.write_text(json.dumps(invalid))
                with self.assertRaises(ValueError):
                    build.controller_mapping(path)
