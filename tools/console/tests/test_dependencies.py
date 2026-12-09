"""Advisory dependency diagnostics for shared Windows/Linux BASIC fixtures."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))
import dependencies as diagnostics


class Dependencies(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.source = self.root / 'game.bas'

    def diagnose(self, code, target='go'):
        self.source.write_text(code)
        report = diagnostics.diagnose(self.source, target)
        self.assertEqual(self.source.read_text(), code)
        return report

    def test_shared_windows_contract(self):
        windows = TOOLS.parents[1] / '.build/dependency-tests/windows-reports.json'
        if not windows.exists():
            self.skipTest('Run test-dependencies.ps1 first for cross-platform conformance.')
        expected = json.loads(windows.read_text())
        fixtures = json.loads((TOOLS / 'tests/dependency-fixtures.json').read_text())
        for fixture in fixtures:
            folder = self.root / fixture['name']
            folder.mkdir()
            for name, content in fixture.get('files', {}).items():
                (folder / name).write_text(content)
            source = folder / 'game.bas'
            source.write_text(fixture['source'])
            for target in ('go', 'iircade', 'chromecast'):
                with self.subTest(fixture=fixture['name'], target=target):
                    report = diagnostics.scan(source, target)
                    want = expected[fixture['name'] + '-' + target]
                    self.assertEqual(report['fingerprint'], want['fingerprint'])
                    self.assertEqual(bool(report['errors']), bool(want['errors']))
                    self.assertEqual(len(report['rows']), len(want['rows']))
                    for row, reference in zip(report['rows'], want['rows']):
                        for key in ('id', 'file', 'line', 'kind', 'expression', 'expected', 'possible', 'nonportable'):
                            self.assertEqual(row[key], reference[key], key)

    def test_windows_diagnostic_statuses_match(self):
        folder = TOOLS.parents[1] / '.build/dependency-tests'
        windows = folder / 'windows-diagnostics.json'
        if not windows.exists():
            self.skipTest('Run test-dependencies.ps1 first for diagnostic conformance.')
        expected = json.loads(windows.read_text())
        actual = diagnostics.diagnose(folder / 'diagnostics/game.bas')
        self.assertEqual(len(actual['findings']), len(expected['findings']))
        for row, reference in zip(actual['findings'], expected['findings']):
            for key in ('kind', 'status', 'warning', 'line', 'expected'):
                self.assertEqual(row[key], reference[key], key)

    def test_missing_file_is_reported_after_deletion(self):
        asset = self.root / 'intro.wav'
        asset.write_bytes(b'music')
        code = '_SNDPLAYFILE "intro.wav"\n'
        self.assertEqual(self.diagnose(code)['findings'][0]['path'], str(asset))
        asset.unlink()
        finding = self.diagnose(code)['findings'][0]
        self.assertIn('File not found', finding['warning'])

    def test_windows_absolute_and_dynamic_paths_are_identified(self):
        report = self.diagnose('CONST music$ = "C:\\Music\\"\n'
                               '_SNDPLAYFILE music$ + track$\n'
                               '_SNDPLAYFILE "music/" + track$\n'
                               'a& = _SNDOPEN("C:\\Music\\intro.wav")\n')
        warnings = [row['warning'] for row in report['findings']]
        self.assertIn('game-relative', warnings[0])
        self.assertIn('determined at runtime', warnings[1])
        self.assertIn('game-relative', warnings[2])

    def test_nested_include_and_missing_include(self):
        include = self.root / 'effects.bi'
        include.write_text("' $INCLUDE: 'missing.bi'\n_SNDPLAYFILE \"intro.wav\"\n")
        report = self.diagnose("' $INCLUDE: 'effects.bi'\n")
        self.assertEqual([row['kind'] for row in report['findings']], ['include', 'include', 'sound'])
        self.assertIn('missing.bi', report['scan_warnings'][0])
        self.assertEqual(report['findings'][0]['path'], str(include))
        self.assertEqual(report['findings'][1]['status'], 'Check file')

    def test_game_outputs_and_probes(self):
        report = self.diagnose('OPEN "score.dat" FOR OUTPUT AS #1\n'
                               'OPEN "score.dat" FOR INPUT AS #2\n'
                               'a = _FILEEXISTS("optional.txt")\n')
        self.assertEqual([row['status'] for row in report['findings']],
                         ['Game output', 'May be created by the game', 'Existence check'])
        self.assertFalse(any(row['warning'] for row in report['findings']))

    def test_generated_and_packaged_assets(self):
        raiders = diagnostics.diagnose(TOOLS / 'demos/wav-raiders/wav-raiders.bas')
        generated = {row['expected'] for row in raiders['findings'] if row['status'] == 'Generated at build time'}
        self.assertEqual(generated, diagnostics.GENERATED)
        (self.root / 'picture.png').write_bytes(b'picture')
        code = 'a& = _LOADIMAGE("picture.png")\n'
        self.assertIn('outside the selected', self.diagnose(code, 'iircade')['findings'][0]['warning'])
        assets = self.root / 'assets'
        assets.mkdir()
        (self.root / 'picture.png').rename(assets / 'picture.png')
        self.assertFalse(self.diagnose(code, 'iircade')['findings'][0]['warning'])

    def test_scanner_stops_on_overlarge_constant(self):
        code = 'CONST a0$ = "x"\n' + ''.join(f'CONST a{i}$ = a{i-1}$ + a{i-1}$\n' for i in range(1, 20))
        self.assertIn('64 KiB', self.diagnose(code)['scan_warnings'][0])

    def test_cli_warns_and_exports_without_writing_a_profile(self):
        self.source.write_text('_SNDPLAYFILE "missing.wav"\n')
        output = self.root / 'diagnostics.json'
        result = subprocess.run([sys.executable, TOOLS / 'dependencies.py', self.source, '--output', output],
                                capture_output=True, text=True, check=True)
        self.assertIn('WARNING', result.stdout)
        report = json.loads(output.read_text())
        self.assertEqual(report['findings'][0]['expected'], 'missing.wav')
        self.assertEqual(set(report), {'source', 'target', 'findings', 'scan_warnings'})
