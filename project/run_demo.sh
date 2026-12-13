#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

usage() {
    printf 'Usage: %s [all|hello|modify|trace|test]\n' "$0"
}

ACTION="${1:-all}"
if [[ $# -gt 1 ]]; then
    usage >&2
    exit 2
fi

case "$ACTION" in
    all|hello|modify|trace|test) ;;
    -h|--help|help)
        usage
        exit 0
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac

on_error() {
    local status=$?
    printf 'ERROR: command failed near line %s (exit %s).\n' \
        "${BASH_LINENO[0]:-unknown}" "$status" >&2
    exit "$status"
}
trap on_error ERR

for dependency in gcc sha256sum cmp od grep; do
    if ! command -v "$dependency" >/dev/null 2>&1; then
        printf 'ERROR: required dependency "%s" is missing.\n' \
            "$dependency" >&2
        if [[ "$dependency" == gcc ]]; then
            printf 'Install it with: sudo apt install build-essential\n' >&2
        else
            printf 'Install core utilities with: sudo apt install coreutils grep\n' >&2
        fi
        exit 1
    fi
done

TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/g28-obscurity.XXXXXX")"
trap 'rm -rf -- "$TEMP_DIR"' EXIT
BIN="$TEMP_DIR/smbf_viz"
HELLO="$ROOT/programs/hello_world.bf"
SELF_MODIFY="$ROOT/programs/self_modify.smbf"
ORIGINAL="$TEMP_DIR/original.smbf"
MODIFIED="$TEMP_DIR/modified.smbf"
TRACE="$TEMP_DIR/trace.txt"

printf '== G28 Obscurity live demo ==\n'
printf 'Compiling the C interpreter...\n'
gcc -std=c11 -O2 -Wall -Wextra -pedantic \
    "$ROOT/src/smbf_viz.c" -o "$BIN"
printf 'Compilation: PASS\n'

capture_hello() {
    printf 'Hello World!\n' > "$TEMP_DIR/expected-hello.txt"
    if ! "$BIN" "$HELLO" > "$TEMP_DIR/hello.txt"; then
        printf 'ERROR: conventional Brainfuck program failed.\n' >&2
        return 1
    fi
    if ! cmp -s "$TEMP_DIR/expected-hello.txt" "$TEMP_DIR/hello.txt"; then
        printf 'ERROR: Hello World output did not match the expected output.\n' >&2
        return 1
    fi
}

capture_self_modify() {
    local -a trace_options=()
    local initial_check="$TEMP_DIR/initial-check.smbf"
    local final_check="$TEMP_DIR/final-check.smbf"

    if [[ "${1:-}" == delayed ]]; then
        trace_options=(--delay 150)
    fi

    if ! "$BIN" --trace "${trace_options[@]}" \
        --original-snapshot "$ORIGINAL" \
        --snapshot "$MODIFIED" \
        "$SELF_MODIFY" > "$TRACE"; then
        printf 'ERROR: self-modifying program failed.\n' >&2
        return 1
    fi

    if ! grep -Fq 'STEP 0 | PC=-3 | PTR=0' "$TRACE" ||
       ! grep -Fq 'STEP 1 | PC=-2 | PTR=-1' "$TRACE" ||
       ! grep -Fq "STEP 2 | PC=-1 | PTR=-1" "$TRACE" ||
       ! grep -Fq "INSTRUCTION: 0x2F ('/')" "$TRACE"; then
        printf 'ERROR: execution trace did not show the expected steps.\n' >&2
        return 1
    fi

    if ! "$BIN" --original-snapshot "$initial_check" \
        --snapshot "$final_check" "$SELF_MODIFY" \
        > "$TEMP_DIR/self-modify-output.txt"; then
        printf 'ERROR: self-modifying program failed without tracing.\n' >&2
        return 1
    fi
    if [[ -s "$TEMP_DIR/self-modify-output.txt" ]]; then
        printf 'ERROR: self-modifying program unexpectedly produced output.\n' >&2
        return 1
    fi
}

