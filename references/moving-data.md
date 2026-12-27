# Move data to another disk so that it stays there

Use this when large data must be kept but should not be on the startup disk. A move only counts when it survives a cleanup, an app update, a restart and a missing disk.

If this Mac has a private notes file on data already moved (`~/machine-sync/README.md`, "App data on external volumes"), read it first. It has the exact commands, volumes and paths for that machine.

## 1. Find out why it is still here

- If the user has asked before, search earlier sessions and notes. Look for what undid the move or told later agents to leave the folder alone, and fix that too. An instruction that says "leave it where it is" can block the request for months.
- Name the app or job that writes the data. If it writes there again tomorrow, a one-time move fails.

## 2. Pick the first method that fits

| Method | Use it when | Watch for |
| --- | --- | --- |
| The app's own setting, or an environment variable or config file for a cache | One exists. Search the app's settings and its config schema, since it may not be in the interface | It often covers new data only. Shell variables do not reach launchd jobs or GUI apps |
| A volume mounted at the original path | An app owns the folder, a sandboxed app reads it, or backups and `find` must see real files | Mount it at login and again after a reconnect. Lock the empty folder underneath, or the app recreates its data there while the disk is missing |
| A link to the other disk, locked with `chflags -h uchg` | Plain files, and every program that reads them follows links | Sandboxed apps can lose access. Backup tools save the link and not the files. `find DIR` does not enter it |

**Never leave a plain, unlocked link in place of app data.** A cleanup can trash it, and the app silently starts again on the startup disk. This happened to a simulator folder two hours after it was moved. A sandboxed app behind a link lost access to its attachments for nine days.

## 3. Leave these on the startup disk

- Whatever your agents, login or recovery steps need to start. If the external disk hangs, you need those tools to fix it.
- Live databases, unless the app supports the new location. Move media, exports, caches and archives instead.
- Folders in iCloud Drive, which can include all of `~/Documents` and `~/Desktop`. Files may exist only in iCloud: check with `find DIR -flags +dataless`. Emptying the folder or mounting over it can delete them on every device, and reading them downloads them. Move single subfolders, and say that they stop syncing.

## 4. Move it

1. Quit the app that owns the data. Check for open files with `lsof +D DIR`. Test `pgrep` on its own: in `pgrep X | cut ... && echo running` the message always prints.
2. Copy with `rsync -a` or `ditto`. Then compare with `rsync -anci --delete SRC/ DST/`: no output means every checksum matches. Without `-i` it prints nothing even when files differ.
3. Move the original to the Trash. Do not delete it yet.
4. Attach the new location at the old path, or change the setting. Update any launchd plists, environment files, or app configs that reference the path (editing an app's config file only while the app is closed, because it may write its own copy back when it quits), then restart affected background services.
5. **Post-move live-writer check:** Confirm the mount and real path (`df -h PATH`, `ls -ldO PATH`), start the app or service, and test both reading existing data and a real live writer (create a new file, run a live download/export, or boot a simulator/tool against the moved path) before reporting the move done.
6. Test once with the disk missing. The app must not write to the startup disk, and it must recover when the disk is back.

## 5. Finish it

- **Backups.** A backup limited to one filesystem skips a new mount without saying so. Add the new location, and make the backup fail when the volume is missing. Leave out folders that other jobs delete while the backup runs.
- **Order.** Permanently delete the old copy only after a backup that includes the new location has succeeded, and only with the user's yes.
- **Notes.** Record the paths, the method, how to undo it and what was not tested. A restart is the usual gap.
