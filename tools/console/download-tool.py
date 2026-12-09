#!/usr/bin/env python3
"""Range downloads across known mirrors, with authenticated caller-supplied hashes."""
import hashlib
import importlib.util
import os
from pathlib import Path
import sys
import tempfile
import urllib.request

spec = importlib.util.spec_from_file_location('segmented', Path(__file__).with_name('download-zig.py'))
segmented = importlib.util.module_from_spec(spec)
spec.loader.exec_module(segmented)


def sources(origin):
    urls = [origin]
    if origin.startswith('https://ziglang.org/download/'):
        urls += [f'{base}/{origin.rsplit("/", 1)[-1]}' for base in segmented.MIRRORS]
    if origin.startswith('https://dl.google.com/android/repository/'):
        urls += [origin.replace('https://dl.google.com/', 'https://dl.google.com/dl/')]
    for prefix in ('http://deb.debian.org/debian/', 'https://deb.debian.org/debian/'):
        if origin.startswith(prefix):
            tail = origin[len(prefix):]
            urls = [base + tail for base in ('https://deb.debian.org/debian/', 'https://ftp.debian.org/debian/', 'https://mirror.csclub.uwaterloo.ca/debian/')]
    if origin.startswith('http://deb.debian.org/debian-security/'):
        urls = [origin.replace('http:', 'https:'), origin.replace('http://deb.debian.org/', 'https://security.debian.org/')]
    return list(dict.fromkeys(urls))


def download(origin, expected, destination):
    if len(expected) not in (40, 64) or any(c not in '0123456789abcdef' for c in expected.lower()):
        raise ValueError('A SHA-256 or upstream SHA-1 digest is required')
    destination = Path(destination)
    def verified(path):
        digest = hashlib.sha256() if len(expected) == 64 else hashlib.sha1()
        with path.open('rb') as stream:
            for data in iter(lambda: stream.read(1024 * 1024), b''):
                digest.update(data)
        return digest.hexdigest() == expected.lower()
    if destination.exists() and verified(destination):
        return
    urls = sources(origin)
    try:
        segmented.download(origin, expected, destination, urls=urls)
        return
    except Exception as error:
        print(f'Segmented download unavailable: {error}. Trying verified full transfer.', flush=True)
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=destination.parent) as temporary:
        staged = Path(temporary) / 'archive'
        for url in urls:
            try:
                request = urllib.request.Request(url, headers={'User-Agent': 'Super-Flippin-Duper-QB64'})
                with urllib.request.urlopen(request, timeout=30) as response, staged.open('wb') as output:
                    total = int(response.headers.get('Content-Length', 0))
                    done = 0
                    while data := response.read(1024 * 1024):
                        output.write(data)
                        done += len(data)
                        if total:
                            print(f'QB64_DOWNLOAD: {min(99, done * 100 // total)} {done} {total}', flush=True)
                if not verified(staged):
                    raise ValueError('Checksum mismatch')
                os.replace(staged, destination)
                return
            except Exception as error:
                print(f'Download source failed: {url}: {error}', flush=True)
    raise ValueError('All download sources failed verification or were unavailable')


if __name__ == '__main__':
    try:
        if len(sys.argv) != 4:
            raise ValueError('Usage: download-tool.py URL HASH DESTINATION')
        download(*sys.argv[1:])
    except Exception as error:
        sys.exit(str(error))
