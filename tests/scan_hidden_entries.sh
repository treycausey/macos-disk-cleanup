#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mkdir -p "$REPO_ROOT/tmp"
FIXTURE="$(mktemp -d "$REPO_ROOT/tmp/scan-hidden.XXXXXX")"
trap 'rm -rf "$FIXTURE"' EXIT
mkdir -p "$FIXTURE/bin" "$FIXTURE/home/.cache" "$FIXTURE/home/visible" \
  "$FIXTURE/home/Library/Application Support" "$FIXTURE/home/Library/Developer" \
  "$FIXTURE/home/Downloads" "$FIXTURE/home/Documents" "$FIXTURE/home/Movies" \
  "$FIXTURE/home/Pictures" "$FIXTURE/home/dev"
printf 'hidden cache\n' > "$FIXTURE/home/.cache/item"
printf 'hidden file\n' > "$FIXTURE/home/.hidden-file"
printf 'visible data\n' > "$FIXTURE/home/visible/item"
printf '#!/usr/bin/env bash\nprintf "Filesystem fixture\\n"\n' > "$FIXTURE/bin/df"
chmod +x "$FIXTURE/bin/df"

PATH="$FIXTURE/bin:$PATH" bash "$REPO_ROOT/scripts/scan_disk_usage.sh" "$FIXTURE/home" \
  > "$FIXTURE/output" 2>&1
for entry in .cache .hidden-file visible; do
  if ! /usr/bin/grep -Fq "$FIXTURE/home/$entry" "$FIXTURE/output"; then
    printf 'FAIL: top-level usage omitted %s\n' "$entry" >&2
    exit 1
  fi
done
printf 'PASS: top-level usage includes hidden directories, hidden files and visible entries\n'

# An empty root must not pass an unmatched glob to du or scan its parent.
mkdir "$FIXTURE/empty"
PATH="$FIXTURE/bin:$PATH" bash "$REPO_ROOT/scripts/scan_disk_usage.sh" "$FIXTURE/empty" \
  > "$FIXTURE/empty-output" 2>&1
if /usr/bin/grep -Fq "$FIXTURE/empty/*" "$FIXTURE/empty-output"; then
  printf 'FAIL: empty root passed an unmatched glob to du\n' >&2
  exit 1
fi
printf 'PASS: empty root completes without an unmatched top-level entry\n'
