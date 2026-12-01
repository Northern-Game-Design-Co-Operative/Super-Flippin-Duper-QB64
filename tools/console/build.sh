#!/usr/bin/env bash
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
target=${1:-}
if [[ $target == setup ]]; then
    elevated=()
    if (( EUID != 0 )); then elevated=(sudo); fi
    "${elevated[@]}" dpkg --add-architecture armhf
    "${elevated[@]}" apt-get update
    "${elevated[@]}" apt-get install -y --no-install-recommends \
        g++ binutils pkg-config cmake ninja-build python3 curl unzip zip xvfb xauth \
        libgl-dev libglu1-mesa-dev libx11-dev zlib1g-dev libdrm-dev libsdl2-dev:armhf \
        libgles-dev:armhf openjdk-17-jdk-headless
    exit
fi

case "$target" in
    go) target=gamestation-go ;;
    gamestation-go|iircade) ;;
    *) printf 'Usage: %s go|iircade SOURCE.bas [build options]\n' "$0" >&2; exit 2 ;;
esac
if [[ $# -lt 2 || ! -f $2 ]]; then
    echo 'Specify a BASIC source file.' >&2
    exit 2
fi
source_file=$2
shift 2

for tool in python3 cmake ninja xvfb-run objdump readelf flock; do
    if ! command -v "$tool" >/dev/null; then
        printf 'Missing %s. Run %s setup on Debian or WSL first.\n' "$tool" "$0" >&2
        exit 1
    fi
done

cache=${QB64_CONSOLE_TOOLCHAINS:-"$root/.build/console/toolchains"}
mkdir -p "$cache"
cache=$(cd -- "$cache" && pwd)
exec 9>"$cache/provision.lock"
flock 9

fetch_tool() {
    local folder=$1 url=$2 checksum=$3 format=$4 temporary
    [[ -d "$cache/$folder" ]] && return 0
    temporary=$(mktemp -d "$cache/download.XXXXXX")
    (
        trap 'rm -rf -- "$temporary"' EXIT
        curl --fail --location --retry 2 --output "$temporary/archive" "$url"
        if [[ ${#checksum} == 40 ]]; then
            printf '%s  %s\n' "$checksum" "$temporary/archive" | sha1sum --check --status
        else
            printf '%s  %s\n' "$checksum" "$temporary/archive" | sha256sum --check --status
        fi
        if [[ $format == zip ]]; then
            unzip -q "$temporary/archive" -d "$temporary"
        else
            tar -xf "$temporary/archive" -C "$temporary"
        fi
        mv -- "$temporary/$folder" "$cache/$folder"
    )
}

if [[ ! -x "$root/qb64" || "$root/internal/source/main.txt" -nt "$root/qb64" ]]; then
    bash "$root/tools/console/build-host.sh"
fi

if [[ $target == gamestation-go ]]; then
    zig=${QB64_GO_ZIG:-"$cache/zig-x86_64-linux-0.15.2/zig"}
    if [[ ! -x $zig && ! ${QB64_GO_ZIG:-} ]]; then
        fetch_tool zig-x86_64-linux-0.15.2 \
            https://ziglang.org/download/0.15.2/zig-x86_64-linux-0.15.2.tar.xz \
            02aa270f183da276e5b5920b1dac44a63f1a49e55050ebde3aecc9eb82f93239 tar
    fi
    target_args=(--zig "$zig")
else
    sdl="$cache/SDL-8236e01a9f758d15927624925c6043f84d8a261f"
    fetch_tool "${sdl##*/}" https://codeload.github.com/libsdl-org/SDL/tar.gz/8236e01a9f758d15927624925c6043f84d8a261f \
        365a4c7cebc3ab5bf134c32314d08acbbde8c39f0c6b8533d855eefc1cd484b7 tar
    ndk=${ANDROID_NDK_HOME:-"$cache/android-ndk-r27d"}
    if [[ ! -d $ndk && ! ${ANDROID_NDK_HOME:-} ]]; then
        fetch_tool android-ndk-r27d https://dl.google.com/android/repository/android-ndk-r27d-linux.zip \
            601246087a682d1944e1e16dd85bc6e49560fe8b6d61255be2829178c8ed15d9 zip
    fi
    tools="$cache/android-14"
    fetch_tool android-14 https://dl.google.com/android/repository/build-tools_r34-linux.zip \
        e858c4b60069d0431051b225d384413b1643e1289b00a4825aed347f25bd510f zip
    sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-"$HOME/Android/Sdk"}}
    android_jar=${QB64_ANDROID_JAR:-"$sdk/platforms/android-34/android.jar"}
    if [[ ! -f $android_jar && ! ${QB64_ANDROID_JAR:-} ]]; then
        fetch_tool android-34-ext12 https://dl.google.com/android/repository/platform-34-ext12_r01.zip \
            ba80ccbcc29b29f25ac926a08c0b2777f0bce842 zip
        android_jar="$cache/android-34-ext12/android.jar"
    fi
    target_args=(--ndk "$ndk" --sdl "$sdl" --android-tools "$tools" --android-jar "$android_jar")
fi

flock -u 9
exec 9>&-
exec xvfb-run -a python3 "$root/tools/console/build-game.py" \
    "$target" "$source_file" "${target_args[@]}" "$@"
