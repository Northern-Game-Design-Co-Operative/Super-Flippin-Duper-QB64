#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
name=zig-x86_64-linux-0.15.2
cache=${QB64_CONSOLE_TOOLCHAINS:-"$root/.build/console/toolchains"}
checksum=02aa270f183da276e5b5920b1dac44a63f1a49e55050ebde3aecc9eb82f93239
destination="$root/.build/desktop/bundled-tools"
mkdir -p "$destination"
archive="$destination/$name.tar.xz"
if [[ -f $archive && -f $archive.sha256 ]] && printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check --status; then
    echo "Bundled GSG tools already prepared: $archive"
    exit 0
fi
temporary=$(mktemp -d "$destination/staging.XXXXXX")
trap 'rm -rf -- "$temporary"' EXIT
echo 'Preparing the verified upstream Zig archive with its licence notices...'
python3 -u "$root/tools/console/download-tool.py" "https://ziglang.org/download/0.15.2/$name.tar.xz" "$checksum" "$temporary/$name.tar.xz"
(cd "$temporary" && sha256sum "$name.tar.xz" > "$name.tar.xz.sha256")
mv -- "$temporary/$name.tar.xz" "$archive"
mv -- "$temporary/$name.tar.xz.sha256" "$archive.sha256"
echo "Bundled GSG tools prepared: $archive"
