#!/usr/bin/env python3
"""Build/run imported games on Linux SDL, or run packaged GSG games with QEMU.

Each run uses fresh assets, a timeout and a game-owned success marker; the
scripted game checks cover gameplay, not physical controls or hardware timing.
"""
import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[3]
DEMOS = ROOT / 'tools/console/demos'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--go-packages', type=Path, help='Directory of NAME.zip GSG packages; skips native builds')
    parser.add_argument('--only', choices=['snake', 'nishikihebi', 'box-zombies', 'galactic-defender', 'lineup-minesweeper', 'desert-rally'])
    args = parser.parse_args()
    entries = json.loads((DEMOS / 'imported-games.json').read_text())
    spec = importlib.util.spec_from_file_location('build_game', ROOT / 'tools/console/build-game.py')
    build = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(build)
    results = []
    work = ROOT / '.build/imported-games'
    work.mkdir(parents=True, exist_ok=True)
    for game in entries:
        if args.only and args.only != game['id']:
            continue
        slug = game['id']
        original = DEMOS / game['upstream']
        assert hashlib.sha256(original.read_bytes()).hexdigest() == game['upstream_sha256'], slug + ' upstream changed'
        license = DEMOS / slug / 'assets/LICENSE'
        assert hashlib.sha256(license.read_bytes()).hexdigest() == game['license_sha256'], slug + ' license changed'
        for asset, digest in game.get('asset_sha256', {}).items():
            assert hashlib.sha256((DEMOS / slug / 'assets' / asset).read_bytes()).hexdigest() == digest, slug + ' asset changed: ' + asset
        with tempfile.TemporaryDirectory(prefix='qb64-' + slug + '-') as folder:
            stage = Path(folder)
            runtime = stage / 'runtime'
            runtime.mkdir()
            if args.go_packages:
                import zipfile
                with zipfile.ZipFile(args.go_packages / (slug + '.zip')) as package:
                    package.extractall(stage / 'package')
                # The app's GSG package puts the executable and assets at root.
                package_root = stage / 'package'
                candidates = list(package_root.rglob('launch.sh'))
                assert len(candidates) == 1, 'Missing or ambiguous game launcher'
                package_root = candidates[0].parent
                executable = package_root / slug
                executable.chmod(0o755)
                shutil.copytree(package_root / 'assets', runtime, dirs_exist_ok=True)
                command = ['qemu-arm', '-L', '/', str(executable), '--qa']
            else:
                generated = stage / 'generated'
                defines = build.generate(ROOT / 'qb64', DEMOS / game['source'], generated, 64)
                native = build.cmake(generated, 'native', defines, [])
                shutil.copytree(DEMOS / slug / 'assets', runtime, dirs_exist_ok=True)
                command = [str(native / 'game'), '--qa']
            marker = runtime / game['marker']
            marker.unlink(missing_ok=True)
            # A null ALSA device allows BEEP without requiring speakers.
            alsa = stage / 'alsa.conf'
            alsa.write_text('pcm.!default { type null }\n')
            # Turn QB64's graphical runtime error dialog into a failing log.
            dialog = stage / 'xmessage'
            dialog.write_text('#!/bin/sh\nprintf "QB64_RUNTIME_ERROR: %s\\n" "$@" >&2\n')
            dialog.chmod(0o755)
            result = subprocess.run(['xvfb-run', '-a', 'timeout', '--kill-after=3', '45', *command],
                cwd=runtime, env={**os.environ, 'SDL_VIDEODRIVER': 'x11',
                'LIBGL_ALWAYS_SOFTWARE': '1', 'ALSA_CONFIG_PATH': str(alsa),
                'PATH': str(stage) + os.pathsep + os.environ['PATH']},
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            (work / (slug + ('-go' if args.go_packages else '-native') + '.log')).write_text(result.stdout)
            assert result.returncode == 0, f'{slug}: exit {result.returncode}\n{result.stdout}'
            assert 'QB64_RUNTIME_ERROR:' not in result.stdout, f'{slug}: runtime error\n{result.stdout}'
            assert marker.is_file(), f'{slug}: missing gameplay completion marker\n{result.stdout}'
            evidence = marker.read_text().strip()
            assert 'frames=' in evidence, f'{slug}: invalid marker'
            if slug == 'snake':
                assert (runtime / 'data.txt').is_file(), 'Snake did not save scores'
            results.append(dict(game=slug, mode='GSG ARM/QEMU' if args.go_packages else 'native SDL', result=evidence))
            print(slug + ': ' + evidence, flush=True)
    report = work / ('go-results.json' if args.go_packages else 'native-results.json')
    report.write_text(json.dumps(results, indent=2) + '\n')
    print('Passed imported game suite: ' + str(report))


if __name__ == '__main__':
    main()
