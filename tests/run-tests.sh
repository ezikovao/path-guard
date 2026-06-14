#!/usr/bin/env bash
# Test runner for PATH Guard. Uses bash builtins plus coreutils.
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=../lib/path_guard_lib.sh
. "$ROOT/lib/path_guard_lib.sh"

PG_IGNORE=()
PASS=0
FAIL=0

check_equal() {
    local label="$1"
    local expected="$2"
    local actual="$3"
    if [ "$expected" = "$actual" ]; then
        PASS=$((PASS + 1))
        printf 'ok   %s\n' "$label"
    else
        FAIL=$((FAIL + 1))
        printf 'fail %s\n  expected: %s\n  actual:   %s\n' "$label" "$expected" "$actual"
    fi
}

test_trim() {
    check_equal "trim removes padding" "bin" "$(pg_trim '  bin  ')"
    check_equal "trim keeps inner spaces" "a b" "$(pg_trim ' a b ')"
}

test_expand_home() {
    check_equal "expand bare tilde" "$HOME" "$(pg_expand_home '~')"
    check_equal "expand tilde path" "$HOME/tools" "$(pg_expand_home '~/tools')"
    check_equal "leave absolute path" "/usr/bin" "$(pg_expand_home '/usr/bin')"
}

test_dedupe() {
    pg_dedupe "/usr/bin:/bin:/usr/bin:/bin:/opt/bin"
    check_equal "dedupe result" "/usr/bin:/bin:/opt/bin" "$PG_RESULT"
    check_equal "dedupe kept count" "3" "$PG_KEPT"
    check_equal "dedupe dropped count" "2" "$PG_DROPPED"
    pg_dedupe "::/bin::/bin"
    check_equal "empty segments ignored" "/bin" "$PG_RESULT"
}

test_ignore() {
    PG_IGNORE=("/tmp/*" "*/.cache/*")
    filter_ignored "/usr/bin:/tmp/scratch:/home/me/.cache/go:/bin"
    check_equal "ignored globs removed" "/usr/bin:/bin" "$PG_RESULT"
    PG_IGNORE=()
    filter_ignored "/usr/bin:/usr/bin"
    check_equal "filter keeps duplicates for dedupe" "/usr/bin:/usr/bin" "$PG_RESULT"
}

test_missing() {
    local missing
    missing=$(pg_missing_dirs "/usr/bin:/definitely/not/here")
    check_equal "missing dirs reported" "/definitely/not/here" "$missing"
}

test_cli_dry_run() {
    local output
    output=$(bash "$ROOT/bin/path-guard.sh" --config "$ROOT/config/path-guard.yml" --source "/usr/bin:/usr/bin:/bin" --dry-run --quiet)
    case "$output" in
        *'PATH="/usr/bin:/bin"'*)
            PASS=$((PASS + 1))
            printf 'ok   cli dry run prints block\n'
            ;;
        *)
            FAIL=$((FAIL + 1))
            printf 'fail cli dry run prints block\n'
            ;;
    esac
}

test_cli_strict() {
    bash "$ROOT/bin/path-guard.sh" --source "/usr/bin:/definitely/not/here" --strict --quiet --dry-run >/dev/null 2>&1
    check_equal "strict exits 2 on missing dirs" "2" "$?"
    bash "$ROOT/bin/path-guard.sh" --source "/usr/bin:/usr/bin:/bin" --strict --quiet --dry-run >/dev/null 2>&1
    check_equal "strict exits 3 on duplicates" "3" "$?"
    bash "$ROOT/bin/path-guard.sh" --source "/usr/bin:/bin" --strict --quiet --dry-run >/dev/null 2>&1
    check_equal "strict exits 0 on clean path" "0" "$?"
}

main() {
    test_trim
    test_expand_home
    test_dedupe
    test_ignore
    test_missing
    test_cli_dry_run
    test_cli_strict
    printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
    [ "$FAIL" -eq 0 ]
}

main "$@"
