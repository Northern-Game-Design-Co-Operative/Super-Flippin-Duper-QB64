#!/usr/bin/env python3
"""Build a QB64 BASIC program for GameStation Go or iiRcade on a Linux host."""

import argparse
import fcntl
import hashlib
import json
import os
import re
import shlex
import shutil
import subprocess
import tempfile
import zipfile
import sys
import time
from pathlib import Path, PurePosixPath
from xml.sax.saxutils import escape


TOOLS = Path(__file__).resolve().parent
if str(TOOLS) not in sys.path: sys.path.insert(0, str(TOOLS))
import build_cache
import build_resources
ROOT = TOOLS.parents[1]
TEMPLATE_ROOT = None
RUNTIME_ROOT = ROOT / 'internal/c'
BUILD_JOBS = 4
BUILD_ENV = None
WORK = ROOT / ".build" / "console"
BASIC_TOKENS = re.compile(r'"[^"\r\n]*"|\'[^\r\n]*|(?<![\w.])REM(?=[\s:]|$).*|[A-Za-z_]\w*|[^\s]', re.I)
BASIC_INCLUDE = re.compile(r"^'\s*\$INCLUDE\s*:\s*'([^']+)'", re.I)
MIN_ANDROID_API = 23
TARGET_ANDROID_API = 28
ANDROID_ABIS = ("armeabi-v7a", "arm64-v8a")
ANDROID_TARGETS = ("iircade", "chromecast")
OUTPUT_MARKER = ".qb64-build.json"
GO_PACKAGE_FILES = {"assets", "licenses", "launch.sh", "go-menu.sh", "go-display",
                    "install.txt", "elf.txt", "last-run.log", "game-station-go.zip", OUTPUT_MARKER,
                    "artwork", "sfd-artwork.json", "menu images.txt", ".sfd-installed.json"}


def go_game_name_error(name):
    if not name or name != name.strip() or name.endswith("."):
        return "Enter a game name without leading or trailing whitespace or a trailing dot."
    if re.search(r'[<>:"/\\|?*\x00-\x1f\x7f]', name):
        return 'Game names cannot contain < > : " / \\ | ? * or control characters.'
    if len(os.fsencode(name)) > 255:
        return "The game name is too long for a filename."
    device = name.split(".", 1)[0].rstrip(" ").upper()
    if (re.fullmatch(r"CON|CONIN\$|CONOUT\$|PRN|AUX|NUL|(?:COM|LPT)[0-9¹²³]", device)
            or name.lower() in GO_PACKAGE_FILES):
        return f'The game name "{name}" is reserved. Choose a different name.'
    return None


def run(args, **kwargs):
    if BUILD_ENV is not None:
        kwargs.setdefault('env', BUILD_ENV)
    return subprocess.run([str(arg) for arg in args], check=True, **kwargs)


def validate_output(output, source, assets):
    """Only replace dedicated build directories, never source or asset trees."""
    for protected in (ROOT, source, assets):
        if protected and (output == protected or output in protected.parents):
            raise ValueError(f"Output must not contain the project, source or assets: {output}")
    if assets and assets in output.parents:
        raise ValueError("Output must not be inside --assets")
    if output.exists():
        if not output.is_dir():
            raise ValueError(f"Output is not a directory: {output}")
        marker = output / OUTPUT_MARKER
        if any(output.iterdir()) and not marker.is_file():
            raise ValueError(f"Output is not a managed build directory: {output}. "
                             "Choose an empty directory with --output; keep your existing files.")
        if marker.exists():
            metadata = json.loads(marker.read_text())
            if not isinstance(metadata, dict) or metadata.get("builder") != "qb64-console":
                raise ValueError(f"Unrecognized build directory: {output}")


def publish(result, output, args):
    locks = WORK / "output-locks"
    locks.mkdir(parents=True, exist_ok=True)
    identity = hashlib.sha256(os.fsencode(output.resolve())).hexdigest()
    with (locks / f"{identity}.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        publish_locked(result, output, args)


def publish_locked(result, output, args):
    """Stage a complete replacement beside the destination; retain it on failure."""
    validate_output(output, args.source, args.assets)
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".qb64-publish-", dir=output.parent))
    preserve_backup = False
    try:
        staged = temporary / "new"
        previous = temporary / "previous"
        shutil.copytree(result, staged)
        (staged / OUTPUT_MARKER).write_text(json.dumps({
            "builder": "qb64-console", "target": args.target, "source": str(args.source),
        }, indent=2) + "\n")
        try:
            if output.exists():
                output.rename(previous)
            staged.rename(output)
        except BaseException:
            # Cancellation must restore the previous result just like an I/O
            # failure; otherwise cleanup would erase it in the rename gap.
            if previous.exists():
                try:
                    previous.rename(output)
                except BaseException as error:
                    preserve_backup = True
                    raise ValueError(f"Could not restore output. Your previous build is safe at {previous}") from error
            raise
    finally:
        if not preserve_backup:
            shutil.rmtree(temporary)


