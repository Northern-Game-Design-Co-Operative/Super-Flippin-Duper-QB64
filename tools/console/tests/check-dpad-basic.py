"""Explicit Linux integration check using the existing QB64 compiler and SDL2."""
import importlib.util
import json
import os
from pathlib import Path
import shlex
import subprocess
import tempfile

TOOLS = Path(__file__).resolve().parents[1]
ROOT = TOOLS.parents[1]
spec = importlib.util.spec_from_file_location('dpad_build', TOOLS / 'build-game.py')
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)

with tempfile.TemporaryDirectory(prefix='qb64-dpad-basic-') as directory:
    stage = Path(directory)
    defines = build.generate(ROOT / 'qb64', TOOLS / 'tests/dpad-autofire.bas', stage, 64)
    flags = shlex.split(subprocess.check_output(['pkg-config', '--cflags', '--libs', 'sdl2'], text=True))
    injector = stage / 'inject.so'
    subprocess.run(['gcc', '-shared', '-fPIC', str(TOOLS / 'tests/inject-dpad.c'),
                    *flags, '-ldl', '-o', str(injector)], check=True)
    for mode in ('off', 'taps', 'repeat'):
        profile = stage / 'controls.json'
        profile.write_text(json.dumps(dict(Up='w', DpadAutoFire='off' if mode == 'off' else 'on',
                                          DpadAutoFireMode='repeat' if mode == 'repeat' else 'taps')))
        mapping, keys = build.controller_mapping(profile)
        native = build.cmake(stage, 'sdl-linux', defines, [], keys, mapping)
        run_dir = stage / mode
        run_dir.mkdir()
        subprocess.run(['xvfb-run', '-a', str(native / 'game')], cwd=run_dir,
                       env={**os.environ, 'LD_PRELOAD': str(injector), 'SDL_VIDEODRIVER': 'x11',
                            'LIBGL_ALWAYS_SOFTWARE': '1'}, check=True, timeout=30)
        presses, releases, characters, down_edges, up_edges, held = map(int, (run_dir / 'result.txt').read_text().split())
        assert held == 0, (mode, 'stuck key')
        if mode == 'off':
            assert (presses, releases, characters, down_edges, up_edges) == (1, 1, 1, 1, 1)
        else:
            assert 18 <= presses <= 22 and characters == presses, (mode, presses, characters)
            if mode == 'repeat':
                assert (releases, down_edges, up_edges) == (1, 1, 1), (mode, releases, down_edges, up_edges)
            else:
                # _KEYDOWN is sampled, not queued: scheduler pauses can miss whole
                # taps. Check observable alternation; exact cadence is tested with
                # the deterministic native clock and queued BASIC events above.
                assert releases == presses and down_edges > 1 and up_edges == down_edges, (mode, releases, down_edges, up_edges)
        print(f'PASS {mode}: INKEY$={characters}, _KEYHIT down/up={presses}/{releases}, '
              f'_KEYDOWN edges={down_edges}/{up_edges}, released={held == 0}', flush=True)