verify_snapshots() {
    local expected_original="$TEMP_DIR/expected-original.smbf"
    local expected_modified="$TEMP_DIR/expected-modified.smbf"
    printf '<+.' > "$expected_original"
    printf '<+/' > "$expected_modified"

    if ! cmp -s "$expected_original" "$ORIGINAL"; then
        printf 'ERROR: original runtime snapshot was not the expected code memory.\n' >&2
        return 1
    fi
    if ! cmp -s "$expected_modified" "$MODIFIED"; then
        printf 'ERROR: modified runtime snapshot did not contain the expected code change.\n' >&2
        return 1
    fi
    if cmp -s "$ORIGINAL" "$MODIFIED"; then
        printf 'ERROR: runtime snapshots unexpectedly match.\n' >&2
        return 1
    fi
}

publish_snapshots() {
    mkdir -p "$ROOT/results"
    cp -- "$ORIGINAL" "$ROOT/results/original.smbf"
    cp -- "$MODIFIED" "$ROOT/results/modified.smbf"
}

instruction_name() {
    case "$1" in
        2e) printf "'.'" ;;
        2f) printf "'/'" ;;
        *) printf 'byte 0x%s' "$1" ;;
    esac
}

print_snapshot_bytes() {
    local byte

    for byte in "$@"; do
        printf '0x%s ' "$byte"
    done
    printf '\n'
}

run_hello() {
    printf '\n== Experiment 1: conventional Brainfuck ==\n'
    printf 'Program: programs/hello_world.bf\n'
    capture_hello
    printf 'Actual output:\n'
    cat "$TEMP_DIR/hello.txt"
    printf 'Output check: PASS\n'
}

run_self_modification() {
    printf '\n== Experiment 2: self-modifying execution ==\n'
    printf 'Initial instructions: %s\n' "$(cat "$SELF_MODIFY")"
    if [[ "$ACTION" == trace ]]; then
        capture_self_modify delayed
    else
        capture_self_modify
    fi
    cat "$TRACE"
    printf '\nThe original final instruction "." is changed to "/".\n'
    printf 'The modified "/" is an unknown no-op; it does not produce output.\n'
}

