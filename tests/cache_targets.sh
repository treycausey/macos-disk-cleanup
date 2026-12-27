#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$repo/tmp"
fixture=$(mktemp -d "$repo/tmp/cache-codex.XXXXXX")
trap 'rm -rf "$fixture"' EXIT
export HOME="$fixture/test home" PATH="$fixture/bin:$PATH"
cache="$HOME/Library/Caches"
profile="$cache/Google/Chrome/Profile 1"
mkdir -p "$fixture/bin" "$profile"/{Cache,"Code Cache","Local Storage",IndexedDB,"Service Worker/CacheStorage"} \
  "$cache"/{arduino/sketches,arduino/keep,Mozilla.sccache,org.swift.swiftpm,CloudKit,com.apple.python} \
  "$HOME"/{.cache/uv,.npm/_cacache,dev,OrbStack,Downloads} "$fixture/elsewhere/pip" \
  "$HOME/Library/Developer"/{Xcode/DerivedData,CoreSimulator/Devices}
ln -s "$fixture/elsewhere/pip" "$cache/pip"
ln -s "$fixture/elsewhere" "$cache/Google/Chrome/Profile 2"
mkdir "$fixture/elsewhere/Cache"
cat > "$fixture/bin/mount" <<'SH'
#!/bin/bash
echo "/dev/fake on $HOME/dev (apfs, local)"
SH
cat > "$fixture/bin/trash" <<'SH'
#!/bin/bash
set -eu
[[ $# == 3 && $1 == -r && $2 == -- && $3 == "$HOME/Library/Developer/Xcode/DerivedData" ]]
mv "$3" "$HOME/quarantine"
SH
for tool in pkill pgrep osascript; do
  # shellcheck disable=SC2016
  printf '#!/bin/bash\ntouch "$HOME/called"\n' > "$fixture/bin/$tool"
done
# Keep the scan out of this Mac's real temporary folders.
mkdir -p "$fixture/user-temp/T/scratch" "$fixture/shared-temp/session"
printf '#!/bin/bash\necho "%s/user-temp/T/"\n' "$fixture" > "$fixture/bin/getconf"
export SCAN_SHARED_TEMP="$fixture/shared-temp"
chmod +x "$fixture/bin/"*
cleanup="$repo/scripts/cleanup_targets.sh"
scan="$repo/scripts/scan_disk_usage.sh"
"$cleanup" --all --quit-apps > "$fixture/all"
[[ ! -e "$HOME/called" ]]
! /usr/bin/grep -q 'Library/Caches' "$fixture/all" || exit 1
"$cleanup" --python-cache --chrome-cache --npm-cache --arduino-cache --swift-cache \
  --sccache --derived-data --derived-data --sizes > "$fixture/preview" 2> "$fixture/kept"
/usr/bin/grep -Fxq "Kept (mounted, linked or on another volume): $cache/pip" "$fixture/kept"
if /usr/bin/grep -Fq "$cache/pip" "$fixture/preview"; then exit 1; fi
[[ $(/usr/bin/grep -c '^- ' "$fixture/preview") == 8 ]]
for item in "Profile 1/Cache" "Profile 1/Code Cache" _cacache com.apple.python DerivedData Mozilla.sccache org.swift.swiftpm arduino/sketches; do
  /usr/bin/grep -Fq "$item" "$fixture/preview"
done
/usr/bin/grep -q '^Allocated sizes' "$fixture/preview"
"$scan" --quick > "$fixture/quick"
/usr/bin/grep -Fq '.cache/uv' "$fixture/quick"
/usr/bin/grep -Fq 'CloudKit' "$fixture/quick"
/usr/bin/grep -Fq 'shared-temp/session' "$fixture/quick"
if /usr/bin/grep -q 'Top-level home usage' "$fixture/quick"; then exit 1; fi
mkfile -n 2g "$HOME/dev/external"
mkfile -n 2g "$HOME/Downloads/local"
"$scan" > "$fixture/full"
/usr/bin/grep -Fq 'Downloads/local' "$fixture/full"
if /usr/bin/grep -Fq 'dev/external' "$fixture/full"; then exit 1; fi
"$cleanup" --derived-data --apply
[[ -d "$HOME/quarantine" && -d "$HOME/Library/Developer/CoreSimulator/Devices" ]]
echo 'PASS: scoped previews, links, mounts, quiet dry runs, sized caches and isolated apply'
