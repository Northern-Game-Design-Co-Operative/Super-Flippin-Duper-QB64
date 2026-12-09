"""Resource budgeting and source snapshot correctness, without target tools."""
import importlib.util
import os
from pathlib import Path
import sys
import tempfile
import unittest
import hashlib
import json
import shutil
import subprocess
from unittest import mock

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import build_resources as resources
import build_cache as cache
import build_host as host


class ResourceTests(unittest.TestCase):
    def test_explicit_jobs_and_invalid_values(self):
        self.assertEqual(resources.jobs('1'), 1)
        self.assertEqual(resources.jobs('12'), 12)
        for value in ('0', '-1', '1.5', '', 'many'):
            with self.assertRaises(ValueError):
                resources.job_option(value)

    def budget(self, files):
        def read(path, *args, **kwargs):
            if str(path) in files:
                return files[str(path)]
            raise FileNotFoundError(str(path))
        with mock.patch.object(Path, 'read_text', read), mock.patch.object(os, 'sched_getaffinity', return_value=set(range(16))):
            return resources.auto_jobs()

    def test_memory_reservation_and_cpu_quota(self):
        self.assertEqual(self.budget({'/proc/meminfo': 'MemAvailable: 7340032 kB'}), 3)
        self.assertEqual(self.budget({'/proc/meminfo': 'MemAvailable: 33554432 kB', '/sys/fs/cgroup/cpu.max': '200000 100000'}), 2)
        self.assertEqual(self.budget({'/proc/meminfo': 'MemAvailable: 500 kB'}), 1)
        self.assertEqual(self.budget({}), 2)

    def test_nested_memory_cgroup(self):
        files = {'/proc/meminfo': 'MemAvailable: 33554432 kB', '/proc/self/cgroup': '0::/limited',
                 '/sys/fs/cgroup/limited/memory.max': str(6 * 1024**3),
                 '/sys/fs/cgroup/limited/memory.current': str(1024**3)}
        self.assertEqual(self.budget(files), 2)


class SnapshotTests(unittest.TestCase):
    def test_bundled_host_discovery_rejects_corruption_without_creating_cache(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / 'release'
            (root / 'internal/c').mkdir(parents=True)
            (root / 'internal/c/qbx.cpp').write_text('template')
            bundle = root / 'bundled-tools/qb64-host'
            bundle.mkdir(parents=True)
            binary = bundle / 'qb64'
            binary.write_bytes(b'verified binary')
            cache_path = Path(temporary) / 'empty-cache'
            with mock.patch.dict(os.environ, {'QB64_BUILD_CACHE': str(cache_path)}), mock.patch.object(host, 'ROOT', root):
                _, identity = cache.snapshot(root, create=False)
                manifest = {'identity': host.host_identity(identity), 'sha256': hashlib.sha256(binary.read_bytes()).hexdigest()}
                (bundle / 'manifest.json').write_text(json.dumps(manifest))
                self.assertEqual(host.find_verified_host(), binary)
                self.assertFalse(cache_path.exists())
                binary.write_bytes(b'corrupt binary')
                self.assertIsNone(host.find_verified_host())
                binary.write_bytes(b'verified binary')
                (root / 'internal/c/qbx.cpp').write_text('updated compiler')
                self.assertIsNone(host.find_verified_host())
                self.assertFalse(cache_path.exists())

    @unittest.skipUnless(shutil.which('ccache') and shutil.which('g++'), 'ccache and g++ required')
    def test_real_object_cache_invalidates_headers_and_flags(self):
        with tempfile.TemporaryDirectory() as temporary:
            stage = Path(temporary)
            source = stage / 'main.cpp'
            header = stage / 'value.h'
            source.write_text('#include "value.h"\nint main(){return VALUE+EXTRA;}\n')
            header.write_text('#define VALUE 1\n')
            with mock.patch.dict(os.environ, {'QB64_BUILD_CACHE': str(stage / 'cache')}):
                env = cache.compiler_environment(stage, shutil.which('g++'), 'gcc')
                def build(extra):
                    subprocess.run(['ccache', 'g++', '-c', str(source), '-DEXTRA=' + str(extra), '-o', str(stage / 'main.o')], env=env, check=True)
                    subprocess.run(['g++', str(stage / 'main.o'), '-o', str(stage / 'game')], check=True)
                    return subprocess.run([stage / 'game']).returncode
                self.assertEqual(build(0), 1)
                self.assertEqual(build(0), 1)
                stat = header.stat()
                header.write_text('#define VALUE 3\n')
                os.utime(header, ns=(stat.st_atime_ns, stat.st_mtime_ns))
                self.assertEqual(build(0), 3)
                self.assertEqual(build(2), 5)

    def test_content_invalidation_and_incomplete_recovery(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary) / 'checkout'
            source = root / 'internal/c/libqb.cpp'
            source.parent.mkdir(parents=True)
            source.write_text('before\n')
            with mock.patch.dict(os.environ, {'QB64_BUILD_CACHE': str(Path(temporary) / 'cache')}):
                first, key = cache.snapshot(root)
                self.assertEqual(cache.snapshot(root), (first, key))
                stat = source.stat()
                source.write_text('after!\n')
                os.utime(source, ns=(stat.st_atime_ns, stat.st_mtime_ns))
                second, changed = cache.snapshot(root)
                self.assertNotEqual(key, changed)
                self.assertEqual((first / 'internal/c/libqb.cpp').read_text(), 'before\n')
                (second / '.complete').unlink()
                (second / 'internal/c/libqb.cpp').write_text('interrupted')
                self.assertEqual(cache.snapshot(root), (second, changed))
                self.assertEqual((second / 'internal/c/libqb.cpp').read_text(), 'after!\n')

    def test_generated_and_compiled_files_do_not_invalidate_sources(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / 'internal/c').mkdir(parents=True)
            (root / 'internal/c/qbx.cpp').write_text('template')
            with mock.patch.dict(os.environ, {'QB64_BUILD_CACHE': str(root / 'cache')}):
                before = cache.snapshot(root)
                (root / 'internal/c/qbx2.cpp').write_text('generated')
                (root / 'internal/c/test.o').write_text('object')
                self.assertEqual(cache.snapshot(root), before)


if __name__ == '__main__':
    unittest.main()
