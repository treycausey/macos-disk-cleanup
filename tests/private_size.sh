#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$repo/tmp"
fixture=$(mktemp -d "$repo/tmp/private-size.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
mkdir "$fixture/clone" "$fixture/copy"
head -c 33554432 /dev/urandom > "$fixture/original"
cp -c "$fixture/original" "$fixture/clone/file"
cat "$fixture/original" > "$fixture/copy/file"
ln "$fixture/copy/file" "$fixture/copy/hardlink"
sync

size() { "$repo/scripts/private_size.py" "$1" | awk 'NR == 2 {print $1, $2}'; }
[[ $(size "$fixture/clone") == '0.03Gi 0.00Gi' ]] || { echo "FAIL: clone: $(size "$fixture/clone")" >&2; exit 1; }
[[ $(size "$fixture/copy") == '0.03Gi 0.03Gi' ]] || { echo "FAIL: copy: $(size "$fixture/copy")" >&2; exit 1; }
if "$repo/scripts/private_size.py" "$fixture/missing" >/dev/null 2>&1; then
  echo 'FAIL: a missing path reported success' >&2
  exit 1
fi
echo 'PASS: a clone frees nothing, a copy frees its size once, a missing path fails'
