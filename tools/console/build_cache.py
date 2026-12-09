"""Immutable Linux-native compiler snapshots; ccache owns object invalidation."""
import contextlib
import fcntl
import hashlib
import os
from pathlib import Path
import shutil
import tempfile
import re


def cache_root():
    return Path(os.environ.get('QB64_BUILD_CACHE', str(Path.home() / '.cache/sfd-qb64/build'))).resolve()


@contextlib.contextmanager
def lock(path):
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open('a') as stream:
        fcntl.flock(stream, fcntl.LOCK_EX)
        yield


def compiler_files(root):
    for base in ('internal',):
        for folder, dirs, files in os.walk(root / base):
            dirs[:] = sorted(d for d in dirs if d not in ('c_compiler', 'mingw32', 'mingw64', 'download', '__pycache__')
                             and not (Path(folder) == root / 'internal' and re.fullmatch(r'temp\d*', d)))
            for name in sorted(files):
                path = Path(folder) / name
                if name == 'config.ini':
                    continue
                if path.suffix.lower() in ('.o', '.a', '.so', '.exe', '.dll', '.log'):
                    continue
                if name.startswith('qbx') and name.endswith('.cpp') and name[3:-4].isdigit():
                    continue
                yield path


def snapshot(root, create=True):
    """Hash source content, not mtimes; publish a complete snapshot atomically."""
    digest = hashlib.sha256(b'sfd-snapshot-v2\0')
    entries = []
    for path in compiler_files(root):
        relative = path.relative_to(root)
        content = path.read_bytes()
        if path.suffix.lower() in ('.sh', '.cpp', '.c', '.h', '.txt', '.bas', '.bi', '.bm'):
            content = content.replace(b'\r\n', b'\n')
        digest.update(relative.as_posix().encode() + b'\0' + hashlib.sha256(content).digest())
        entries.append((relative, content))
    identity = digest.hexdigest()
    dest = cache_root() / 'sources' / identity
    if not create:
        return dest, identity
    with lock(dest.with_suffix('.lock')):
        if not (dest / '.complete').is_file() or (dest / '.complete').read_text() != identity:
            if dest.exists():
                shutil.rmtree(dest)
            with tempfile.TemporaryDirectory(dir=dest.parent, prefix='.snapshot-') as temporary:
                staged = Path(temporary) / 'new'
                staged.mkdir()
                # QB64 writes this generated header even in translation-only mode.
                (staged / 'internal/c/parts/core/gl_header_for_parsing/temp').mkdir(parents=True)
                for relative, content in entries:
                    target = staged / relative
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(content)
                    if target.suffix == '.sh':
                        target.chmod(0o755)
                (staged / '.complete').write_text(identity)
                staged.rename(dest)
    return dest, identity


def compiler_environment(stage, compiler, compiler_type='clang', disabled=False):
    env = dict(os.environ)
    env.update(CCACHE_DIR=str(cache_root() / 'objects'), CCACHE_MAXSIZE='4G',
               CCACHE_BASEDIR=str(stage), CCACHE_NOHASHDIR='true',
               CCACHE_COMPILERCHECK='string:' + hashlib.sha256(Path(compiler).resolve().read_bytes()).hexdigest(),
               CCACHE_COMPILERTYPE=compiler_type, CCACHE_STATSLOG=str(stage / 'ccache-stats.log'))
    if disabled:
        env['CCACHE_DISABLE'] = 'true'
        env['ZIG_GLOBAL_CACHE_DIR'] = str(stage / 'zig-cache')
    return env
