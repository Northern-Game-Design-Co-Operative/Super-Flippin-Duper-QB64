#!/usr/bin/env python3
"""Download a pinned Zig archive in parallel from range-capable community mirrors."""
import concurrent.futures
import hashlib
import os
from pathlib import Path
import re
import sys
import tempfile
import threading
import time
import urllib.request

MIRRORS = [
    'https://zigmirror.com', 'https://pkg.hexops.org/zig',
    'https://ziglang.freetls.fastly.net', 'https://zigmirror.hryx.net/zig',
    'https://zig.linus.dev/zig', 'https://zig.squirl.dev',
    'https://zig.mirror.mschae23.de/zig', 'https://zig.tilok.dev',
    'https://zig-mirror.tsimnet.eu/zig', 'https://pkg.earth/zig',
    'https://fs.liujiacai.net/zigbuilds', 'https://zig.chainsafe.dev',
    'https://zig.savalione.com', 'https://zig.bcr.ist',
    'https://zig.vortan.dev/zig', 'https://pkg.alexrp.com/zig',
]
# Snapshot of https://ziglang.org/download/community-mirrors.txt, 2026-12-02.
# Mirrors supply bytes only; the caller's pinned SHA-256 remains authoritative.

def request(url, start, end, timeout=8):
    return urllib.request.urlopen(urllib.request.Request(url, headers={
        'Range': f'bytes={start}-{end}', 'User-Agent': 'Super-Flippin-Duper-QB64',
        'Accept-Encoding': 'identity',
    }), timeout=timeout)

def content_range(response, start, end, total=None):
    match = re.fullmatch(r'bytes (\d+)-(\d+)/(\d+)', response.headers.get('Content-Range', ''))
    if response.status != 206 or not match:
        raise ValueError('Mirror does not support byte ranges')
    first, last, size = map(int, match.groups())
    if (first, last) != (start, end) or (total is not None and size != total):
        raise ValueError('Inconsistent mirror byte range')
    return size

def probe(url):
    started = time.monotonic()
    try:
        with request(url, 0, 0, timeout=4) as response:
            size = content_range(response, 0, 0)
            if len(response.read(2)) != 1:
                return None
        return (time.monotonic() - started, url, size)
    except Exception:
        return None

def download(origin, expected, destination, mirrors=None, urls=None):
    filename = origin.rsplit('/', 1)[-1]
    urls = urls or [f'{base}/{filename}?source=super-flippin-duper-qb64' for base in (mirrors or MIRRORS)]
    print('Testing tool mirrors in parallel...', flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        candidates = sorted(result for result in pool.map(probe, urls) if result)
    if not candidates:
        raise ValueError('No range-capable mirror responded; use the origin fallback')
    total = candidates[0][2]
    sources = [url for elapsed, url, size in candidates if size == total]
    print(f'Parallel download: {len(sources)} responding source(s), 8 connections, {total} bytes', flush=True)
    for source in sources:
        print('Mirror: ' + source.split('?')[0], flush=True)
    destination = Path(destination)
    destination.parent.mkdir(parents=True, exist_ok=True)
    chunk_size = 2 * 1024 * 1024
    ranges = [(start, min(total - 1, start + chunk_size - 1)) for start in range(0, total, chunk_size)]
    received = [0] * len(ranges)
    lock = threading.Lock()
    last_report = [0.0]
    started = time.monotonic()
    with tempfile.TemporaryDirectory(prefix='zig-parts-', dir=destination.parent) as temporary:
        temporary = Path(temporary)
        def chunk(index):
            first, last = ranges[index]
            for attempt in range(len(sources) + 1):
                source = sources[(index + attempt) % len(sources)]
                path = temporary / str(index)
                received[index] = 0
                try:
                    chunk_started = time.monotonic()
                    with request(source, first, last) as response, path.open('wb') as output:
                        content_range(response, first, last, total)
                        while True:
                            data = response.read(65536)
                            if not data:
                                break
                            if output.tell() + len(data) > last - first + 1:
                                raise ValueError('Oversized mirror chunk')
                            output.write(data)
                            with lock:
                                received[index] += len(data)
                                now = time.monotonic()
                                if now - last_report[0] >= 0.5:
                                    done = sum(received)
                                    print(f'QB64_DOWNLOAD: {min(99, done * 100 // total)} {done} {total}', flush=True)
                                    last_report[0] = now
                            if time.monotonic() - chunk_started > 30:
                                raise TimeoutError('Slow mirror chunk; retrying another source')
                    if path.stat().st_size != last - first + 1:
                        raise ValueError('Incomplete mirror chunk')
                    return path
                except Exception:
                    if attempt == len(sources):
                        raise
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
            parts = list(pool.map(chunk, range(len(ranges))))
        print('QB64_STAGE: Verifying downloaded tools', flush=True)
        assembled = temporary / 'archive'
        digest = hashlib.sha1() if len(expected) == 40 else hashlib.sha256()
        with assembled.open('wb') as output:
            for part in parts:
                with part.open('rb') as input_file:
                    for data in iter(lambda: input_file.read(1024 * 1024), b''):
                        digest.update(data)
                        output.write(data)
        if digest.hexdigest() != expected:
            raise ValueError('Downloaded tool archive failed pinned SHA-256 verification')
        os.replace(assembled, destination)
    print(f'Verified download: {total} bytes in {time.monotonic() - started:.1f}s', flush=True)

if __name__ == '__main__':
    try:
        if len(sys.argv) != 4:
            raise ValueError('Usage: download-zig.py ORIGIN_URL PINNED_SHA256 OUTPUT_FILE')
        download(*sys.argv[1:])
    except Exception as error:
        sys.exit(str(error))
