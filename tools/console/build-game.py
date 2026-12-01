#!/usr/bin/env python3
"""Build a QB64 BASIC program for GameStation Go or iiRcade on a Linux host."""

import argparse
import fcntl
import os
import re
import shlex
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path
from xml.sax.saxutils import escape


TOOLS = Path(__file__).resolve().parent
ROOT = TOOLS.parents[1]
WORK = ROOT / ".build" / "console"
MIN_ANDROID_API = 23
ANDROID_ABIS = ("armeabi-v7a", "arm64-v8a")


def run(args, **kwargs):
    return subprocess.run([str(arg) for arg in args], check=True, **kwargs)


def generate(qb64, source, stage, bits):
    internal = stage / "internal"
    original = qb64.parent / "internal"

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
        env={**os.environ, "QB64_TARGET_BITS": str(bits)})

    generated = internal / "temp"
    command = next(line for line in (generated / "recompile_lnx.sh").read_text().splitlines()
                   if line.startswith("g++ "))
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
    return ";".join(defines)


def cmake(stage, name, defines, options):
    build = stage / name
    run(["cmake", "-S", TOOLS, "-B", build, "-G", "Ninja", "-DCMAKE_BUILD_TYPE=Release",
         f"-DQB64_RUNTIME={ROOT / 'internal/c'}", f"-DQB64_GENERATED={stage}",
         f"-DQB64_DEFINES={defines}", *options])
    targets = ["game", "go-display"] if name == "go" else ["game"]
    run(["cmake", "--build", build, "--target", *targets, "--parallel", "4"])
    return build


def new_go_wrapper(path, zig, language):
    path.write_text(f'#!/bin/sh\nexec {shlex.quote(str(zig))} {language} '
                    '-target arm-linux-gnueabihf.2.22 -mcpu=cortex_a7 "$@"\n')
    path.chmod(0o755)


def build_go(stage, defines, args, output):
    include = stage / "go-headers"
    include.mkdir()
    for name in ("SDL2", "GLES", "KHR", "libdrm"):
        shutil.copytree(Path("/usr/include") / name, include / name)
    target_include = args.go_libdir.parents[1] / "include" / args.go_libdir.name / "SDL2"
    shutil.copy2(target_include / "_real_SDL_config.h", include / "SDL2")
    for name, language in (("zig-cc", "cc"), ("zig-cxx", "c++")):
        new_go_wrapper(stage / name, args.zig, language)
    build = cmake(stage, "go", defines, ["-DCMAKE_SYSTEM_NAME=Linux",
                  "-DCMAKE_SYSTEM_PROCESSOR=armv7", f"-DCMAKE_C_COMPILER={stage / 'zig-cc'}",
                  f"-DCMAKE_CXX_COMPILER={stage / 'zig-cxx'}", f"-DCMAKE_ASM_COMPILER={stage / 'zig-cc'}",
                  "-DQB64_GO=ON", f"-DQB64_GO_HEADERS={include}", f"-DQB64_GO_LIBDIR={args.go_libdir}",
                  f"-DCMAKE_EXE_LINKER_FLAGS=-L{args.go_libdir}"])
    reports = []
    for executable in ("game", "go-display"):
        elf = run(["readelf", "-h", "-A", "-lW", "-d", "-V", build / executable],
                  text=True, stdout=subprocess.PIPE).stdout
        versions = [tuple(map(int, x.split("."))) for x in re.findall(r"\bGLIBC_(\d+(?:\.\d+)+)\b", elf)]
        if ("ELF32" not in elf or "hard-float ABI" not in elf or "ld-linux-armhf.so.3" not in elf
                or not versions or max(versions) > (2, 22)):
            raise ValueError(f"GameStation Go ABI check failed for {executable}:\n{elf}")
        reports.append(f"{executable}\n{elf}")
        shutil.copy2(build / executable, output / executable)
    shutil.copy2(TOOLS / "launch-go.sh", output / "launch.sh")
    shutil.copy2(TOOLS / "go-menu.sh", output / "go-menu.sh")
    shutil.copytree(ROOT / "licenses", output / "licenses")
    (output / "elf.txt").write_text("\n".join(reports))
    if args.assets:
        shutil.copytree(args.assets, output / "assets", dirs_exist_ok=True)
    files = sorted(path for path in output.rglob("*") if path.is_file())
    with zipfile.ZipFile(output / "game-station-go.zip", "w", zipfile.ZIP_DEFLATED) as archive:
        for path in files:
            archive.write(path, path.relative_to(output))


