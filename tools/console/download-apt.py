#!/usr/bin/env python3
"""Prefetch APT's authenticated package plan with the shared mirror downloader."""
import concurrent.futures
import importlib.util
from pathlib import Path
import shlex
import subprocess
import sys

spec = importlib.util.spec_from_file_location('download_tool', Path(__file__).with_name('download-tool.py'))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def main():
    Path('/var/cache/apt/archives/partial').mkdir(parents=True, exist_ok=True)
    plan = subprocess.check_output(['apt-get', '-o', 'Acquire::ForceHash=sha256', '--print-uris',
        '--download-only', '--yes', '--no-install-recommends', 'install', *sys.argv[1:]], text=True)
    packages = []
    for line in plan.splitlines():
        if not line.startswith("'"):
            continue
        url, filename, size, checksum = shlex.split(line)
        algorithm, digest = checksum.split(':', 1)
        if algorithm.upper() != 'SHA256' or Path(filename).name != filename:
            raise ValueError('APT did not provide a safe filename and SHA-256')
        packages.append((url, digest, Path('/var/cache/apt/archives') / filename))
    print(f'Downloading {len(packages)} Debian packages across mirrors (2 packages, up to 8 segments each).', flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        list(pool.map(lambda args: module.download(*args), packages))


if __name__ == '__main__':
    main()
