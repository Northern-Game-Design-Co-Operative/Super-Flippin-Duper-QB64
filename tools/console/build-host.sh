#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/../.." && pwd)
exec python3 -u "$root/tools/console/build_host.py" "$@"
