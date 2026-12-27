#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

usage() {
  cat <<'USAGE'
Usage: cleanup_targets.sh [options]

Target categories:
  --xcode           Remove Xcode caches, simulators, and device support data
  --claude-vm       Remove Claude app VM bundles
  --podcasts        Remove Podcasts temp/cache downloads
  --prime-video     Remove Prime Video offline downloads
  --brave-cache     Remove Brave cache/service worker data
  --all             Original categories above only (includes device and offline data)

Opt-in cache targets (excluded from --all):
  --derived-data    Xcode DerivedData only
  --python-cache    Python bytecode and pip cache
  --arduino-cache   Arduino compilation cache
  --sccache         Compiler cache
  --swift-cache     SwiftPM cache
  --npm-cache       npm content cache
  --chrome-cache    Chrome HTTP, code and GPU caches

Execution controls:
  --sizes           Show allocated sizes after the path list
  --apply           Perform the cleanup (default is dry run)
  --quit-apps       Attempt to quit related apps before cleanup
  --help            Show this help

Examples:
  cleanup_targets.sh --xcode --podcasts
  cleanup_targets.sh --derived-data --python-cache --sizes
USAGE
}

SIZES=false
EXTRA=()
APPLY=false
QUIT_APPS=false

SELECT_XCODE=false
SELECT_CLAUDE=false
SELECT_PODCASTS=false
SELECT_PRIME=false
SELECT_BRAVE=false

if [[ $# -eq 0 ]]; then
  usage
  exit 1
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --xcode) SELECT_XCODE=true ;;
    --claude-vm) SELECT_CLAUDE=true ;;
    --podcasts) SELECT_PODCASTS=true ;;
    --prime-video) SELECT_PRIME=true ;;
    --brave-cache) SELECT_BRAVE=true ;;
    --all)
      SELECT_XCODE=true
      SELECT_CLAUDE=true
      SELECT_PODCASTS=true
      SELECT_PRIME=true
      SELECT_BRAVE=true
      ;;
    --sizes) SIZES=true ;;
    --derived-data|--python-cache|--arduino-cache|--sccache|--swift-cache|--npm-cache|--chrome-cache)
      EXTRA+=("$1") ;;
    --apply) APPLY=true ;;
    --quit-apps) QUIT_APPS=true ;;
    --help) usage; exit 0 ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
  shift
 done

