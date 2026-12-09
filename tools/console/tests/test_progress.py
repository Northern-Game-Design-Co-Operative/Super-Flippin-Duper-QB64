import contextlib
import importlib.util
import io
from pathlib import Path
import sys
import tarfile
import tempfile
import unittest
import subprocess
import time
import os
import signal

TOOLS_PROGRESS = Path(__file__).parents[1] / 'build-progress.py'
spec = importlib.util.spec_from_file_location('build_progress', TOOLS_PROGRESS)
progress = importlib.util.module_from_spec(spec)
spec.loader.exec_module(progress)


class ProgressTests(unittest.TestCase):
    def test_native_progress_does_not_reset_during_quiet_compile(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            code = progress.run([sys.executable, '-c', 'import time; print("[3/4] Compiling", flush=True); time.sleep(.12)'],
                                'Native build', 0, 1, 'Compiling', interval=.02)
        self.assertEqual(code, 0)
        after = output.getvalue().split('[3/4] Compiling', 1)[1]
        self.assertNotIn('QB64_PROGRESS: 0% | Native', after)
        self.assertGreater(after.count('75% | Native'), 1)

    @unittest.skipUnless(sys.platform == 'linux', 'Linux process groups')
    def test_cancel_terminates_compiler_children(self):
        with tempfile.TemporaryDirectory() as temporary:
            pidfile = Path(temporary) / 'child.pid'
            child = 'import time; time.sleep(60)'
            command = ('import subprocess,time,pathlib; p=subprocess.Popen([' + repr(sys.executable) + ',"-c",' + repr(child) + ']); '
                       'pathlib.Path(' + repr(str(pidfile)) + ').write_text(str(p.pid)); time.sleep(60)')
            runner = subprocess.Popen([sys.executable, str(TOOLS_PROGRESS), 'run', '--stage', 'test', '--completed', '0',
                                       '--total', '1', '--detail', 'test', '--', sys.executable, '-c', command],
                                      stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                deadline = time.monotonic() + 10
                while not pidfile.exists() and time.monotonic() < deadline:
                    time.sleep(.02)
                self.assertTrue(pidfile.exists())
                runner.terminate()
                self.assertEqual(runner.wait(timeout=10), 143)
                child_pid = int(pidfile.read_text())
                stat = Path(f'/proc/{child_pid}/stat')
                self.assertTrue(not stat.exists() or stat.read_text().split()[2] == 'Z')
            finally:
                if runner.poll() is None:
                    runner.terminate()
                    runner.wait(timeout=10)
    def test_quiet_step_reports_heartbeat_and_completion(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            code = progress.run([sys.executable, '-c', 'import time; time.sleep(.15)'],
                                'Building QB64', 2, 4, 'Core libraries', interval=.02)
        self.assertEqual(code, 0)
        self.assertGreater(output.getvalue().count('50% | Building QB64'), 1)
        self.assertIn('75% | Building QB64', output.getvalue())

    def test_failed_step_never_reports_completion(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            code = progress.run([sys.executable, '-c', 'raise SystemExit(7)'],
                                'Building QB64', 3, 4, 'Compiler')
        self.assertEqual(code, 7)
        self.assertNotIn('100%', output.getvalue())

    def test_unpack_reports_completion_and_preserves_files_and_links(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            archive = root / 'tools.tar.xz'
            target = root / 'extracted'
            target.mkdir()
            with tarfile.open(archive, 'w:xz') as package:
                file = tarfile.TarInfo('compiler')
                file.mode = 0o755
                file.size = 4
                package.addfile(file, io.BytesIO(b'test'))
                link = tarfile.TarInfo('alias')
                link.type = tarfile.SYMTYPE
                link.linkname = 'compiler'
                package.addfile(link)
            output = io.StringIO()
            with contextlib.redirect_stdout(output):
                code = progress.unpack(str(archive), str(target))
            self.assertEqual(code, 0)
            self.assertEqual((target / 'alias').read_bytes(), b'test')
            self.assertTrue((target / 'compiler').stat().st_mode & 0o100)
            self.assertIn('100% | Unpacking tools', output.getvalue())
            self.assertIn('2/2 archive entries', output.getvalue())
            # Listing succeeds, but a missing destination makes extraction fail.
            failed = io.StringIO()
            with contextlib.redirect_stdout(failed):
                code = progress.unpack(str(archive), str(root / 'missing'))
            self.assertNotEqual(code, 0)
            self.assertNotIn('100%', failed.getvalue())


if __name__ == '__main__':
    unittest.main()