def build_android(stage, args, output):
    sdl_java = args.sdl / "android-project" / "app" / "src" / "main" / "java" / "org" / "libsdl"
    tools = args.android_tools
    payload = stage / "apk"
    payload.mkdir()
    for abi in ANDROID_ABIS:
        native = stage / abi
        defines = generate(args.qb64, args.source, native, 32 if abi == "armeabi-v7a" else 64)
        build = cmake(native, "build", defines, [
            f"-DCMAKE_TOOLCHAIN_FILE={args.ndk / 'build/cmake/android.toolchain.cmake'}",
            f"-DANDROID_ABI={abi}", f"-DANDROID_PLATFORM=android-{MIN_ANDROID_API}",
            "-DANDROID_STL=c++_static", f"-DQB64_SDL_SOURCE={args.sdl}"])
        lib = payload / "lib" / abi
        lib.mkdir(parents=True)
        shutil.copy2(build / "libmain.so", lib)
        shutil.copy2(build / "sdl/libSDL2.so", lib)
        for library in lib.glob("*.so"):
            header = run(["readelf", "-h", library], text=True, stdout=subprocess.PIPE).stdout
            elf_class, machine = ("ELF32", "ARM") if abi == "armeabi-v7a" else ("ELF64", "AArch64")
            if elf_class not in header or not re.search(rf"Machine:\s+{machine}\s*$", header, re.M):
                raise ValueError(f"Unexpected Android ABI in {library.name} for {abi}")
    if args.assets:
        shutil.copytree(args.assets, payload / "assets" / "game")
    notices = payload / "assets" / "qb64-licenses"
    shutil.copytree(ROOT / "licenses", notices)
    shutil.copy2(args.sdl / "LICENSE.txt", notices / "SDL2-LICENSE.txt")

    classes = stage / "classes"
    classes.mkdir()
    run(["javac", "--release", "8", "-encoding", "UTF-8", "-classpath", args.android_jar, "-d", classes,
         *sorted(sdl_java.rglob("*.java")), TOOLS / "GameActivity.java"])
    run([tools / "d8", "--min-api", MIN_ANDROID_API, "--lib", args.android_jar,
         "--output", payload, *sorted(classes.rglob("*.class"))])
    manifest = stage / "AndroidManifest.xml"
    manifest.write_text((TOOLS / "AndroidManifest.xml.in").read_text()
                        .replace("@APPLICATION_ID@", args.app_id)
                        .replace("@APPLICATION_NAME@", escape(args.name, {'"': "&quot;"})))
    unsigned = stage / "unsigned.apk"
    run([tools / "aapt2", "link", "-o", unsigned, "-I", args.android_jar, "--manifest", manifest])
    run(["zip", "-q", "-r", unsigned, "."], cwd=payload)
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
    run([tools / "apksigner", "verify", "--min-sdk-version", MIN_ANDROID_API, apk])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=("gamestation-go", "iircade", "sdl-linux"))
    parser.add_argument("source", type=Path)
    parser.add_argument("--qb64", type=Path, default=ROOT / "qb64")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--assets", type=Path)
    parser.add_argument("--zig", type=Path, default=shutil.which("zig"))
    parser.add_argument("--go-libdir", type=Path, default="/usr/lib/arm-linux-gnueabihf")
    parser.add_argument("--ndk", type=Path, default=os.environ.get("ANDROID_NDK_HOME"))
    parser.add_argument("--android-tools", type=Path)
    parser.add_argument("--android-jar", type=Path)
    parser.add_argument("--sdl", type=Path, help="Pinned SDL2 source tree for the Android build")
    parser.add_argument("--app-id")
    parser.add_argument("--name")
    args = parser.parse_args()
    args.name = args.name or args.source.stem
    if not args.app_id:
        game_id = re.sub(r"[^a-z0-9_]+", "_", args.source.stem.lower()).strip("_")
        args.app_id = f"com.jdvideogameproductions.qb64.game_{game_id or 'basic'}"
    for name in ("source", "qb64", "assets", "zig", "go_libdir", "ndk", "android_tools", "android_jar", "sdl"):
        value = getattr(args, name)
        if value:
            setattr(args, name, value.resolve())
    if not args.source.is_file() or not args.qb64.is_file():
        parser.error("A BASIC source file and a Linux QB64 compiler are required")
    if args.assets and not args.assets.is_dir():
        parser.error("--assets must be a directory")
    if args.target == "gamestation-go" and not args.zig:
        parser.error("GameStation Go requires Zig 0.15.2 in PATH or --zig")
    if args.target == "iircade":
        if not all((args.ndk, args.sdl, args.android_tools, args.android_jar)):
            parser.error("iiRcade requires --ndk, --sdl, --android-tools and --android-jar")
        if not re.fullmatch(r"[A-Za-z][\w]*(?:\.[A-Za-z][\w]*)+", args.app_id, re.ASCII):
            parser.error("--app-id must be an Android package name")

    WORK.mkdir(parents=True, exist_ok=True)
    output = (args.output or (WORK / f"{args.source.stem}-{args.target}")).resolve()
    with tempfile.TemporaryDirectory(prefix="qb64-cross-") as isolated:
        stage = Path(isolated)
        result = stage / "output"
        result.mkdir()
        if args.target == "gamestation-go":
            defines = generate(args.qb64, args.source, stage, 32)
            build_go(stage, defines, args, result)
        elif args.target == "iircade":
            build_android(stage, args, result)
        else:
            defines = generate(args.qb64, args.source, stage, 64 if os.sys.maxsize > 2**32 else 32)
            build = cmake(stage, "sdl-linux", defines, [])
            shutil.copy2(build / "game", result / "game")
        shutil.copytree(result, output, dirs_exist_ok=True)
    print(f"Built {args.target} in {output}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        raise SystemExit(str(error)) from error