if (( ${#EXTRA[@]} == 0 )) && ! $SELECT_XCODE && ! $SELECT_CLAUDE && ! $SELECT_PODCASTS && ! $SELECT_PRIME && ! $SELECT_BRAVE; then
  echo "No cleanup targets selected." >&2
  usage
  exit 1
fi

# shellcheck source=scripts/volume.sh
source "$(dirname "$0")/volume.sh"
if ! on_data "$HOME" || [[ ! -d "$HOME" ]]; then
  echo 'Expected HOME on the Data volume.' >&2
  exit 2
fi
TARGETS=()
CHROME=false

eligible() {
  safe_path "$HOME" "$1" || return 1
  # Also refuse a tree containing a nested mount.
  case $'\n'"$MOUNTS" in *$'\n'"$1/"*) return 1 ;; esac
}

add_if_exists() {
  local path="$1" existing
  if ! eligible "$path"; then
    # Say so: a silent skip looks like "nothing there" when the data was moved to another disk.
    if [[ -e "$path" || -L "$path" ]]; then
      echo "Kept (mounted, linked or on another volume): $path" >&2
    fi
    return 0
  fi
  if (( ${#TARGETS[@]} )); then
    for existing in "${TARGETS[@]}"; do
      [[ "$path" != "$existing" ]] || return 0
    done
  fi
  TARGETS+=("$path")
}

if (( ${#EXTRA[@]} )); then
  for flag in "${EXTRA[@]}"; do
    case "$flag" in
      --derived-data) add_if_exists "$HOME/Library/Developer/Xcode/DerivedData" ;;
      --python-cache)
        add_if_exists "$HOME/Library/Caches/com.apple.python"
        add_if_exists "$HOME/Library/Caches/pip"
        add_if_exists "$HOME/.cache/pip" ;;
      --arduino-cache)
        add_if_exists "$HOME/Library/Caches/arduino/sketches"
        add_if_exists "$HOME/Library/Caches/arduino/cores" ;;
      --sccache) add_if_exists "$HOME/Library/Caches/Mozilla.sccache" ;;
      --swift-cache) add_if_exists "$HOME/Library/Caches/org.swift.swiftpm" ;;
      --npm-cache) add_if_exists "$HOME/.npm/_cacache" ;;
      --chrome-cache)
        CHROME=true
        for root in "$HOME/Library/"{Caches,"Application Support"}/Google/Chrome; do
          safe_path "$HOME" "$root" || continue
          for profile in "$root/Default" "$root/Profile "*; do
            for cache in Cache "Code Cache" GPUCache; do
              add_if_exists "$profile/$cache"
            done
          done
        done ;;
    esac
  done
fi

if $SELECT_XCODE; then
  add_if_exists "$HOME/Library/Developer/XCTestDevices"
  add_if_exists "$HOME/Library/Developer/CoreSimulator/Devices"
  add_if_exists "$HOME/Library/Developer/Xcode/iOS DeviceSupport"
  add_if_exists "$HOME/Library/Developer/Xcode/UserData/Previews"
  add_if_exists "$HOME/Library/Developer/Xcode/DerivedData"
fi

if $SELECT_CLAUDE; then
  add_if_exists "$HOME/Library/Application Support/Claude/vm_bundles"
fi

if $SELECT_PODCASTS; then
  add_if_exists "$HOME/Library/Containers/com.apple.podcasts/Data/tmp"
  add_if_exists "$HOME/Library/Group Containers/243LU875E5.groups.com.apple.podcasts/Library/Cache"
fi

if $SELECT_PRIME && safe_path "$HOME" "$HOME/Library/Containers/com.amazon.aiv.AIVApp/Data/Library"; then
  for path in "$HOME/Library/Containers/com.amazon.aiv.AIVApp/Data/Library/com.apple.UserManagedAssets"*; do
    add_if_exists "$path"
  done
fi

if $SELECT_BRAVE; then
  # Brave's on-disk layout varies by version and install, so discover the cache
  # directories instead of hardcoding one snapshot of one layout.
  BRAVE_ROOTS=(
    "$HOME/Library/Application Support/BraveSoftware/Brave-Browser"
    "$HOME/Library/Caches/BraveSoftware/Brave-Browser"
  )

  # Regenerable cache directories only. Never add user data such as
  # Local Storage, Session Storage, IndexedDB, Cookies, History, Extensions,
  # Local Extension Settings, Extension State, WebStorage, or blob_storage:
  # trashing those loses site logins and browsing data.
  BRAVE_CACHE_DIRS=(
    "Cache"
    "Code Cache"
    "GPUCache"
    "ShaderCache"
    "GrShaderCache"
    "DawnGraphiteCache"
    "DawnWebGPUCache"
    "GraphiteDawnCache"
    "component_crx_cache"
    "extensions_crx_cache"
    "Service Worker/CacheStorage"
  )

  BRAVE_COUNT_BEFORE=${#TARGETS[@]}

  for brave_root in "${BRAVE_ROOTS[@]}"; do
    safe_path "$HOME" "$brave_root" || continue

    # Browser-root-level caches, shared across profiles.
    for brave_cache_dir in "${BRAVE_CACHE_DIRS[@]}"; do
      add_if_exists "$brave_root/$brave_cache_dir"
    done

    # Per-profile caches: Default plus any additional "Profile N" directories.
    for brave_profile in "$brave_root/Default" "$brave_root/Profile "*; do
      [[ -d "$brave_profile" ]] || continue
      for brave_cache_dir in "${BRAVE_CACHE_DIRS[@]}"; do
        add_if_exists "$brave_profile/$brave_cache_dir"
      done
    done
  done

  if [[ ${#TARGETS[@]} -eq $BRAVE_COUNT_BEFORE ]]; then
    echo "No Brave cache directories found. Roots searched:" >&2
    for brave_root in "${BRAVE_ROOTS[@]}"; do
      if safe_path "$HOME" "$brave_root"; then
        echo "- $brave_root (present, no matching cache directories)" >&2
      else
        echo "- $brave_root (not present)" >&2
      fi
    done
  fi
fi

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  echo "No matching paths found for the selected targets." >&2
  exit 1
fi

printf "Targets to move to Trash:\n"
for path in "${TARGETS[@]}"; do
  printf -- "- %s\n" "$path"
done

if $SIZES; then
  printf '\nAllocated sizes (estimates only):\n'
  du -xsh "${TARGETS[@]}" | sort -rh || echo 'Partial size results.' >&2
fi

if ! $APPLY; then
  printf "\nDry run only. Re-run with --apply to perform cleanup.\n"
  exit 0
fi

command -v trash >/dev/null || { echo 'Missing trash command.' >&2; exit 1; }
if $QUIT_APPS; then
  apps=()
  if $SELECT_XCODE; then apps+=(Xcode Simulator); fi
  if $SELECT_PODCASTS; then apps+=(Podcasts); fi
  if $SELECT_BRAVE; then apps+=("Brave Browser"); fi
  if $SELECT_CLAUDE; then apps+=(Claude); fi
  if $SELECT_PRIME; then apps+=("Prime Video"); fi
  if $CHROME; then apps+=("Google Chrome"); fi
  if (( ${#EXTRA[@]} )); then
    for flag in "${EXTRA[@]}"; do
      if [[ "$flag" == --derived-data ]] && ! $SELECT_XCODE; then apps+=(Xcode); fi
    done
  fi
  if (( ${#apps[@]} )); then
    for app in "${apps[@]}"; do
      if pgrep -x -u "$UID" "$app" >/dev/null; then
        osascript -e "tell application \"$app\" to quit"
        if pgrep -x -u "$UID" "$app" >/dev/null; then
          echo "$app still running. No files moved." >&2
          exit 1
        fi
      fi
    done
  fi
fi
for path in "${TARGETS[@]}"; do
  eligible "$path" || { echo "Target changed: $path" >&2; exit 1; }
done
trash -r -- "${TARGETS[@]}"
for path in "${TARGETS[@]}"; do
  if [[ -e "$path" || -L "$path" ]]; then
    echo "Still present or recreated: $path" >&2
    exit 1
  fi
done
printf '\nMoved to Trash. Review before emptying to reclaim space.\n'
