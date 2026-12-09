import hashlib
import http.server
import importlib.util
from pathlib import Path
import re
import tempfile
import threading
import unittest

spec = importlib.util.spec_from_file_location('download_zig', Path(__file__).resolve().parents[1] / 'download-zig.py')
download = importlib.util.module_from_spec(spec)
spec.loader.exec_module(download)

class DownloadTests(unittest.TestCase):
    def setUp(self):
        self.data = bytes(range(256)) * 12288  # Multiple chunks; deterministic fixture.
        self.corrupt = False
        self.bad_range = False
        owner = self
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args): pass
            def do_GET(self):
                match = re.fullmatch(r'bytes=(\d+)-(\d+)', self.headers.get('Range', ''))
                if not match:
                    self.send_error(400)
                    return
                first, last = map(int, match.groups())
                self.send_response(206)
                self.send_header('Content-Range', f'bytes {first + int(owner.bad_range)}-{last}/{len(owner.data)}')
                self.end_headers()
                data = owner.data[first:last + 1]
                if owner.corrupt and first > 0: data = b'X' * len(data)
                self.wfile.write(data)
        self.server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.output = Path(self.directory.name) / 'archive'
        self.mirrors = [f'http://127.0.0.1:{self.server.server_port}']

    def run_download(self):
        download.download('https://example.invalid/zig.tar.xz', hashlib.sha256(self.data).hexdigest(), self.output, self.mirrors)

    def test_parallel_ranges_and_digest(self):
        self.run_download()
        self.assertEqual(self.output.read_bytes(), self.data)

    def test_corrupt_mirror_cannot_replace_previous_download(self):
        self.corrupt = True
        self.output.write_bytes(b'previous')
        with self.assertRaisesRegex(ValueError, 'SHA-256'):
            self.run_download()
        self.assertEqual(self.output.read_bytes(), b'previous')

    def test_inconsistent_range_is_rejected(self):
        self.bad_range = True
        with self.assertRaisesRegex(ValueError, 'No range-capable'):
            self.run_download()
        self.assertFalse(self.output.exists())

if __name__ == '__main__': unittest.main()
