#!/usr/bin/env python3
"""Build or verify a cached, parallel Linux QB64 bootstrap."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import tempfile
import time

from build_cache import cache_root, lock, snapshot
from build_resources import jobs

ROOT = Path(__file__).resolve().parents[2]


def host_identity(source_hash):
    return hashlib.sha256((source_hash + Path(__file__).read_text()).encode()).hexdigest()


def find_verified_host():
    """Read-only discovery for --check, including freshly extracted releases."""
    _, source_hash = snapshot(ROOT, create=False)
    identity = host_identity(source_hash)
    for directory, name in [(cache_root() / 'hosts' / identity, 'complete.json'),
                            (ROOT / 'bundled-tools/qb64-host', 'manifest.json')]:
        try:
            metadata = json.loads((directory / name).read_text())
            binary = directory / 'qb64'
            if metadata['identity'] == identity and metadata['sha256'] == hashlib.sha256(binary.read_bytes()).hexdigest():
                return binary
        except (OSError, ValueError, KeyError):
            pass
    return None


def run(command, **kwargs):
    return subprocess.run(list(map(str, command)), check=True, **kwargs)


def smoke(binary, tree):
    with tempfile.TemporaryDirectory(dir=cache_root(), prefix='host-check-') as temporary:
        stage = Path(temporary)
        shutil.copytree(tree / 'internal', stage / 'internal')
        (stage / 'internal/temp').mkdir(exist_ok=True)
        shutil.copy2(binary, stage / 'qb64')
        (stage / 'qb64').chmod(0o755)
        source = stage / 'smoke.bas'
        source.write_text('PRINT "compiler check"\nSYSTEM\n')
        run(['xvfb-run', '-a', stage / 'qb64', '-x', '-m', '-q', '-z', source], cwd=stage,
            stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=60)
        if not (stage / 'internal/temp/recompile_lnx.sh').is_file():
            raise ValueError('Bundled compiler failed translation verification')


def build(force=False):
    start = time.monotonic()
    tree, source_hash = snapshot(ROOT)
    identity = host_identity(source_hash)
    destination = cache_root() / 'hosts' / identity
    binary = destination / 'qb64'
    disabled = os.environ.get('QB64_NO_BUILD_CACHE') == '1'
    with lock(destination.with_suffix('.lock')):
        if not force and not disabled and binary.is_file() and (destination / 'complete.json').is_file():
            try:
                metadata = json.loads((destination / 'complete.json').read_text())
                if metadata.get('identity') == identity and metadata.get('sha256') == hashlib.sha256(binary.read_bytes()).hexdigest():
                    print('Using the cached QB64 compiler; first-build setup skipped.', flush=True)
                    return binary
            except (OSError, ValueError):
                pass
        destination.mkdir(parents=True, exist_ok=True)
        bundle = ROOT / 'bundled-tools/qb64-host'
        with tempfile.TemporaryDirectory(dir=destination, prefix='building-') as temporary:
            stage = Path(temporary)
            output = stage / 'qb64'
            bundled = False
            if not disabled and not force and (bundle / 'manifest.json').is_file():
                try:
                    metadata = json.loads((bundle / 'manifest.json').read_text())
                    candidate = bundle / 'qb64'
                    if metadata['identity'] != identity or metadata['sha256'] != hashlib.sha256(candidate.read_bytes()).hexdigest():
                        raise ValueError('source or checksum mismatch')
                    smoke(candidate, tree)
                    shutil.copy2(candidate, output)
                    output.chmod(0o755)
                    bundled = True
                    print('Verified bundled QB64 compiler; source bootstrap skipped.', flush=True)
                except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
                    print(f'Bundled QB64 unavailable ({error}); building from source.', flush=True)
            if not bundled:
                shutil.copytree(tree / 'internal', stage / 'internal')
                shutil.copytree(stage / 'internal/source', stage / 'internal/temp', dirs_exist_ok=True)
                sources = stage / 'internal/c'
                count = jobs(os.environ.get('QB64_JOBS', 'auto'))
                print(f'QB64_STAGE: Building host compiler ({count} workers)', flush=True)
                def quoted(path):
                    return shlex.quote(str(path)).replace('$', '$$')
                def escaped(path):
                    return str(path).replace('$', '$$').replace(' ', '$ ').replace(':', '$:')
                lines = ['rule compile', '  command = $compiler -w $flags -MMD -MF $out.d -c $in -o $out',
                         '  depfile = $out.d', '  deps = gcc', 'rule link',
                         '  command = g++ -no-pie $in -lGL -lGLU -lX11 -lpthread -ldl -lrt -o $out']
                inputs = [('qbx.cpp', 'g++', '-DFREEGLUT_STATIC'),
                          ('libqb.cpp', 'g++', '-DFREEGLUT_STATIC -DDEPENDENCY_LOADFONT'),
                          ('parts/video/font/ttf/src/freetypeamalgam.c', 'g++', '')]
                inputs += [(str(p.relative_to(sources)), 'gcc', '-O2') for p in sorted((sources / 'parts/core/src').glob('freeglut_*.c'))]
                objects = []
                for index, (relative, compiler, flags) in enumerate(inputs):
                    obj = f'host-{index}.o'
                    objects.append(obj)
                    lines += [f'build {obj}: compile {escaped(sources / relative)}', f'  compiler = {compiler}', f'  flags = {flags}']
                lines += [f'build qb64: link {" ".join(objects)}', 'default qb64']
                (stage / 'build.ninja').write_text('\n'.join(lines) + '\n')
                run(['python3', ROOT / 'tools/console/build-progress.py', 'run', '--stage', 'Building QB64 (first build)',
                     '--completed', '0', '--total', '1', '--detail', f'{count} compilation workers', '--',
                     'ninja', '-C', stage, '-j', str(count)])
                smoke(output, tree)
            metadata = {'identity': identity, 'source': source_hash, 'platform': 'Debian 12 x86_64',
                        'sha256': hashlib.sha256(output.read_bytes()).hexdigest()}
            (stage / 'complete.json').write_text(json.dumps(metadata, indent=2) + '\n')
            output.replace(binary)
            (stage / 'complete.json').replace(destination / 'complete.json')
    print(f'QB64_TIMING: Host compiler {time.monotonic() - start:.2f}s', flush=True)
    return binary


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--if-needed', action='store_true')
    parser.add_argument('--bundle', type=Path)
    parser.add_argument('--path-file', type=Path)
    args = parser.parse_args()
    binary = build(force=not args.if_needed)
    # Preserve build-host.sh's existing ./qb64 interface for developer scripts.
    # The build itself uses the verified native-cache path, so concurrent game
    # translation never depends on this compatibility copy being replaced.
    with tempfile.NamedTemporaryFile(dir=ROOT, prefix='.qb64-host-', delete=False) as stream:
        compatibility_copy = Path(stream.name)
    try:
        shutil.copy2(binary, compatibility_copy)
        compatibility_copy.chmod(0o755)
        compatibility_copy.replace(ROOT / 'qb64')
    finally:
        compatibility_copy.unlink(missing_ok=True)
    if args.path_file:
        args.path_file.write_text(str(binary))
    if args.bundle:
        args.bundle.mkdir(parents=True, exist_ok=True)
        shutil.copy2(binary, args.bundle / 'qb64')
        shutil.copy2(binary.parent / 'complete.json', args.bundle / 'manifest.json')