run_integrity() {
    local -a original_bytes
    local -a modified_bytes
    local changed=0
    local original_hash_line
    local modified_hash_line
    local original_hash
    local modified_hash
    local index
    local logical_address

    verify_snapshots
    read -r -a original_bytes <<< "$(od -An -v -tx1 "$ORIGINAL")"
    read -r -a modified_bytes <<< "$(od -An -v -tx1 "$MODIFIED")"

    printf '\n== Experiment 3: runtime integrity verification ==\n'
    printf 'Original code-memory snapshot: '
    print_snapshot_bytes "${original_bytes[@]}"
    printf 'Modified code-memory snapshot: '
    print_snapshot_bytes "${modified_bytes[@]}"
    printf 'Changed memory positions:\n'

    for ((index = 0; index < ${#original_bytes[@]}; index++)); do
        if [[ "${original_bytes[index]}" != "${modified_bytes[index]}" ]]; then
            logical_address=$((index - ${#original_bytes[@]}))
            printf '  code offset %d (logical address %d): 0x%s (%s) -> 0x%s (%s)\n' \
                "$index" "$logical_address" \
                "${original_bytes[index]}" \
                "$(instruction_name "${original_bytes[index]}")" \
                "${modified_bytes[index]}" \
                "$(instruction_name "${modified_bytes[index]}")"
            changed=$((changed + 1))
        fi
    done

    if [[ "$changed" -ne 1 ]]; then
        printf 'ERROR: expected exactly one changed code-memory byte; found %d.\n' \
            "$changed" >&2
        return 1
    fi

    publish_snapshots
    original_hash_line="$(sha256sum "$ROOT/results/original.smbf")"
    modified_hash_line="$(sha256sum "$ROOT/results/modified.smbf")"
    original_hash="${original_hash_line%% *}"
    modified_hash="${modified_hash_line%% *}"

    printf 'Original SHA-256: %s\n' "$original_hash"
    printf 'Modified SHA-256: %s\n' "$modified_hash"
    if [[ "$original_hash" == "$modified_hash" ]]; then
        printf 'ERROR: snapshot hashes unexpectedly match.\n' >&2
        return 1
    fi
    printf 'Integrity comparison: PASS (runtime code memory changed)\n'
    printf 'Snapshots saved to results/original.smbf and results/modified.smbf.\n'

    if [[ "$ACTION" == trace ]]; then
        cp -- "$MODIFIED" "$ROOT/results/trace_snapshot.smbf"
        printf 'Trace snapshot saved to results/trace_snapshot.smbf.\n'
    fi
}

run_comparison() {
    printf '\n== Experiment 4: conventional interpreter baseline ==\n'
    if command -v bf >/dev/null 2>&1; then
        local version='version unavailable'
        local external_version
        if command -v dpkg-query >/dev/null 2>&1; then
            external_version="$(dpkg-query -W -f='${Version}' bf 2>/dev/null || true)"
            if [[ -n "$external_version" ]]; then
                version="$external_version"
            fi
        fi
        if ! bf "$HELLO" > "$TEMP_DIR/external-hello.txt"; then
            printf 'ERROR: external interpreter "bf" failed.\n' >&2
            return 1
        fi
        if ! cmp -s "$TEMP_DIR/hello.txt" "$TEMP_DIR/external-hello.txt"; then
            printf 'ERROR: external interpreter output differs from this VM.\n' >&2
            return 1
        fi
        printf 'Interpreter: bf (%s)\n' "$version"
        printf 'External output: '
        cat "$TEMP_DIR/external-hello.txt"
        printf 'Output comparison: PASS (matches this VM)\n'
    else
        printf 'External run: NOT PERFORMED (bf is not installed).\n'
        printf 'Optional Ubuntu baseline: sudo apt install bf\n'
        printf 'Model comparison: conventional Brainfuck treats the program as instructions\n'
        printf 'and data as a separate tape; this SMBF-style VM stores both in one tape,\n'
        printf 'so data operations can alter a future instruction at runtime.\n'
    fi
}

expect_failure() {
    local label="$1"
    local expected="$2"
    shift 2

    if "$@" > "$TEMP_DIR/error-stdout.txt" 2> "$TEMP_DIR/error-stderr.txt"; then
        printf 'ERROR: expected failure for %s, but the command succeeded.\n' \
            "$label" >&2
        return 1
    fi
    if ! grep -Fq "$expected" "$TEMP_DIR/error-stderr.txt"; then
        printf 'ERROR: %s failed without the expected diagnostic: %s\n' \
            "$label" "$expected" >&2
        cat "$TEMP_DIR/error-stderr.txt" >&2
        return 1
    fi
    printf 'PASS: %s reports an error clearly\n' "$label"
}

run_tests() {
    local unmatched="$TEMP_DIR/unmatched.smbf"
    local original_hash_line
    local modified_hash_line

    printf '\n== Automated reliability checks ==\n'
    capture_hello
    printf 'PASS: Hello World output\n'
    capture_self_modify
    printf 'PASS: execution trace includes PC, PTR, and modified instruction\n'
    verify_snapshots
    printf 'PASS: original and modified runtime snapshots\n'
    printf 'PASS: code-memory byte change is "." (0x2E) to "/" (0x2F)\n'
    original_hash_line="$(sha256sum "$ORIGINAL")"
    modified_hash_line="$(sha256sum "$MODIFIED")"
    if [[ "${original_hash_line%% *}" == "${modified_hash_line%% *}" ]]; then
        printf 'ERROR: runtime snapshot hashes unexpectedly match.\n' >&2
        return 1
    fi
    printf 'PASS: SHA-256 distinguishes the runtime snapshots\n'

    printf '[' > "$unmatched"
    expect_failure 'missing program' 'Cannot open program' \
        "$BIN" "$TEMP_DIR/no-such-program.smbf"
    expect_failure 'unmatched loop bracket' 'Unmatched loop bracket' \
        "$BIN" "$unmatched"
    expect_failure 'invalid delay value' 'Invalid value for --delay' \
        "$BIN" --delay invalid "$HELLO"
    expect_failure 'missing snapshot argument' 'Missing value for --snapshot' \
        "$BIN" --snapshot
    expect_failure 'maximum instruction limit' 'Maximum instruction count reached' \
        "$BIN" --max-steps 0 "$HELLO"
    printf 'Reliability checks: PASS\n'
}

case "$ACTION" in
    all)
        run_hello
        run_self_modification
        run_integrity
        run_comparison
        ;;
    hello)
        run_hello
        ;;
    modify|trace)
        run_self_modification
        run_integrity
        ;;
    test)
        run_tests
        ;;
esac
