#!/usr/bin/env bash
# PATH Guard: deduplicate PATH entries and report missing directories.
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=../lib/path_guard_lib.sh
. "$SCRIPT_DIR/../lib/path_guard_lib.sh"

PROGRAM="path-guard"
CONFIG_FILE=""
SOURCE_PATH="${PATH:-}"
OUTPUT_FILE=""
DRY_RUN=0
STRICT=0
QUIET=0
PG_WARN_MISSING="true"
PG_MAX_ENTRIES="64"

usage() {
    cat <<'USAGE'
Usage: path-guard.sh [options]

  --config FILE     YAML configuration file
  --source PATHVAL  PATH string to inspect (default: current PATH)
  --output FILE     write the managed block to FILE
  --dry-run         print the result without writing a file
  --strict          exit non-zero when duplicates or gaps are found
  --quiet           suppress informational messages
  --help            show this help text

Exit codes: 0 clean, 1 usage error, 2 missing directories, 3 duplicates.
USAGE
}

say() {
    if [ "$QUIET" -eq 1 ]; then
        return 0
    fi
    printf '%s\n' "$*"
}

warn() {
    printf '%s: %s\n' "$PROGRAM" "$*" >&2
}

die() {
    warn "$*"
    exit 1
}

parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --config)
                [ "$#" -ge 2 ] || die "--config needs a value"
                CONFIG_FILE="$2"
                shift 2
                ;;
            --source)
                [ "$#" -ge 2 ] || die "--source needs a value"
                SOURCE_PATH="$2"
                shift 2
                ;;
            --output)
                [ "$#" -ge 2 ] || die "--output needs a value"
                OUTPUT_FILE="$2"
                shift 2
                ;;
            --dry-run)
                DRY_RUN=1
                shift
                ;;
            --strict)
                STRICT=1
                shift
                ;;
            --quiet)
                QUIET=1
                shift
                ;;
            --help)
                usage
                exit 0
                ;;
            *)
                die "unknown option: $1"
                ;;
        esac
    done
}

load_config() {
    [ -n "$CONFIG_FILE" ] || return 0
    [ -r "$CONFIG_FILE" ] || die "cannot read config: $CONFIG_FILE"
    local value line

    value=$(pg_yaml_scalar "$CONFIG_FILE" "dry_run" "false")
    [ "$value" = "true" ] && DRY_RUN=1

    value=$(pg_yaml_scalar "$CONFIG_FILE" "strict" "false")
    [ "$value" = "true" ] && STRICT=1

    value=$(pg_yaml_scalar "$CONFIG_FILE" "warn_missing" "true")
    PG_WARN_MISSING="$value"

    value=$(pg_yaml_scalar "$CONFIG_FILE" "max_entries" "64")
    PG_MAX_ENTRIES="$value"

    value=$(pg_yaml_scalar "$CONFIG_FILE" "profile" "")
    if [ -n "$value" ] && [ -z "$OUTPUT_FILE" ]; then
        OUTPUT_FILE=$(pg_expand_home "$value")
    fi

    PG_IGNORE=()
    while IFS= read -r line; do
        if [ -n "$line" ]; then
            PG_IGNORE+=("$line")
        fi
    done < <(pg_yaml_list "$CONFIG_FILE" "ignore_patterns")
}

render_block() {
    local cleaned="$1"
    printf '# >>> path-guard >>>\n'
    printf 'PATH="%s"\n' "$cleaned"
    printf 'export PATH\n'
    printf '# <<< path-guard <<<\n'
}

write_block() {
    local target="$1"
    local block="$2"
    local dir tmp
    dir=$(dirname -- "$target")
    if [ ! -d "$dir" ]; then
        mkdir -p -- "$dir" || die "cannot create $dir"
    fi
    tmp="$target.path-guard.tmp"
    printf '%s\n' "$block" > "$tmp" || die "cannot write $tmp"
    mv -- "$tmp" "$target" || die "cannot replace $target"
}

main() {
    parse_args "$@"
    load_config

    if [ -n "$OUTPUT_FILE" ]; then
        OUTPUT_FILE=$(pg_expand_home "$OUTPUT_FILE")
    fi

    case "${PG_MAX_ENTRIES:-64}" in
        ''|*[!0-9]*) PG_MAX_ENTRIES=64 ;;
    esac

    filter_ignored "$SOURCE_PATH"
    local filtered="$PG_RESULT"
    pg_dedupe "$filtered"
    local cleaned="$PG_RESULT"
    local kept="$PG_KEPT"
    local dropped="$PG_DROPPED"

    local missing_list missing_count=0
    missing_list=$(pg_missing_dirs "$cleaned")
    if [ -n "$missing_list" ]; then
        missing_count=$(printf '%s\n' "$missing_list" | wc -l | tr -d ' ')
    fi

    say "entries kept: $kept"
    say "duplicates removed: $dropped"
    say "missing directories: $missing_count"

    if [ "$PG_WARN_MISSING" = "true" ] && [ "$missing_count" -gt 0 ]; then
        local dir
        while IFS= read -r dir; do
            if [ -n "$dir" ]; then
                warn "missing directory: $dir"
            fi
        done <<EOF
$missing_list
EOF
    fi

    if [ "$kept" -gt "$PG_MAX_ENTRIES" ]; then
        warn "PATH has $kept entries, above the limit of $PG_MAX_ENTRIES"
    fi

    local block
    block=$(render_block "$cleaned")
    if [ "$DRY_RUN" -eq 1 ] || [ -z "$OUTPUT_FILE" ]; then
        printf '%s\n' "$block"
    else
        write_block "$OUTPUT_FILE" "$block"
        say "wrote managed block to $OUTPUT_FILE"
    fi

    if [ "$STRICT" -eq 1 ] && [ "$missing_count" -gt 0 ]; then
        exit 2
    fi
    if [ "$STRICT" -eq 1 ] && [ "$dropped" -gt 0 ]; then
        exit 3
    fi
    exit 0
}

main "$@"
