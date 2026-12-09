import hashlib
import http.server
import importlib.util
from pathlib import Path
import re
import tempfile
import threading
import unittest

spec = importlib.util.spec_from_file_location('download_tool', Path(__file__).resolve().parents[1] / 'download-tool.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class ToolDownloadTests(unittest.TestCase):
    def setUp(self):
        self.data = bytes(range(251)) * 17000
        self.ranges = 0
        owner = self
        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                match = re.fullmatch(r'bytes=(\d+)-(\d+)', self.headers.get('Range', ''))
                data = owner.data if self.path != '/corrupt' else b'X' * len(owner.data)
                if match and self.path != '/full':
                    owner.ranges += 1
                    first, last = map(int, match.groups())
                    self.send_response(206)
                    self.send_header('Content-Range', f'bytes {first}-{last}/{len(data)}')
                    data = data[first:last + 1]
                else:
                    self.send_response(200)
                self.send_header('Content-Length', str(len(data)))
                self.end_headers()
                try:
                    self.wfile.write(data)
                except (BrokenPipeError, ConnectionResetError):
                    pass
        self.server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), Handler)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.output = Path(self.directory.name) / 'archive'
        self.url = f'http://127.0.0.1:{self.server.server_port}'

    def test_range_transfer_and_cached_file(self):
        digest = hashlib.sha256(self.data).hexdigest()
        module.download(self.url + '/range', digest, self.output)
        self.assertEqual(self.output.read_bytes(), self.data)
        count = self.ranges
        self.assertGreaterEqual(count, 4)
        module.download(self.url + '/range', digest, self.output)
        self.assertEqual(count, self.ranges)

    def test_non_range_source_fallback_and_sha1(self):
        module.download(self.url + '/full', hashlib.sha1(self.data).hexdigest(), self.output)
        self.assertEqual(self.output.read_bytes(), self.data)

    def test_corruption_does_not_replace_previous_file(self):
        self.output.write_bytes(b'previous')
        with self.assertRaisesRegex(ValueError, 'All download sources'):
            module.download(self.url + '/corrupt', hashlib.sha256(self.data).hexdigest(), self.output)
        self.assertEqual(self.output.read_bytes(), b'previous')

    def test_debian_sources_preserve_exact_package_path(self):
        origin = 'http://deb.debian.org/debian/pool/main/x/x_1%2b2_amd64.deb'
        urls = module.sources(origin)
        self.assertEqual(len(urls), 3)
        self.assertTrue(all(url.endswith('/pool/main/x/x_1%2b2_amd64.deb') for url in urls))


if __name__ == '__main__':
    unittest.main()
