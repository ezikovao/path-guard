#!/usr/bin/env bash
# Focused checks for the strict exit codes of bin/path-guard.sh.
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
GUARD="$ROOT/bin/path-guard.sh"
FAIL=0

expect_status() {
    local label="$1"
    local expected="$2"
    shift 2
    "$@" >/dev/null 2>&1
    local actual=$?
    if [ "$actual" -eq "$expected" ]; then
        printf 'ok   %s\n' "$label"
    else
        printf 'fail %s (expected %s, got %s)\n' "$label" "$expected" "$actual"
        FAIL=$((FAIL + 1))
    fi
}

expect_status "clean path exits 0" 0 bash "$GUARD" --source "/usr/bin:/bin" --strict --quiet --dry-run
expect_status "missing directory exits 2" 2 bash "$GUARD" --source "/usr/bin:/no/such/dir" --strict --quiet --dry-run
expect_status "duplicate entry exits 3" 3 bash "$GUARD" --source "/usr/bin:/usr/bin:/bin" --strict --quiet --dry-run
expect_status "unknown option exits 1" 1 bash "$GUARD" --nope

printf '\n%d failure(s)\n' "$FAIL"
[ "$FAIL" -eq 0 ]
