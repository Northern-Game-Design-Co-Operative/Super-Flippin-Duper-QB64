#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
usage() {
    cat <<'EOF'
Build a QB64 game for Atari GameStation Go, iiRcade or Chromecast with Google TV.

  bash tools/console/build.sh setup
  bash tools/console/build.sh doctor [go|iircade|chromecast]
  bash tools/console/build.sh tools [go|iircade|chromecast]
  bash tools/console/build.sh go SOURCE.bas [options]
  bash tools/console/build.sh iircade SOURCE.bas [options]
  bash tools/console/build.sh chromecast SOURCE.bas [options]  (experimental Google TV APK)
  bash tools/console/build.sh analyze-dependencies SOURCE.bas --target go --output dependencies.json

Options:
  --assets DIR    Package the files your game opens at runtime
  --output DIR    Dedicated build folder; replaced on successful rebuild
  --name NAME     GSG executable name or Android launcher display name
  --app-id ID     Stable Android package ID (e.g. com.example.mygame)
  --android-abi ABI       armeabi-v7a or arm64-v8a; repeat for both (default)
  --android-min-api N     Minimum Android API, at least 21 (default: 23)
  --android-target-api N  Android behavior target API (default: 28)
  --jobs auto|N  Compilation workers (default: CPU/memory-aware automatic)
  --no-build-cache  Bypass compiled artifact reuse
  --check         Check inputs and installed tools without building/downloading
  --help          Show this help without changing your computer

Quote paths or names containing spaces. Builds require x86-64 Debian Linux/WSL.
Setup installs system packages; the first build downloads pinned toolchains.
Results: .build/console/<source>-<target>/game-station-go.zip or game.apk
Advanced options: python3 tools/console/build-game.py --help
EOF
}

target=${1:-help}
if [[ $target == analyze-dependencies ]]; then
    shift
    exec python3 "$root/tools/console/dependencies.py" "$@"
fi
case "$target" in
    help|-h|--help) usage; exit 0 ;;
    setup|doctor|tools|go|gamestation-go|iircade|chromecast) ;;
    *) printf 'Unknown command: %s\n\n' "$target" >&2; usage >&2; exit 2 ;;
esac
for argument in "$@"; do
    if [[ $argument == --help || $argument == -h ]]; then usage; exit 0; fi
done
if [[ $(uname -s) != Linux || $(uname -m) != x86_64 ]]; then
    echo 'Console builds require x86-64 Linux (use Debian-based WSL on Windows).' >&2
    exit 1
