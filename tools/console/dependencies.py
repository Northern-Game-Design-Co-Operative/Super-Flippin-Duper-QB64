"""Bounded, advisory BASIC dependency scanner. Never executes BASIC.

The scanners share fixtures with dependency-analysis.cs.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

VERSION = 1
GENERATED = {'sprites.bmp', 'music.wav', 'laser.wav', 'burst.wav', 'shield.wav'}


def generated_demo(source):
    return Path(source).resolve() == Path(__file__).resolve().parent / 'demos/wav-raiders/wav-raiders.bas'
TOKEN = re.compile(r'"(?:[^"\r\n]|"")*"|\bREM\b[^\r\n]*|\'[^\r\n]*|[A-Za-z_][\w$%&!#]*|\d+|[^\s]', re.I)
CALLS = {'_SNDOPEN': 'sound', '_SNDPLAYFILE': 'sound', '_LOADIMAGE': 'image', '_LOADFONT': 'font',
         'BLOAD': 'data', '_FILEEXISTS': 'probe', '_DIREXISTS': 'probe', 'KILL': 'write',
         'MKDIR': 'write', 'RMDIR': 'write', 'BSAVE': 'write', 'CHDIR': 'directory'}


def digest(value):
    return hashlib.sha256(value.encode('utf-8')).hexdigest()


def host_path(value, base):
    # WSL can inspect a Windows include path for diagnostic purposes.
    if re.match(r'^[A-Za-z]:[\\/]', value) and Path('/mnt').is_dir():
        return case_path(Path('/mnt') / value[0].lower() / value[3:].replace('\\', '/'))
    p = Path(value.replace('\\', '/'))
    return (p if p.is_absolute() else base / p).resolve()


def case_path(path):
    """Find the actual spelling of Windows paths without guessing ambiguous names."""
    path=Path(path).absolute()
    current=Path(path.anchor)
    for part in path.parts[1:]:
        if not current.is_dir(): return path
        matches=[p for p in current.iterdir() if p.name.lower()==part.lower()]
        if len(matches)>1: raise ValueError('Ambiguous filename case: '+str(current/part))
        if not matches: return path
        current=matches[0]
    return current


def tokens(text):
    result = []
    for m in TOKEN.finditer(text):
        if m[0].startswith("'") or m[0].upper() == 'REM' or m[0].upper().startswith('REM '):
            break
        result.append((m[0], m.start(), m.end()))
    return result


def expression(ts, constants):
    """Only immutable string constants and concatenations; variables stay dynamic."""
    values = []; length=0
    for i, t in enumerate(ts):
        s = t[0]
        if i % 2:
            if s != '+': return None
        elif s.startswith('"'):
            values.append(s[1:-1].replace('""', '"'))
        elif s.upper() in constants:
            values.append(constants[s.upper()])
        else: return None
        if not i % 2:
            length+=len(values[-1])
            if length>65536: raise ValueError('Dependency constant expression exceeds 64 KiB limit.')
    return ''.join(values) if ts and len(ts) % 2 else None


def condition(text, target):
    text = text.strip().upper().replace(' THEN', '')
    m = re.fullmatch(r'(NOT\s+)?(LINUX|WIN|WINDOWS|MAC|MACOSX|32BIT|64BIT)(?:\s*=\s*(TRUE|FALSE|0|1|-1))?', text)
    if not m: return None
    name = m[2]
    if name in ('32BIT', '64BIT') and target != 'go': return None
    value = name == 'LINUX' or (name == '32BIT' and target == 'go')
    if m[3] in ('FALSE', '0'): value = not value
    if m[1]: value = not value
    return value


def scan(source, target='go'):
    source = Path(source).resolve()
    target = 'go' if target == 'gamestation-go' else target
    rows, errors, files, semantic = [], [], {}, []
    constants, counts, active = {}, {}, set()
    total = [0, 0]

    def add(key, path, line, kind, ts, value, start, end, possible=False):
        expr = ' '.join(t[0] for t in ts)
        identity = key + '\t' + kind + '\t' + expr
        counts[identity] = counts.get(identity, 0) + 1
        rid = digest(identity + '\t' + str(counts[identity]))
        row = dict(id=rid, file=key, line=line, kind=kind, expression=expr, expected=value,
                   possible=possible, host=str(path), start=start, end=end)
        expanded=[constants.get(t[0].upper(),t[0][1:-1] if t[0].startswith('"') else '') for t in ts]
        row['nonportable']=value is None and any(re.match(r'^(?:[A-Za-z]:|[/\\]|\.\.[/\\])',v) for v in expanded)
        rows.append(row)
        return row

    def walk(path, key, depth, inherited_unknown=False):
        if path in active: raise ValueError('Dependency include cycle: ' + str(path))
        if key in files:
            if files[key]['path']!=path: raise ValueError('Conflicting paths for repeated include: '+key)
            return
        if depth > 32 or len(files) >= 128: raise ValueError('Dependency include depth/file limit exceeded.')
        data = path.read_bytes()
        total[0] += len(data)
        if len(data) > 2*1024*1024 or total[0] > 8*1024*1024: raise ValueError('Dependency source size limit exceeded.')
        try: content = data.decode('utf-8-sig'); encoding = 'utf-8-sig' if data.startswith(b'\xef\xbb\xbf') else 'utf-8'
        except UnicodeDecodeError: content = data.decode('cp1252'); encoding = 'cp1252'
        files[key] = dict(path=path, text=content, encoding=encoding)
        active.add(path)
        branches, enabled, offset, pending = [], True, 0, []
        for number, line in enumerate(content.splitlines(keepends=True), 1):
            origin = offset; offset += len(line)
            directive = re.match(r'^\s*\$(IF|ELSEIF|ELSE|END[ -]+IF)\b(.*)', line, re.I)
            if directive:
                kind = directive[1].upper(); v = condition(directive[2], target)
                if kind == 'IF':
                    branches.append([enabled, v is None, v is True]); enabled = enabled and v is not False
                elif not branches: errors.append('Unbalanced conditional in ' + key)
                elif kind.startswith('END'): enabled = branches.pop()[0]
                else:
                    b = branches[-1]; v = True if kind == 'ELSE' else v
                    b[1] |= v is None
                    enabled = b[0] and (b[1] or not b[2]) and v is not False
                    b[2] |= v is True
                continue
            if not enabled: continue
            possible = inherited_unknown or any(b[1] for b in branches)
            inc = re.match(r'''^\s*(?:'\s*|REM\s+)?\$INCLUDE\s*:\s*(['"])(.*?)\1''', line, re.I)
            if inc:
                name = inc[2]; ts = [('"'+name+'"', 0, 0)]
                row = add(key,path,number,'include',ts,name,origin+inc.start(2),origin+inc.end(2),possible)
                candidate = host_path(name, path.parent)
                row['include_source'] = str(candidate)
                if candidate.is_file(): walk(candidate, key + '/' + name.replace('\\','/'), depth+1, possible)
                else: errors.append(f'Missing include at {key}:{number}: {name}')
                continue
            if re.match(r"^\s*(?:'\s*|REM\s+)?\$INCLUDE\b",line,re.I):
                errors.append('Unresolved include in ' + key); continue
            ts = [(t, origin+s, origin+e) for t,s,e in tokens(line)]
            if pending: ts = pending + ts
            if ts and ts[-1][0] == '_': pending = ts[:-1]; continue
            pending = []
            if not ts: continue
            semantic.append(key+'\t'+' '.join(t[0] for t in ts))
            total[1] += len(ts)
            if total[1] > 1000000: raise ValueError('Dependency token limit exceeded.')
            if ts[0][0].upper() == 'CONST':
                if len(ts)>3 and ts[2][0]=='=':
                    value=expression(ts[3:],constants)
                    if value is not None and not possible: constants[ts[1][0].upper()]=value
            for i,t in enumerate(ts):
                command=t[0].upper()
                if command.startswith('"'): continue
                kind=CALLS.get(command)
                if command == 'OPEN': kind='data'
                if not kind: continue
                j=i+1
                if j<len(ts) and ts[j][0]=='(': j+=1
                start=j; nesting=0
                while j<len(ts):
                    word=ts[j][0].upper()
                    if nesting==0 and word in (',',')',':','FOR','AS','ELSE','THEN'): break
                    if word=='(': nesting+=1
                    if word==')': nesting-=1
                    j+=1
                args=ts[start:j]
                if not args: continue
                if command=='OPEN':
                    if j<len(ts) and ts[j][0]==',':
                        mode=expression(args,constants)
                        comma=next((k for k in range(j+1,len(ts)) if ts[k][0]==','),None)
                        if comma is None: errors.append('Unresolved legacy OPEN in '+key); continue
                        start=comma+1;j=start
                        while j<len(ts) and ts[j][0].upper() not in (',',':','ELSE'): j+=1
                        args=ts[start:j]
                        if not args: errors.append('Unresolved legacy OPEN in '+key); continue
                        kind='write' if mode and mode.upper() in ('O','A') else ('data' if mode and mode.upper()=='I' else 'readwrite')
                    else:
                        tail=[x[0].upper() for x in ts[j:j+5]]
                        if 'OUTPUT' in tail or 'APPEND' in tail: kind='write'
                        elif 'INPUT' not in tail: kind='readwrite'
                value=expression(args,constants)
                add(key,path,number,kind,args,value,args[0][1],args[-1][2],possible)
        if branches or pending: errors.append('Unfinished conditional/continuation in ' + key)
        active.remove(path)
    try: walk(source,'main',0)
    except (OSError,ValueError,UnicodeError) as exc: errors.append(str(exc))
    # Fingerprints allow comparison with the Windows scanner.
    fingerprint=digest(target+'\n'+'\n'.join(r['id']+'\t'+(r['expected'] or '') for r in rows))
    if any(r['expected'] is None and r['kind'] not in ('write','probe') for r in rows):
        fingerprint=digest(fingerprint+'\ndynamic\n'+'\n'.join(semantic))
    return dict(version=VERSION,target=target,source=str(source),fingerprint=fingerprint,rows=rows,errors=errors,files=files)


def diagnose(source, target='go', assets=None):
    report = scan(source, target)
    project = Path(report['source']).parent
    nearby = project / 'assets'
    assets = Path(assets).resolve() if assets else (nearby if nearby.is_dir() else None)
    roots = tuple(dict.fromkeys(root for root in (assets, project, nearby) if root))
    generated = generated_demo(source) and assets is None
    written = {row['expected'].casefold() for row in report['rows']
               if row['kind'] == 'write' and row['expected']}
    findings = []
    for row in report['rows']:
        kind = row['kind']
        name = (row['expected'] or '').replace('\\', '/')
        path, status, warning = '', 'Found', ''
        if kind == 'include':
            path = row.get('include_source', '')
            if not path or not Path(path).is_file():
                warning = 'Missing BASIC include'
        elif kind == 'directory':
            warning = 'CHDIR can change where the game looks for files'
        elif row['nonportable'] or re.search(r'(^/|[:*?"<>|]|(^|/)\.\.(/|$))', name):
            warning = 'Use a game-relative path on the console'
        elif kind == 'write':
            status = 'Game output'
        elif kind == 'probe':
            status = 'Existence check'
        elif not name:
            warning = 'Filename is determined at runtime. Check the game files folder.'
        elif generated and name in GENERATED:
            status = 'Generated at build time'
        else:
            candidates = [root / name for root in roots]
            parts = name.split('/')
            if assets and len(parts) > 1 and parts[0].casefold() == assets.name.casefold():
                candidates.append(assets.joinpath(*parts[1:]))
            for candidate in candidates:
                if candidate.is_file():
                    path = str(candidate)
                    break
            if not path:
                if name.casefold() in written:
                    status = 'May be created by the game'
                else:
                    warning = 'File not found in the project or game files folder'
            elif not (report['target'] == 'go' and kind == 'sound' and row['expression'].startswith('"')
                      and row['expression'].count('"') == 2) and (not assets or not Path(path).is_relative_to(assets)):
                warning = 'File is outside the selected game files folder and may be absent from the package'
        finding = {key: row[key] for key in ('file', 'line', 'kind', 'expression', 'expected', 'possible')}
        findings.append(dict(finding, path=path, status='Check file' if warning else status, warning=warning))
    return dict(source=report['source'], target=report['target'], findings=findings, scan_warnings=report['errors'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('--target', default='go', choices=['go', 'gamestation-go', 'iircade', 'chromecast', 'sdl-linux'])
    parser.add_argument('--assets', type=Path)
    parser.add_argument('--output', type=Path, help='Export the dependency diagnostics as JSON')
    parser.add_argument('--dependencies-file', type=Path, help=argparse.SUPPRESS)
    args = parser.parse_args()
    if not args.source.is_file():
        parser.error(f'BASIC source file not found: {args.source}')
    report = diagnose(args.source, args.target, args.assets)
    if args.output:
        if args.output.suffix.lower() != '.json':
            parser.error('Choose a .json filename for the dependency report.')
        args.output.write_text(json.dumps(report, indent=2) + '\n', encoding='utf-8')
        print(f'Dependency diagnostics exported: {args.output}')
    for finding in report['findings']:
        if finding['warning']:
            print(f"WARNING {finding['file']}:{finding['line']} {finding['expression']} - {finding['warning']}")
    for warning in report['scan_warnings']:
        print(f'WARNING {warning}')


if __name__ == '__main__':
    main()