def generate(qb64, source, stage, bits):
    started = time.monotonic()
    print(f"QB64_STAGE: Translating BASIC ({bits}-bit)", flush=True)
    internal = stage / "internal"
    original = (TEMPLATE_ROOT or qb64.parent) / "internal"

    def ignore(directory, names):
        if Path(directory) == original:
            return [name for name in names if name in ("source", "config.ini")
                    or re.fullmatch(r"temp\d*", name)]
        return ["c_compiler"] if "c_compiler" in names else []

    shutil.copytree(original, internal, ignore=ignore)
    for support in internal.rglob("*"):
        if support.suffix in (".sh", ".bas", ".bi", ".bm"):
            contents = support.read_bytes()
            if b"\r\n" in contents:
                support.write_bytes(contents.replace(b"\r\n", b"\n"))
            if support.suffix == ".sh":
                support.chmod(0o755)
    (internal / "temp").mkdir()
    compiler = stage / "qb64"
    shutil.copy2(qb64, compiler)

    # The generated bootstrap in this upstream revision predates removal of
    # makedat_lnx*.txt. Restore its host objcopy command in this isolated build.
    host_object = run(["objdump", "-f", compiler], text=True, stdout=subprocess.PIPE).stdout
    file_format = re.search(r"\bfile format (\S+)", host_object)
    architecture = re.search(r"\barchitecture: ([\w:-]+),", host_object)
    if not file_format or not architecture:
        raise ValueError("Cannot identify the host compiler's ELF object format")
    host_bits = 64 if "elf64" in file_format[1] else 32
    makedat = internal / "c" / f"makedat_lnx{host_bits}.txt"
    if not makedat.exists() or makedat.stat().st_size == 0:
        makedat.write_text(f"objcopy -Ibinary -O {file_format[1]} -B {architecture[1]}\n")
    run([compiler, "-x", "-m", "-q", "-z", source], cwd=stage,
        env={**(BUILD_ENV or os.environ), "QB64_TARGET_BITS": str(bits)})

    generated = internal / "temp"
    script = generated / "recompile_lnx.sh"
    if not script.is_file():
        raise ValueError("QB64 did not generate a build script. Check the BASIC diagnostics above.")
    command = next((line for line in script.read_text().splitlines() if line.startswith("g++ ")), None)
    if command is None:
        raise ValueError("QB64 output does not contain the expected g++ command")
    defines = re.findall(r"(?:^|\s)-D\s+(DEPENDENCY_\w+)\b", command)
    if not defines:
        raise ValueError("No dependency flags in the QB64 compiler output")
    if "DEPENDENCY_CONSOLE_ONLY" in defines or "DEPENDENCY_GL" in defines:
        raise ValueError("This target supports graphical QB64 games using QB64 drawing commands. "
                         "Desktop OpenGL _GL and $CONSOLE:ONLY are unsupported.")
    libs = [word for word in shlex.split(command) if word.startswith(("-l", "-L"))]
    expected_libraries = {"-l:libz.a", "-lGL", "-lGLU", "-lX11", "-lpthread", "-ldl", "-lrt"}
    if set(libs) - expected_libraries:
        raise ValueError(f"External native libraries require a target-specific build: {libs}")

    data = re.search(r"extern char \*(_binary_\w+_data_bin_start);",
                     (generated / "global.txt").read_text())
    if data:
        symbol = data[1]
        blob = generated / "data.bin"
        (stage / "data.S").write_text(
            f'.section .rodata\n.balign 8\n.global {symbol}\n.hidden {symbol}\n'
            f'{symbol}:\n.incbin "{blob}"\n.section .note.GNU-stack,"",%progbits\n')
    print(f'QB64_TIMING: BASIC translation and staging {time.monotonic() - started:.2f}s', flush=True)
    return ";".join(defines)


def controller_mapping(path=None):
    schema = json.loads((TOOLS / "controller-mapping.json").read_text(encoding="utf-8"))
    mapping = {item["id"]: item["default"] for item in schema["inputs"]}
    mapping.update({item["id"]: item["default"] for item in schema.get("settings", [])})
    mapping.update({item["id"]: item["default"] for item in schema.get("lights", [])})
    mapping.update({item["id"]: item["default"] for item in schema["autoFire"]})
    selected = json.loads(Path(path).read_text(encoding="utf-8-sig")) if path else {}
    if not isinstance(selected, dict):
        raise ValueError("Controller mapping must be a JSON object of buttons and keys")
    keys = {key["id"]: key["sdl"] for key in schema["keys"]}
    specs = schema.get("settings", []) + schema.get("lights", []) + schema["autoFire"]
    settings = {item["id"]: {choice["id"] for choice in item["choices"]}
                for item in specs if "choices" in item}
    integers = {item["id"]: item for item in specs if item.get("type") == "integer"}
    for button, key in selected.items():
        if button not in mapping:
            raise ValueError(f"Unknown controller button: {button}")
        if button in integers:
            item = integers[button]
            if type(key) is not int or not item["min"] <= key <= item["max"]:
                raise ValueError(f"{button} must be an integer from {item['min']} to {item['max']}")
        elif not isinstance(key, str) or key not in settings.get(button, keys):
            raise ValueError(f"Unsupported controller key for {button}: {key}")
        mapping[button] = key
    if mapping["DpadAutoFireMode"] == "taps" and mapping["DpadPressDurationMs"] * mapping["DpadAutoFireRate"] >= 1000:
        raise ValueError("DpadPressDurationMs must be shorter than one firing interval (1000 / DpadAutoFireRate)")
    return mapping, ",".join(keys[mapping[item["id"]]] for item in schema["inputs"])


