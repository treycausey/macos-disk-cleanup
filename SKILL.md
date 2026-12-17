---
name: macos-disk-cleanup
description: "Diagnose low disk space on macOS, rank caches and large files by volume, and move only explicitly approved targets to Trash."
---

# macOS disk cleanup

Start read-only. If invoked without a specific request, diagnose the current Mac and propose a short list. Ask once about the exact paths and consequences before moving anything. Approval to scan does not authorize quitting apps, deleting files, moving data between drives or emptying Trash.

## Find the pressure first

Run commands from this skill's directory. Bound long scans with the host's job runner or timeout. Stop the job if the user cancels.

1. Run `scripts/scan_disk_usage.sh --quick`. Share the hostname, Data volume free space, excluded mounts and the largest useful candidates early. It ranks `~/Library/Caches` and `~/.cache` and measures Trash, common build and package stores, logs, simulator devices and local models. A large cache can be actively used.
2. For a general audit or unexplained usage, run `scripts/scan_disk_usage.sh`. This adds hidden home entries, Library, Application Support, Developer, Containers, Group Containers and up to 30 large files in common folders. Report unreadable areas as partial. Never request extra permissions just to make a total exact.
3. Drill into large entries with `du -xhd 1 "PATH" | sort -rh | head -20` only after checking the starting path with `df -h "PATH"` and checking for links. Inspect app-specific caches inside Containers without treating the container itself as disposable. Check agent sessions, worktrees, downloads, VM images, backups and model weights separately. Keep private filenames out of shared reports when categories suffice.
4. If home usage doesn't explain pressure, inspect `diskutil apfs list`, `tmutil listlocalsnapshots /`, `df -h /Applications /Library /private/var` and, if relevant, `lsof +L1` for open deleted files. Look for shared APFS space, snapshots, simulator runtimes and sparse VM images. Do not thin snapshots, prune VMs, kill processes or clear system directories as a diagnostic step.

Use the requested volume. On the Studio, ~/dev can be on another disk. Verify live. Never count another disk's bytes toward the startup disk. Avoid network and OrbStack mounts. A parent total includes its children. APFS clones, snapshots, hard links, cloud placeholders and sparse files can make estimates differ from actual free space.

## Build a short, ranked proposal

Show the largest useful options first, with allocated size, owner, exact paths, how the data comes back and what could be lost. Separate rebuilds from downloads and irreplaceable state. If the user gave a space target, stop adding options once the low-risk choices plausibly meet it.

Preview any combination with `scripts/cleanup_targets.sh --sizes --derived-data --python-cache`. Use only flags relevant to the scan. The script prints the exact matching paths before sizes. If one flag includes a path the user wants kept, omit that flag. Never pipe scan output into a cleanup command.

| Opt-in flag | Scope and cost |
| --- | --- |
| `--derived-data` | Xcode DerivedData only. Rebuilds and package downloads may take time. Check for local package edits first. |
| `--arduino-cache` | Arduino sketches and cores under Library/Caches. Next compilation is slower. |
| `--sccache` | Mozilla.sccache compiler outputs. Check for a running server first. |
| `--python-cache` | com.apple.python bytecode and pip caches under Library/Caches or .cache. Wheels may need rebuilding or downloading. |
| `--swift-cache` | org.swift.swiftpm cache. Package fetches may require network access. |
| `--npm-cache` | ~/.npm/_cacache only. Packages may need downloading. |
| `--chrome-cache` | Chrome Default and Profile folders, only Cache, Code Cache and GPUCache. Close Chrome first with permission. |

The original flags have broader consequences. **Never use --all as a routine cleanup.** It selects the following five categories only, excluding the new opt-ins.

- `--xcode` includes simulator devices, XCTest devices, device support, previews and DerivedData. Inspect `xcrun simctl list devices` first. A shut-down device can still hold valuable app state.
- `--brave-cache` includes service worker CacheStorage and may break offline sites. Preserve cookies, logins, history, extensions, IndexedDB and site storage.
- `--podcasts` covers temporary files and cache. Playback or offline access may be affected.
- `--prime-video` covers offline downloads. Check whether titles can be downloaded again.
- `--claude-vm` covers VM bundles. Verify local work is backed up before considering it.

## Leave these alone by default

- Never sweep Library/Caches, .cache, /tmp, logs, cloud sync caches, account folders or browser profiles wholesale. Preserve sessions, credentials, models, backups, archives and source. Prefer app controls for offline media, Docker or OrbStack disks, device backups and cloud files.
- Inspect uv with `uv cache dir` and check active uv jobs and lock holders. Never bypass the cache lock with --force. Package-manager clean or prune operations bypass Trash and need separate approval. Bun, Gradle, Cargo and uv stores can support active projects or offline builds.
- Never relocate app data with a symlink. Sandboxed apps can silently lose access through links to /Volumes. A past Messages relocation broke attachment downloads for nine days. Use Messages retention or iCloud settings, Photos Optimize Mac Storage, or the app's own location setting. Before moving a folder off the boot volume, name the owning app and ask.

## Apply and verify

1. Check relevant processes and open files. Skip busy targets. Ask for explicit approval of the exact preview, and separately for quitting any named apps. Never stop unrelated sessions or services.
2. Repeat the preview immediately before applying. If paths or impact changed, get fresh approval. Run the same selected flags with `--apply` only after confirmation. The script discovers paths anew each time. Use `--quit-apps` only when explicitly requested. It requests normal quit for supported selected GUI apps on apply only. It cannot stop build tools.
3. Verify the original paths, `du -xsh ~/.Trash` and `df -h /System/Volumes/Data`. If a move fails, check for partial moves or recreated paths before retrying. Report moved bytes separately from the measured change in free space. Trash on the same disk still uses space. Explain how to restore via Finder and review existing Trash before emptying. Never empty it without explicit approval.

## Diskclean

For local click-through review, Diskclean runs on each Mac at http://127.0.0.1:4510 (local only). Its Quick wins list uses the original five flags. New flags are available through this skill's scripts. Preserve the `Targets to move to Trash:` header, `- <path>` lines and terminating blank line. Run `bun run smoke` in ~/dev/diskclean after changing that interface.
