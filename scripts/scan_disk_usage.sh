#!/usr/bin/env bash
set -euo pipefail
shopt -s dotglob nullglob
quick=false
case ${1:-} in
  --quick) quick=true; shift ;;
  --help) echo 'Usage: scan_disk_usage.sh [--quick] [absolute-home-directory]'; exit ;;
esac
ROOT=${1:-$HOME}
ROOT=${ROOT%/}
# shellcheck source=scripts/volume.sh
source "$(dirname "$0")/volume.sh"
if (( $# > 1 )) || ! on_data "$ROOT" || [[ ! -d "$ROOT" ]]; then
  echo 'Expected a home directory on the Data volume.' >&2
  exit 2
fi

disk_usage() {
  du -x "$@" 2>/dev/null || printf 'Note: du reported unreadable paths; usage may be incomplete.\n' >&2
}

rank() {
  printf '\n=== ~/%s top-level (largest 20, including total) ===\n' "$1"
  if safe_path "$ROOT" "$ROOT/$1"; then
    disk_usage -h -d 1 "$ROOT/$1" | sort -h | tail -n 20
  else
    echo 'Absent, inaccessible, linked or on another volume.'
  fi
}

printf '=== Filesystem (Data volume) ===\n'
hostname
df -h /System/Volumes/Data
mount | awk -v home="$ROOT/" 'index($0," on " home) {print "Excluded mount: " substr($0,index($0," on ")+4)}'
rank Library/Caches
rank .cache
printf '\n=== Trash and cache locations (overlapping totals, review only) ===\n'
paths=()
for name in .Trash .npm/_cacache .bun/install/cache .gradle/caches .cargo/registry \
  .ollama/models \
  Library/Logs Library/Developer/Xcode/DerivedData Library/Developer/CoreSimulator/Devices; do
  if safe_path "$ROOT" "$ROOT/$name"; then paths+=("$ROOT/$name"); fi
done
if (( ${#paths[@]} )); then disk_usage -sh "${paths[@]}" | sort -rh; fi

# Only for the current user: another home's temporary folder is not known.
if [[ "$ROOT" == "${HOME%/}" ]]; then
  printf '\n=== Temporary folders (largest 20; du counts APFS clones in full) ===\n'
  temps=()
  user_temp=$(dirname "$(getconf DARWIN_USER_TEMP_DIR)")
  for path in "/private${user_temp#/private}" "${SCAN_SHARED_TEMP:-/private/tmp}"; do
    if on_data "$path"; then temps+=("$path"); fi
  done
  if (( ${#temps[@]} )); then disk_usage -h -d 2 "${temps[@]}" | sort -rh | sed -n '1,20p'; fi
fi
if $quick; then exit 0; fi

printf '\n=== Top-level home usage (largest 20) ===\n'
# Reuse one Library traversal for the home total and all Library sections.
if safe_path "$ROOT" "$ROOT/Library"; then
  library=$(disk_usage -h -d 2 "$ROOT/Library")
else
  library=''
fi
entries=()
for e in "$ROOT"/*; do
  if [[ "$e" == "$ROOT/Library" ]]; then continue; fi
  if [[ "$e" == "$ROOT/OrbStack" ]] || ! on_data "$e"; then
    printf 'Skipped mount, link or inaccessible entry: %s\n' "$e"
  else
    entries+=("$e")
  fi
done
{
  if (( ${#entries[@]} )); then disk_usage -sh "${entries[@]}"; fi
  printf '%s\n' "$library" | awk -F '\t' -v root="$ROOT/Library" '$2 == root'
} | sort -h | tail -n 20
for name in Library 'Library/Application Support' Library/Developer Library/Containers 'Library/Group Containers'; do
  printf '\n=== ~/%s top-level (largest 20, including total) ===\n' "$name"
  printf '%s\n' "$library" | awk -F '\t' -v root="$ROOT/$name" '
    $2 == root || (index($2, root "/") == 1 && !index(substr($2,length(root)+2), "/"))
  ' | sort -h | tail -n 20
done

printf '\n=== Large files (>1G) in common folders, allocated sizes ===\n'
for name in Downloads Documents Movies Pictures Desktop dev; do
  if safe_path "$ROOT" "$ROOT/$name"; then
    find -x "$ROOT/$name" -type f -size +1G -exec du -h {} + 2>/dev/null ||
      echo "Partial file search in $name" >&2
  fi
done | sort -rh | sed -n "1,30p"