def pointer_options(mapping):
    schema = json.loads((TOOLS / "controller-mapping.json").read_text(encoding="utf-8"))
    return ",".join(str(next(c["value"] for c in item["choices"] if c["id"] == mapping[item["id"]]))
                    for item in schema["settings"])


def go_light_values(mapping):
    """Resolve per-game overrides without guessing which keys BASIC will read.

    Hardware LED identities follow community SD 2.8.9 bin/manage_leds.sh.
    LED 13 powers the trackball sensor: lighting must not disable enabled input.
    """
    schema = json.loads((TOOLS / "controller-mapping.json").read_text(encoding="utf-8"))
    values = []
    for light in sorted(schema["lights"], key=lambda item: item["led"]):
        enabled = any(mapping.get(control, "none") != "none" for control in light["controls"])
        if light["id"] == "LightTrackball":
            enabled = mapping["TrackballMode"] != "disabled"
        elif light["id"] == "LightSpinner":
            enabled = mapping["GoMode"] == "spinner" and mapping["SpinnerMode"] != "disabled"
            if mapping["SpinnerMode"] == "keys":
                enabled = enabled and any(mapping[key] != "none" for key in ("SpinnerLeft", "SpinnerRight"))
        elif light["id"].startswith("LightKeypad"):
            enabled = enabled and mapping["GoMode"] == "keypad"
        choice = mapping.get(light["id"], "auto")
        if choice != "auto":
            enabled = choice == "on"
        if light["id"] == "LightTrackball" and mapping["TrackballMode"] != "disabled":
            enabled = True
        values.append(255 if enabled else 0)
    return values


def dpad_options(mapping=None):
    mapping = mapping or controller_mapping()[0]
    return ",".join(map(str, [int(mapping["DpadAutoFire"] == "on"),
                              int(mapping["DpadAutoFireMode"] == "repeat"),
                              mapping["DpadAutoFireRate"], mapping["DpadPressDurationMs"],
                              mapping["DpadRepeatDelayMs"]]))


def cmake(stage, name, defines, options, controls=None, profile=None):
    started = time.monotonic()
    build = stage / name
    launchers = []
    if BUILD_ENV is not None:
        launchers = ['-DCMAKE_C_COMPILER_LAUNCHER=ccache', '-DCMAKE_CXX_COMPILER_LAUNCHER=ccache']
    run(["cmake", "-S", TOOLS, "-B", build, "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release",
         *launchers,
         f"-DQB64_RUNTIME={RUNTIME_ROOT}", f"-DQB64_GENERATED={stage}",
         f"-DQB64_DEFINES={defines}", f"-DQB64_CONTROLLER_KEYS={controls or controller_mapping()[1]}",
         f"-DQB64_DPAD_OPTIONS={dpad_options(profile)}", *options])
    print(f'QB64_TIMING: Native configuration {time.monotonic() - started:.2f}s', flush=True)
    compilation_started = time.monotonic()
    targets = ["game", "go-display"] if name == "go" else ["game"]
    detail = "Compiling and linking the game runtime"
    if "DEPENDENCY_AUDIO_OUT" in defines.split(";"):
        detail += "; the audio library can take several minutes"
    run([os.sys.executable, TOOLS / "build-progress.py", "run", "--stage", "Compiling game runtime",
         "--completed", "0", "--total", "1", "--detail", detail, "--",
         "cmake", "--build", build, "--target", *targets, "--parallel", str(BUILD_JOBS)])
    print(f'QB64_TIMING: Native configure, compile and link {time.monotonic() - started:.2f}s', flush=True)
    print(f'QB64_TIMING: Native build wall time {time.monotonic() - compilation_started:.2f}s', flush=True)
    compile_ms = link_ms = 0
    ninja_log = build / '.ninja_log'
    for line in (ninja_log.read_text().splitlines() if ninja_log.is_file() else []):
        fields = line.split('\t')
        if len(fields) != 5 or not fields[0].isdigit() or not fields[1].isdigit():
            continue
        duration = int(fields[1]) - int(fields[0])
        if fields[3].endswith(('.o', '.obj')):
            compile_ms += duration
        elif Path(fields[3]).name in ('game', 'go-display') or re.search(r'\.(?:a|so(?:\.\d+)*)$', fields[3]):
            link_ms += duration
    print(f'QB64_TIMING: Compile commands {compile_ms / 1000:.2f}s; link commands {link_ms / 1000:.2f}s (cumulative across workers)', flush=True)
    if BUILD_ENV and Path(BUILD_ENV['CCACHE_STATSLOG']).is_file():
        run(['ccache', '--show-log-stats'])
    return build


def new_go_wrapper(path, zig, language):
    path.write_text(f'#!/bin/sh\nexec {shlex.quote(str(zig))} {language} '
                    '-target arm-linux-gnueabihf.2.22 -mcpu=cortex_a7 "$@"\n')
    path.chmod(0o755)


