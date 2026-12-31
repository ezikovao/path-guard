# path-guard

`path-guard` is a small bash helper for shell profiles. It reads a short
YAML config, removes duplicate `PATH` entries (first one wins), drops anything
matching an ignore glob, and warns about directories that do not exist.

```sh
bash bin/path-guard.sh --config config/path-guard.yml --source "$PATH" --dry-run
```

The printed block is what you paste into `~/.profile`; drop `--dry-run` and add
`--output ~/.profile` once it looks right.

Exit codes: `0` clean, `1` usage error, `2` missing directories, `3` duplicates.
Pass `--quiet` when the script runs from cron and only warnings are wanted.
Tests: `bash tests/run-tests.sh`.