fi
if [[ $target == setup ]]; then
    setup_target=${2:-all}
    [[ $# -le 2 && $setup_target =~ ^(go|gamestation-go|iircade|chromecast|all)$ ]] || { echo 'Usage: setup [go|iircade|chromecast]' >&2; exit 2; }
    elevated=()
    if (( EUID != 0 )); then elevated=(sudo); fi
    "${elevated[@]}" dpkg --add-architecture armhf
    "${elevated[@]}" apt-get -o Acquire::Retries=3 update
    # APT fetches signed metadata and the minimal Python/TLS bootstrap itself.
    # Remaining .deb payloads use concurrent checksum-verified mirror ranges.
    "${elevated[@]}" apt-get install -y --no-install-recommends python3 ca-certificates
    packages=(
        g++ binutils pkg-config cmake ninja-build ccache python3 curl unzip zip xvfb xauth \
        xz-utils ca-certificates util-linux \
        libgl-dev libglu1-mesa-dev libx11-dev zlib1g-dev)
    if [[ $setup_target != iircade && $setup_target != chromecast ]]; then
        packages+=(libdrm-dev libsdl2-dev:armhf libgles-dev:armhf zlib1g-dev:armhf)
    fi
    if [[ $setup_target == iircade || $setup_target == chromecast || $setup_target == all ]]; then
        packages+=(openjdk-17-jdk-headless)
    fi
    "${elevated[@]}" python3 -u "$root/tools/console/download-apt.py" "${packages[@]}"
    "${elevated[@]}" apt-get --no-download install -y --no-install-recommends "${packages[@]}"
    echo 'Setup complete. Run build.sh doctor, then build.sh go SOURCE.bas or build.sh iircade SOURCE.bas.'
    exit 0
fi

doctor=false
tools_only=false
if [[ $target == tools ]]; then
    tools_only=true
    target=${2:-go}
    case "$target" in go|gamestation-go|iircade|chromecast) ;; *) echo 'Usage: build.sh tools [go|iircade|chromecast]' >&2; exit 2 ;; esac
    [[ $# -le 2 ]] || { echo 'tools takes only a target.' >&2; exit 2; }
fi
if [[ $target == doctor ]]; then
    doctor=true
    target=${2:-all}
    case "$target" in go|gamestation-go|iircade|chromecast|all) ;; *) echo 'Usage: build.sh doctor [go|iircade|chromecast]' >&2; exit 2 ;; esac
    [[ $# -le 2 ]] || { echo 'doctor takes only an optional target.' >&2; exit 2; }
fi
[[ $target != go ]] || target=gamestation-go
if ! "$doctor" && ! "$tools_only"; then
    if [[ ${2:-} == --help || ${2:-} == -h ]]; then usage; exit 0; fi
    if [[ $# -lt 2 || ! -f $2 ]]; then
        echo 'Specify a BASIC source file, for example: build.sh go "My Game.bas"' >&2
        exit 2
    fi
    source_file=$2
    shift 2
fi

missing=0
require_command() {
    if ! command -v "$1" >/dev/null; then printf 'Missing command: %s\n' "$1" >&2; missing=1; fi
}
require_file() {
    if [[ ! -f $1 ]]; then printf 'Missing %s: %s\n' "$2" "$1" >&2; missing=1; fi
}
for tool in python3 g++ gcc ar pkg-config cmake ninja ccache xvfb-run Xvfb xauth objcopy objdump readelf flock \
            curl unzip tar xz sha1sum sha256sum realpath; do require_command "$tool"; done
if command -v pkg-config >/dev/null; then
    for package in gl glu x11; do
        if ! pkg-config --exists "$package"; then echo "Missing host development package: $package" >&2; missing=1; fi
    done
fi
if [[ $target == iircade || $target == chromecast || $target == all ]]; then
    for tool in javac java keytool zip; do require_command "$tool"; done
fi
if [[ $target == gamestation-go || $target == all ]]; then
    require_file /usr/include/SDL2/SDL.h 'SDL2 headers'
    require_file /usr/include/arm-linux-gnueabihf/SDL2/_real_SDL_config.h 'ARM SDL2 headers'
    require_file /usr/include/GLES/gl.h 'GLES headers'
    require_file /usr/include/KHR/khrplatform.h 'KHR headers'
    require_file /usr/include/libdrm/drm.h 'DRM headers'
    require_file /usr/lib/arm-linux-gnueabihf/libSDL2.so 'ARM SDL2 library'
    require_file /usr/include/zlib.h 'zlib headers'
    require_file /usr/include/zconf.h 'zlib configuration header'
    require_file /usr/lib/arm-linux-gnueabihf/libz.so 'ARM zlib library'
fi
if ((missing)); then
    echo "Run: bash \"$root/tools/console/build.sh\" setup" >&2
    exit 1
fi

cache=${QB64_CONSOLE_TOOLCHAINS:-"$root/.build/console/toolchains"}
cache=$(realpath -m -- "$cache")
zig=${QB64_GO_ZIG:-"$cache/zig-x86_64-linux-0.15.2/zig"}
sdl="$cache/SDL-8236e01a9f758d15927624925c6043f84d8a261f"
ndk=${ANDROID_NDK_HOME:-"$cache/android-ndk-r27d"}
android_tools="$cache/android-14"
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-"$HOME/Android/Sdk"}}
android_jar=${QB64_ANDROID_JAR:-"$sdk/platforms/android-34/android.jar"}
if [[ ! -f $android_jar && ! ${QB64_ANDROID_JAR:-} ]]; then
    android_jar="$cache/android-34-ext12/android.jar"
fi

if "$doctor"; then
    echo 'System prerequisites are installed.'
    if [[ ! -x "$root/qb64" ]]; then echo 'The Linux QB64 compiler will be built on the first build.'; fi
    if [[ $target == gamestation-go || $target == all ]]; then
        if [[ -x $zig ]]; then echo "GSG compiler: $zig";
        elif [[ ${QB64_GO_ZIG:-} ]]; then echo "QB64_GO_ZIG is not executable: $zig" >&2; exit 1;
        elif [[ -f "$root/bundled-tools/zig-x86_64-linux-0.15.2.tar.xz" ]]; then echo 'GSG: included Zig tools will unpack locally on first use.';
        else echo 'GSG: pinned Zig will download on the first build.'; fi
    fi
    if [[ $target == iircade || $target == chromecast || $target == all ]]; then
        for entry in "$sdl/CMakeLists.txt" "$ndk/build/cmake/android.toolchain.cmake" \
                     "$android_tools/aapt2" "$android_jar"; do
            if [[ ! -f $entry ]]; then echo "Android toolchain not cached: $entry"; fi
        done
        if [[ ${ANDROID_NDK_HOME:-} && ! -f "$ndk/build/cmake/android.toolchain.cmake" ]]; then
            echo 'Fix ANDROID_NDK_HOME or unset it to use the automatic download.' >&2; exit 1
        fi
        if [[ ${QB64_ANDROID_JAR:-} && ! -f $android_jar ]]; then
            echo 'Fix QB64_ANDROID_JAR or unset it to use the automatic download.' >&2; exit 1
        fi
        echo 'Android toolchain locations checked; any missing defaults download on the first build.'
    fi
    echo 'Doctor finished. No packages were installed or downloaded.'
    exit 0
fi

if ! "$tools_only"; then
if [[ $target == gamestation-go ]]; then
    target_args=(--zig "$zig")
else
    target_args=(--ndk "$ndk" --sdl "$sdl" --android-tools "$android_tools" --android-jar "$android_jar")
fi
# Share the builder's parser before downloads or compiler work. NUL separators
# preserve spaces and quotes in paths without evaluating shell text.
mapfile -d '' -t settings < <(python3 - "$root/tools/console/build-game.py" \
    "$target" "$source_file" "${target_args[@]}" "$@" <<'PY'
import runpy
import sys
try:
    builder = sys.argv[1]
    arguments = sys.argv[2:]
    sys.argv[0] = 'build.sh'
    module = runpy.run_path(builder)
    args = module["parse_args"](arguments)
    for key in ('qb64', 'zig', 'ndk', 'sdl', 'android_tools', 'android_jar', 'check', 'jobs', 'no_build_cache'):
        sys.stdout.write(str(getattr(args, key) or '') + '\0')
except (SystemExit, OSError, ValueError) as error:
    print(str(error), file=sys.stderr)
    sys.stdout.write('__INVALID__\0')
PY
)
if [[ ${#settings[@]} != 9 ]]; then exit 2; fi
compiler=${settings[0]}
zig=${settings[1]}
ndk=${settings[2]}
sdl=${settings[3]}
android_tools=${settings[4]}
android_jar=${settings[5]}
export QB64_JOBS=${settings[7]}
export QB64_NO_BUILD_CACHE=0
[[ ${settings[8]} != True ]] || export QB64_NO_BUILD_CACHE=1
if [[ ${settings[6]} == True ]]; then
    exec python3 "$root/tools/console/build-game.py" "$target" "$source_file" "${target_args[@]}" "$@" --qb64 "$compiler"
fi

# A misspelled explicit override should fail before fetching other toolchains.
if [[ $compiler != "$(realpath -m -- "$root/qb64")" && ! -x $compiler ]]; then
    echo "Linux QB64 compiler is not executable: $compiler" >&2; exit 1
fi
if [[ $target == gamestation-go ]]; then
    if [[ $zig != "$(realpath -m -- "$cache/zig-x86_64-linux-0.15.2/zig")" && ! -x $zig ]]; then
        echo "Zig is not executable: $zig" >&2; exit 1
    fi
else
    for pair in ndk sdl android_tools android_jar; do
        case "$pair" in
            ndk) selected="$ndk/build/cmake/android.toolchain.cmake"; expected="$cache/android-ndk-r27d/build/cmake/android.toolchain.cmake" ;;
            sdl) selected="$sdl/CMakeLists.txt"; expected="$cache/SDL-8236e01a9f758d15927624925c6043f84d8a261f/CMakeLists.txt" ;;
            android_tools) selected="$android_tools/aapt2"; expected="$cache/android-14/aapt2" ;;
            android_jar) selected=$android_jar; expected="$cache/android-34-ext12/android.jar" ;;
        esac
        if [[ $selected != "$(realpath -m -- "$expected")" ]]; then require_file "$selected" "$pair override"; fi
    done
    (( missing == 0 )) || exit 1
fi

fi # Input/parser checks are for game builds, not standalone tool preparation.
mkdir -p "$cache"
exec 9>"$cache/provision.lock"
flock 9
fetch_tool() {
    local folder=$1 url=$2 checksum=$3 format=$4 temporary
    [[ -d "$cache/$folder" ]] && return 0
    local bundled="$root/bundled-tools/$folder.tar.xz"
    temporary=$(mktemp -d "$cache/download.XXXXXX")
    (
        trap 'rm -rf -- "$temporary"' EXIT
        if [[ -f $bundled ]]; then
            printf 'Preparing bundled %s...\n' "$folder"
            [[ -f "$bundled.sha256" ]] || { echo 'Bundled tool checksum is missing.' >&2; exit 1; }
            (cd "$root/bundled-tools" && sha256sum --check --status "$folder.tar.xz.sha256")
            printf '%s  %s\n' "$checksum" "$bundled" | sha256sum --check --status
            python3 -u "$root/tools/console/build-progress.py" unpack "$bundled" "$temporary"
        else
        printf 'Downloading %s...\n' "$folder"
        python3 -u "$root/tools/console/download-tool.py" "$url" "$checksum" "$temporary/archive"
        if [[ ${#checksum} == 40 ]]; then
            printf '%s  %s\n' "$checksum" "$temporary/archive" | sha1sum --check --status
        else
            printf '%s  %s\n' "$checksum" "$temporary/archive" | sha256sum --check --status
        fi
        if [[ $format == zip ]]; then
            python3 -u "$root/tools/console/build-progress.py" run --stage 'Unpacking tools (first use)' \
                --completed 0 --total 1 --detail "$folder" -- unzip -q "$temporary/archive" -d "$temporary"
        else python3 -u "$root/tools/console/build-progress.py" unpack "$temporary/archive" "$temporary"; fi
        fi
        mv -- "$temporary/$folder" "$cache/$folder"
    )
}
if [[ $target == gamestation-go ]]; then
    if [[ $zig == "$cache/zig-x86_64-linux-0.15.2/zig" && ! -x $zig ]]; then
        fetch_tool zig-x86_64-linux-0.15.2 \
            https://ziglang.org/download/0.15.2/zig-x86_64-linux-0.15.2.tar.xz \
            02aa270f183da276e5b5920b1dac44a63f1a49e55050ebde3aecc9eb82f93239 tar
    fi
else
    if [[ $sdl == "$cache/SDL-8236e01a9f758d15927624925c6043f84d8a261f" ]]; then
        fetch_tool "${sdl##*/}" https://codeload.github.com/libsdl-org/SDL/tar.gz/8236e01a9f758d15927624925c6043f84d8a261f \
            365a4c7cebc3ab5bf134c32314d08acbbde8c39f0c6b8533d855eefc1cd484b7 tar
    fi
    if [[ $ndk == "$cache/android-ndk-r27d" ]]; then
        fetch_tool android-ndk-r27d https://dl.google.com/android/repository/android-ndk-r27d-linux.zip \
            601246087a682d1944e1e16dd85bc6e49560fe8b6d61255be2829178c8ed15d9 zip
    fi
    if [[ $android_tools == "$cache/android-14" ]]; then
        fetch_tool android-14 https://dl.google.com/android/repository/build-tools_r34-linux.zip \
            e858c4b60069d0431051b225d384413b1643e1289b00a4825aed347f25bd510f zip
    fi
    if [[ $android_jar == "$cache/android-34-ext12/android.jar" ]]; then
        fetch_tool android-34-ext12 https://dl.google.com/android/repository/platform-34-ext12_r01.zip \
            ba80ccbcc29b29f25ac926a08c0b2777f0bce842 zip
    fi
fi
flock -u 9
exec 9>&-

if "$tools_only"; then
    if [[ $target == gamestation-go ]]; then
        [[ -x $zig ]] || { echo "GSG compiler is not executable: $zig" >&2; exit 1; }
    else
        require_file "$ndk/build/cmake/android.toolchain.cmake" 'Android NDK'
        require_file "$sdl/CMakeLists.txt" 'SDL source'
        require_file "$android_tools/aapt2" 'Android build tools'
        require_file "$android_jar" 'Android platform JAR'
        (( missing == 0 )) || exit 1
    fi
    echo 'Build tools are ready. No game was compiled.'
    exit 0
fi

if [[ $compiler == "$(realpath -m -- "$root/qb64")" ]]; then
    host_path=$(mktemp)
    trap 'rm -f -- "$host_path"' EXIT
    bash "$root/tools/console/build-host.sh" --if-needed --path-file "$host_path"
    compiler=$(cat "$host_path")
    rm -f -- "$host_path"
    trap - EXIT
fi
echo "Building $source_file for $target..."
exec xvfb-run -a python3 -u "$root/tools/console/build-game.py" \
    "$target" "$source_file" "${target_args[@]}" "$@" --qb64 "$compiler"