def go_sound_files(source, assets):
    project = source.parent
    roots = tuple(dict.fromkeys(path for path in (assets, project, project / "assets") if path))
    sources = [source]
    visited = {source}
    requested = {}
    for basic_file in sources:
        data = basic_file.read_bytes()
        try:
            contents = data.decode("utf-8-sig")
        except UnicodeDecodeError:
            contents = data.decode("cp1252", errors="replace")
        for line in contents.splitlines():
            tokens = BASIC_TOKENS.findall(line)
            for index, token in enumerate(tokens):
                if token.startswith("'"):
                    include = BASIC_INCLUDE.match(token)
                    if include:
                        name = PurePosixPath(include[1].replace("\\", "/"))
                        for folder in (basic_file.parent, project):
                            path = (folder / name).resolve()
                            if path.is_relative_to(project) and path.is_file():
                                if path not in visited:
                                    visited.add(path)
                                    sources.append(path)
                                break
                    break
                command = token.upper()
                if command == "_SNDOPEN" and tokens[index + 1:index + 2] == ["("]:
                    start = index + 2
                elif command == "_SNDPLAYFILE":
                    start = index + 1
                else:
                    continue
                if start >= len(tokens) or not tokens[start].startswith('"'):
                    continue
                end = tokens[start + 1].upper() if start + 1 < len(tokens) else ""
                literal = (end in (")", ",") if command == "_SNDOPEN"
                           else end in ("", ",", ":", "ELSE") or end.startswith("'"))
                if literal:
                    name = tokens[start][1:-1].replace("\\", "/")
                    if name:
                        requested.setdefault(name, basic_file.name)

    found = []
    for name, basic_file in requested.items():
        relative = PurePosixPath(name)
        if relative.is_absolute() or ":" in name or ".." in relative.parts:
            print(f"Sound file needs a path relative to your game folder: {name} ({basic_file})", flush=True)
            continue
        candidates = [(root, root / relative) for root in roots]
        if assets and relative.parts and relative.parts[0].casefold() == assets.name.casefold():
            candidates.append((assets, assets.joinpath(*relative.parts[1:])))
        for root, candidate in candidates:
            path = candidate.resolve()
            if path.is_file() and path.is_relative_to(root.resolve()):
                found.append((relative, path))
                break
        else:
            print(f"Sound file not found: {name} ({basic_file}). "
                  "Put it beside the BASIC program or select its folder under Game files.", flush=True)
    return found


def build_go(stage, defines, args, output, sounds):
    include = stage / "go-headers"
    include.mkdir()
    for name in ("SDL2", "GLES", "KHR", "libdrm"):
        shutil.copytree(Path("/usr/include") / name, include / name)
    if "DEPENDENCY_ZLIB" in defines.split(";"):
        headers = [Path("/usr/include") / name for name in ("zlib.h", "zconf.h")]
        if not all(path.is_file() for path in headers) or not (args.go_libdir / "libz.so").is_file():
            raise ValueError("_DEFLATE/_INFLATE on GameStation Go require zlib1g-dev:armhf. Run build.sh setup.")
        for header in headers:
            shutil.copy2(header, include)
    target_include = args.go_libdir.parent.parent / "include" / args.go_libdir.name / "SDL2"
    shutil.copy2(target_include / "_real_SDL_config.h", include / "SDL2")
    for name, language in (("zig-cc", "cc"), ("zig-cxx", "c++")):
        new_go_wrapper(stage / name, args.zig, language)
    if BUILD_ENV is not None:
        # Target flags live inside the wrapper, outside ccache's visible argv.
        BUILD_ENV['CCACHE_COMPILERCHECK'] += ':' + hashlib.sha256((stage / 'zig-cxx').read_bytes()).hexdigest()
    build = cmake(stage, "go", defines, ["-DCMAKE_SYSTEM_NAME=Linux",
                  "-DCMAKE_SYSTEM_PROCESSOR=armv7", f"-DCMAKE_C_COMPILER={stage / 'zig-cc'}",
                  f"-DCMAKE_CXX_COMPILER={stage / 'zig-cxx'}", f"-DCMAKE_ASM_COMPILER={stage / 'zig-cc'}",
                  "-DQB64_GO=ON", f"-DQB64_GO_POINTER_OPTIONS={pointer_options(args.controls)}",
                  f"-DQB64_GO_HEADERS={include}", f"-DQB64_GO_LIBDIR={args.go_libdir}",
                  f"-DCMAKE_EXE_LINKER_FLAGS=-L{args.go_libdir}"], args.controller_keys, args.controls)
    reports = []
    for executable in ("game", "go-display"):
        elf = run(["readelf", "-h", "-A", "-lW", "-d", "-V", build / executable],
                  text=True, stdout=subprocess.PIPE).stdout
        versions = [tuple(map(int, x.split("."))) for x in re.findall(r"\bGLIBC_(\d+(?:\.\d+)+)\b", elf)]
        if ("ELF32" not in elf or "hard-float ABI" not in elf or "ld-linux-armhf.so.3" not in elf
                or not versions or max(versions) > (2, 22)):
            raise ValueError(f"GameStation Go ABI check failed for {executable}:\n{elf}")
        reports.append(f"{executable}\n{elf}")
    package_go(build, args, output, reports, sounds)


