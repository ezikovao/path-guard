# shellcheck shell=bash
# Shared helpers for PATH Guard. Source this file, do not execute it.

PG_RESULT=""
PG_KEPT=0
PG_DROPPED=0
PG_FILTERED=0
PG_IGNORE=()

pg_trim() {
    local value="$1"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

pg_strip_comment() {
    printf '%s' "${1%%#*}"
}

pg_expand_home() {
    case "$1" in
        "~") printf '%s' "$HOME" ;;
        "~/"*) printf '%s/%s' "$HOME" "${1:2}" ;;
        *) printf '%s' "$1" ;;
    esac
}

pg_unquote() {
    local value="$1"
    local dq='"'
    local sq="'"
    value="${value#"$dq"}"
    value="${value%"$dq"}"
    value="${value#"$sq"}"
    value="${value%"$sq"}"
    printf '%s' "$value"
}

pg_yaml_scalar() {
    local file="$1"
    local key="$2"
    local fallback="${3:-}"
    local line value
    if [ ! -r "$file" ]; then
        printf '%s' "$fallback"
        return 1
    fi
    while IFS= read -r line; do
        case "$line" in
            "$key":*)
                value=$(pg_trim "$(pg_strip_comment "${line#*:}")")
                value=$(pg_unquote "$value")
                if [ -n "$value" ]; then
                    printf '%s' "$value"
                    return 0
                fi
                ;;
        esac
    done < "$file"
    printf '%s' "$fallback"
    return 1
}

pg_yaml_list() {
    local file="$1"
    local key="$2"
    local line value in_block=0
    if [ ! -r "$file" ]; then
        return 1
    fi
    while IFS= read -r line; do
        if [ "$in_block" -eq 0 ]; then
            case "$line" in
                "$key":*) in_block=1 ;;
            esac
            continue
        fi
        case "$line" in
            "  - "*|"- "*)
                value=$(pg_trim "$(pg_strip_comment "${line#*- }")")
                value=$(pg_unquote "$value")
                if [ -n "$value" ]; then
                    printf '%s\n' "$value"
                fi
                ;;
            ""|"#"*) continue ;;
            *) break ;;
        esac
    done < "$file"
}

pg_ignored() {
    local entry="$1"
    shift
    local pattern
    for pattern in "$@"; do
        # shellcheck disable=SC2254
        case "$entry" in $pattern) return 0 ;;
        esac
    done
    return 1
}

filter_ignored() {
    local raw="$1"
    local entry out="" count=0
    local IFS=':'
    for entry in $raw; do
        entry=$(pg_trim "$entry")
        [ -z "$entry" ] && continue
        if [ "${#PG_IGNORE[@]}" -gt 0 ] && pg_ignored "$entry" "${PG_IGNORE[@]}"; then
            continue
        fi
        if [ -z "$out" ]; then
            out="$entry"
        else
            out="$out:$entry"
        fi
        count=$((count + 1))
    done
    PG_RESULT="$out"
    PG_FILTERED=$count
    return 0
}

pg_dedupe() {
    local raw="$1"
    local entry item out="" kept=0 dropped=0 found
    local -a seen=()
    local IFS=':'
    for entry in $raw; do
        entry=$(pg_trim "$entry")
        [ -z "$entry" ] && continue
        found=0
        for item in "${seen[@]}"; do
            if [ "$item" = "$entry" ]; then
                found=1
                break
            fi
        done
        if [ "$found" -eq 1 ]; then
            dropped=$((dropped + 1))
            continue
        fi
        seen+=("$entry")
        kept=$((kept + 1))
    done
    for item in "${seen[@]}"; do
        if [ -z "$out" ]; then
            out="$item"
        else
            out="$out:$item"
        fi
    done
    PG_RESULT="$out"
    PG_KEPT=$kept
    PG_DROPPED=$dropped
    return 0
}

pg_missing_dirs() {
    local raw="$1"
    local entry
    local IFS=':'
    for entry in $raw; do
        entry=$(pg_trim "$entry")
        [ -z "$entry" ] && continue
        if [ ! -d "$entry" ]; then
            printf '%s\n' "$entry"
        fi
    done
}
