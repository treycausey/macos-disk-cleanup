# macos-disk-cleanup

A macOS disk audit and opt-in Trash workflow. Read [SKILL.md](SKILL.md) for the decision guide, flag list, risks and verification steps.

```bash
scripts/scan_disk_usage.sh --quick
scripts/scan_disk_usage.sh
scripts/cleanup_targets.sh --help
scripts/cleanup_targets.sh --sizes --derived-data --python-cache
```

These commands are read-only. The quick scan ranks caches first. The full scan also covers hidden home entries, Library sections and large files. Both accept a final absolute home directory on the Data volume for testing. Keep scripts/volume.sh beside both executables.

**Review all matches before using --apply.** It rediscovers targets and moves them to Trash. The original --all includes simulator state, offline media and VM bundles. New cache flags are opt-in. No command empties Trash. Size estimates may overlap.

## Checks

Run from the repository root on macOS as a regular user. The tests use temporary homes and a fake Trash command. Diskclean's integration suite uses its own fixture server.

```bash
shellcheck -x scripts/*.sh tests/*.sh
for test_file in tests/*.sh; do timeout 30 bash "$test_file" || exit 1; done
(cd ~/dev/diskclean && timeout 60 bun run smoke)
```