def package_go(build, args, output, reports, sounds=()):
    started = time.monotonic()
    shutil.copy2(build / "game", output / args.name)
    shutil.copy2(build / "go-display", output / "go-display")
    launcher = (TOOLS / "launch-go.sh").read_text(encoding="utf-8")
    launcher = launcher.replace("game_executable=game\n",
                                f"game_executable={shlex.quote(args.name)}\n", 1)
    controls = getattr(args, "controls", None) or controller_mapping()[0]
    mode = "25" if controls["GoMode"] == "spinner" else "21"
    launcher = launcher.replace("go_key_mode=21\n", f"go_key_mode={mode}\n", 1)
    lights = " ".join(map(str, go_light_values(controls)))
    launcher = launcher.replace("go_light_values=automatic\n", f"go_light_values='{lights}'\n", 1)
    print(f"GSG Smart Lights (LEDs 1-23): {lights}", flush=True)
    if controls.get("LightTrackball") == "off" and controls["TrackballMode"] != "disabled":
        print("Trackball light kept on because trackball input is enabled. "
              "Choose Trackball action: Disabled to turn its light off.", flush=True)
    (output / "launch.sh").write_bytes(launcher.encode("utf-8"))
    shutil.copy2(TOOLS / "go-menu.sh", output / "go-menu.sh")
    game_id = re.sub(r"[^a-z0-9_-]+", "-", args.name.lower()).strip("-_")
    if not game_id or go_game_name_error(f"{game_id}.qb64"):
        game_id = "game-" + hashlib.sha256(args.name.encode("utf-8")).hexdigest()[:12]
    menu_file = f"{args.name}.qb64"
    if go_game_name_error(menu_file):
        menu_file = f"{game_id}.qb64"
    (output / menu_file).write_bytes(f"{game_id}\n".encode("ascii"))
    instructions = (TOOLS / "GSG-INSTALL.txt").read_text(encoding="utf-8")
    (output / "INSTALL.txt").write_text(instructions.format(game_id=game_id, menu_file=menu_file),
                                       encoding="utf-8")
    shutil.copytree(ROOT / "licenses", output / "licenses")
    shutil.copy2(ROOT / "LICENSE", output / "licenses" / "SFD-QB64-0BSD.txt")
    (output / "elf.txt").write_text("\n".join(reports))
    if args.assets:
        shutil.copytree(args.assets, output / "assets", dirs_exist_ok=True)
    aliases = []
    for relative, source in sounds:
        destination = output / "assets" / relative
        if destination.is_file():
            continue
        if args.assets and source.is_relative_to(args.assets):
            # The selected tree already supplies this sound at its folder-relative path.
            aliases.extend((relative.as_posix(), source.relative_to(args.assets).as_posix()))
            continue
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, destination)
    if aliases:
        # NUL delimiters preserve names with spaces and avoid line-based escaping.
        with (output / "assets" / ".qb64-sound-paths").open("xb") as table:
            table.write(b"\0".join(os.fsencode(path) for path in aliases) + b"\0")
    print("QB64_STAGE: Packaging GSG ZIP", flush=True)
    files = sorted(path for path in output.rglob("*") if path.is_file())
    asset_files = [path.relative_to(output / "assets") for path in files if output / "assets" in path.parents]
    print(f"Game files included: {len(asset_files)}.", flush=True)
    if sounds:
        paths = ", ".join(relative.as_posix() for relative, _ in sounds[:8])
        more = f" and {len(sounds) - 8} more" if len(sounds) > 8 else ""
        print(f"Sound references packed: {paths}{more}", flush=True)
    with zipfile.ZipFile(output / "game-station-go.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for path in files:
            archive.write(path, path.relative_to(output))
    print(f'QB64_TIMING: GSG packaging {time.monotonic() - started:.2f}s', flush=True)


def check_android_elf(report, abi, name):
    elf_class, machine = ("ELF32", "ARM") if abi == "armeabi-v7a" else ("ELF64", "AArch64")
    if elf_class not in report or not re.search(rf"Machine:\s+{machine}\s*$", report, re.M):
        raise ValueError(f"Unexpected Android ABI in {name} for {abi}")
    loads = [line.split() for line in report.splitlines() if line.lstrip().startswith("LOAD ")]
    if not loads:
        raise ValueError(f"No ELF LOAD segments in {name}")
    if abi == "arm64-v8a" and any(int(fields[-1], 16) < 16384 for fields in loads):
        raise ValueError(f"{name} is not 16 KB aligned; use NDK r27 or newer with flexible page sizes")


def android_manifest(args):
    template = "AndroidManifest-tv.xml.in" if args.target == "chromecast" else "AndroidManifest.xml.in"
    return ((TOOLS / template).read_text()
            .replace("@APPLICATION_ID@", args.app_id)
            .replace("@APPLICATION_NAME@", escape(args.name, {'"': "&quot;"}))
            .replace("@MIN_ANDROID_API@", str(args.android_min_api))
            .replace("@TARGET_ANDROID_API@", str(args.android_target_api)))


def build_android(stage, args, output):
    sdl_java = args.sdl / "android-project" / "app" / "src" / "main" / "java" / "org" / "libsdl"
    tools = args.android_tools
    payload = stage / "apk"
    payload.mkdir()
    reports = []
    for abi in args.android_abis:
        native = stage / abi
        defines = generate(args.qb64, args.source, native, 32 if abi == "armeabi-v7a" else 64)
        build = cmake(native, "build", defines, [
            f"-DCMAKE_TOOLCHAIN_FILE={args.ndk / 'build/cmake/android.toolchain.cmake'}",
            f"-DANDROID_ABI={abi}", f"-DANDROID_PLATFORM=android-{args.android_min_api}",
            "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON",
            "-DANDROID_STL=c++_static", f"-DQB64_SDL_SOURCE={args.sdl}"], args.controller_keys, args.controls)
        lib = payload / "lib" / abi
        lib.mkdir(parents=True)
        shutil.copy2(build / "libmain.so", lib)
        shutil.copy2(build / "sdl/libSDL2.so", lib)
        for library in lib.glob("*.so"):
            report = run(["readelf", "-h", "-lW", library], text=True, stdout=subprocess.PIPE).stdout
            check_android_elf(report, abi, library.name)
            reports.append(f"{abi}/{library.name}\n{report}")
    if args.assets:
        shutil.copytree(args.assets, payload / "assets" / "game")
    notices = payload / "assets" / "qb64-licenses"
    shutil.copytree(ROOT / "licenses", notices)
    shutil.copy2(ROOT / "LICENSE", notices / "SFD-QB64-0BSD.txt")
    shutil.copy2(args.sdl / "LICENSE.txt", notices / "SDL2-LICENSE.txt")

    print("QB64_STAGE: Packaging Android APK", flush=True)
    classes = stage / "classes"
    classes.mkdir()
    run(["javac", "--release", "8", "-encoding", "UTF-8", "-classpath", args.android_jar, "-d", classes,
         *sorted(sdl_java.rglob("*.java")), TOOLS / "GameActivity.java"])
    run([tools / "d8", "--min-api", args.android_min_api, "--lib", args.android_jar,
         "--output", payload, *sorted(classes.rglob("*.class"))])
    manifest = stage / "AndroidManifest.xml"
    manifest.write_text(android_manifest(args))
    unsigned = stage / "unsigned.apk"
    run([tools / "aapt2", "link", "-o", unsigned, "-I", args.android_jar, "--manifest", manifest])
    run(["zip", "-q", "-r", unsigned, "."], cwd=payload)
    # Compressed libraries are extracted by PackageManager. They do not need
    # 16 KB ZIP offsets, but every ARM64 ELF LOAD segment still needs alignment.
    with zipfile.ZipFile(unsigned) as archive:
        if any(info.filename.startswith("lib/") and info.filename.endswith(".so")
               and info.compress_type != zipfile.ZIP_DEFLATED for info in archive.infolist()):
            raise ValueError("Android native libraries must be compressed for extraction")
    aligned = stage / "aligned.apk"
    run([tools / "zipalign", "-f", "4", unsigned, aligned])

    keystore = WORK / "iircade-debug.keystore"
    with keystore.with_suffix(".lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if not keystore.exists():
            with tempfile.TemporaryDirectory(dir=WORK) as temporary:
                key = Path(temporary) / keystore.name
                run(["keytool", "-genkeypair", "-keystore", key, "-storepass", "android",
                     "-keypass", "android", "-alias", "androiddebugkey", "-keyalg", "RSA",
                     "-keysize", "2048", "-validity", "10000", "-dname", "CN=QB64 Android Debug"])
                key.replace(keystore)
    apk = output / "game.apk"
    run([tools / "apksigner", "sign", "--ks", keystore, "--ks-pass", "pass:android",
         "--ks-key-alias", "androiddebugkey", "--out", apk, aligned])
    run([tools / "apksigner", "verify", "--min-sdk-version", args.android_min_api, apk])
    run([tools / "zipalign", "-c", "4", apk])
    (output / "elf.txt").write_text("\n".join(reports))
    (output / "android-build.json").write_text(json.dumps({
        "target": args.target, "application_id": args.app_id,
        "abis": args.android_abis, "min_sdk": args.android_min_api,
        "target_sdk": args.android_target_api, "arm64_elf_alignment": 16384,
        "native_library_packaging": "compressed, extracted at installation",
    }, indent=2) + "\n")


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=("go", "gamestation-go", *ANDROID_TARGETS, "sdl-linux"))
    parser.add_argument("source", type=Path)
    parser.add_argument('--jobs', default=os.environ.get('QB64_JOBS', 'auto'), help='auto or positive compilation worker count')
    parser.add_argument('--no-build-cache', action='store_true', help='Bypass compiled artifact reuse')
    parser.add_argument("--qb64", type=Path, default=ROOT / "qb64")
    parser.add_argument("--output", type=Path, help="Dedicated build folder (replaced on successful rebuild)")
    parser.add_argument("--assets", type=Path, help="Files opened by the game, preserving relative paths")
    parser.add_argument("--controls-file", type=Path, help="JSON controller-button to keyboard-key mapping")
    parser.add_argument("--dependencies-file", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--zig", type=Path, default=shutil.which("zig"))
    parser.add_argument("--go-libdir", type=Path, default="/usr/lib/arm-linux-gnueabihf")
    parser.add_argument("--ndk", type=Path, default=os.environ.get("ANDROID_NDK_HOME"))
    parser.add_argument("--android-tools", type=Path)
    parser.add_argument("--android-jar", type=Path)
    parser.add_argument("--android-abi", dest="android_abis", action="append", choices=ANDROID_ABIS,
                        help="Android ARM ABI; repeat for both (default: both)")
    parser.add_argument("--android-min-api", type=int,
                        help=f"Minimum Android API, at least 21 (default: {MIN_ANDROID_API})")
    parser.add_argument("--android-target-api", type=int,
                        help=f"Android behavior target API (default: {TARGET_ANDROID_API})")
    parser.add_argument("--sdl", type=Path, help="Pinned SDL2 source tree for the Android build")
    parser.add_argument("--app-id", help="Stable Android package ID, e.g. com.example.mygame")
    parser.add_argument("--name", help="GSG executable name or Android launcher display name")
    parser.add_argument("--check", action="store_true", help="Validate inputs and tools without compiling")
    args = parser.parse_args(argv)
    try:
        args.jobs = build_resources.job_option(args.jobs)
    except ValueError as error:
        parser.error(str(error))
    try:
        args.controls, args.controller_keys = controller_mapping(args.controls_file)
    except (OSError, ValueError) as error:
        parser.error(str(error))
    if args.target == "go":
        args.target = "gamestation-go"
    if args.target not in ANDROID_TARGETS and any(value is not None for value in
            (args.android_abis, args.android_min_api, args.android_target_api)):
        parser.error("Android ABI/API options require the iircade or chromecast target")
    args.android_abis = list(dict.fromkeys(args.android_abis or ANDROID_ABIS))
    args.android_min_api = MIN_ANDROID_API if args.android_min_api is None else args.android_min_api
    args.android_target_api = TARGET_ANDROID_API if args.android_target_api is None else args.android_target_api
    if args.android_min_api < 21:
        parser.error("--android-min-api must be at least 21 (Android 5.0)")
    if args.android_target_api < args.android_min_api:
        parser.error("--android-target-api must be at least --android-min-api")
    if args.target == "gamestation-go":
        if args.name is None:
            args.name = args.source.stem if not go_game_name_error(args.source.stem) else "game"
        elif error := go_game_name_error(args.name):
            parser.error(error)
    else:
        args.name = args.name or args.source.stem
    if not args.app_id:
        game_id = re.sub(r"[^a-z0-9_]+", "_", args.source.stem.lower()).strip("_")
        args.app_id = f"com.jdvideogameproductions.qb64.game_{game_id or 'basic'}"
    for name in ("source", "qb64", "assets", "zig", "go_libdir", "ndk", "android_tools", "android_jar", "sdl"):
        value = getattr(args, name)
        if value:
            setattr(args, name, value.resolve())
    if not args.source.is_file():
        parser.error(f"BASIC source file not found: {args.source}")
    if args.assets is None and (args.source.parent / 'assets').is_dir():
        args.assets = (args.source.parent / 'assets').resolve()
    if args.assets and not args.assets.is_dir():
        parser.error("--assets must be a directory")
    if args.assets:
        empty = next((path for path in args.assets.rglob("*")
                      if path.is_dir() and not any(path.iterdir())), None)
        if empty:
            parser.error(f"Empty asset directory cannot be packaged portably: {empty}. "
                         "Remove it from --assets and create writable directories in BASIC.")
    if args.target == "gamestation-go" and not args.zig:
        parser.error("GameStation Go requires Zig 0.15.2 in PATH or --zig")
    if args.target in ANDROID_TARGETS:
        if not all((args.ndk, args.sdl, args.android_tools, args.android_jar)):
            parser.error("Android targets require --ndk, --sdl, --android-tools and --android-jar")
        if not re.fullmatch(r"[A-Za-z][\w]*(?:\.[A-Za-z][\w]*)+", args.app_id, re.ASCII):
            parser.error("--app-id must be an Android package name")
    args.output = (args.output or (WORK / f"{args.source.stem}-{args.target}")).resolve()
    try:
        validate_output(args.output, args.source, args.assets)
    except ValueError as error:
        parser.error(str(error))
    return args


def check_android_versions(args):
    platforms = args.ndk / "meta/platforms.json"
    if platforms.is_file():
        supported = json.loads(platforms.read_text())
        if not supported["min"] <= args.android_min_api <= supported["max"]:
            raise ValueError(f"--android-min-api must be between {supported['min']} and "
                             f"{supported['max']} for this NDK; refusing an implicit API change")
    properties = args.android_jar.parent / "source.properties"
    if properties.is_file():
        match = re.search(r"^AndroidVersion.ApiLevel\s*=\s*(\d+)\s*$", properties.read_text(), re.M)
        if match and args.android_target_api > int(match[1]):
            raise ValueError(f"--android-target-api exceeds the Android SDK JAR's API {match[1]}. "
                             "Select a newer --android-jar or lower the target API.")


def check_tools(args):
    if args.check and args.qb64 == ROOT / 'qb64' and not args.qb64.is_file():
        from build_host import find_verified_host
        args.qb64 = find_verified_host() or args.qb64
    files = {"Linux QB64 compiler (run build.sh first)": args.qb64}
    commands = ["cmake", "ninja", "ccache", "objdump", "readelf"]
    if args.target == "gamestation-go":
        files.update({"--zig": args.zig, "ARM SDL2 library": args.go_libdir / "libSDL2.so",
                      "ARM SDL2 headers": args.go_libdir.parent.parent / "include" /
                      args.go_libdir.name / "SDL2/_real_SDL_config.h"})
        files.update({f"{name} headers": Path("/usr/include") / name / header
                      for name, header in (("SDL2", "SDL.h"), ("GLES", "gl.h"),
                                           ("KHR", "khrplatform.h"), ("libdrm", "drm.h"))})
    elif args.target in ANDROID_TARGETS:
        commands += ["javac", "java", "keytool", "zip"]
        files.update({"--ndk": args.ndk / "build/cmake/android.toolchain.cmake",
                      "--android-jar": args.android_jar,
                      "--sdl": args.sdl / "android-project/app/src/main/java/org/libsdl/app/SDLActivity.java"})
        files.update({f"Android {name}": args.android_tools / name
                      for name in ("d8", "aapt2", "zipalign", "apksigner")})
    missing = [f"{label}: {path}" for label, path in files.items() if not path.is_file()]
    missing += [name for name in commands if not shutil.which(name)]
    executables = [args.qb64]
    if args.target == "gamestation-go":
        executables.append(args.zig)
    elif args.target in ANDROID_TARGETS:
        executables += [args.android_tools / name for name in ("d8", "aapt2", "zipalign", "apksigner")]
    missing += [f"Not executable: {path}" for path in executables
                if path.is_file() and not os.access(path, os.X_OK)]
    if missing:
        raise ValueError("Missing build requirements:\n  " + "\n  ".join(missing) +
                         "\nRun build.sh setup (Windows: .\\build-console.ps1 setup), then retry the wrapper.")
    if args.target in ANDROID_TARGETS:
        check_android_versions(args)


def main():
    global TEMPLATE_ROOT, RUNTIME_ROOT, BUILD_JOBS, BUILD_ENV
    started = time.monotonic()
    args = parse_args()
    sounds = go_sound_files(args.source, args.assets) if args.target == 'gamestation-go' else ()
    for _, sound in sounds:
        validate_output(args.output, sound, None)
    check_tools(args)
    if args.check:
        print(f"Ready to build {args.source.name} for {args.target}")
        return

    TEMPLATE_ROOT, _ = build_cache.snapshot(ROOT)
    RUNTIME_ROOT = TEMPLATE_ROOT / 'internal/c'
    BUILD_JOBS = build_resources.jobs(args.jobs)
    print(f'Compilation workers: {BUILD_JOBS} ({args.jobs}); Release optimization unchanged.', flush=True)
    print(f'QB64_TIMING: Preparation {time.monotonic() - started:.2f}s', flush=True)

    WORK.mkdir(parents=True, exist_ok=True)
    output = args.output
    with tempfile.TemporaryDirectory(prefix="qb64-cross-", dir=build_cache.cache_root()) as isolated:
        stage = Path(isolated)
        compiler = args.zig if args.target == 'gamestation-go' else (args.ndk / 'toolchains/llvm/prebuilt/linux-x86_64/bin/clang' if args.target in ANDROID_TARGETS else Path(shutil.which('g++')))
        BUILD_ENV = build_cache.compiler_environment(stage, compiler, 'gcc' if args.target == 'sdl-linux' else 'clang', args.no_build_cache)
        result = stage / "output"
        result.mkdir()
        if args.target == "gamestation-go":
            defines = generate(args.qb64, args.source, stage, 32)
            build_go(stage, defines, args, result, sounds)
        elif args.target in ANDROID_TARGETS:
            build_android(stage, args, result)
        else:
            defines = generate(args.qb64, args.source, stage, 64 if os.sys.maxsize > 2**32 else 32)
            build = cmake(stage, "sdl-linux", defines, [], args.controller_keys, args.controls)
            shutil.copy2(build / "game", result / "game")
        publication = time.monotonic()
        print("QB64_STAGE: Validating and publishing package", flush=True)
        publish(result, output, args)
        print(f'QB64_TIMING: Publishing {time.monotonic() - publication:.2f}s', flush=True)
    print(f'QB64_TIMING: Total game build {time.monotonic() - started:.2f}s', flush=True)
    print(f"Built {args.target} in {output}")
    artifact = "game.apk" if args.target in ANDROID_TARGETS else {"gamestation-go": "game-station-go.zip", "sdl-linux": "game"}[args.target]
    print(f"Package: {output / artifact}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
