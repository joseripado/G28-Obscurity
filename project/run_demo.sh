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

for dependency in gcc sha256sum cmp od grep awk wc; do
    if ! command -v "$dependency" >/dev/null 2>&1; then
        printf 'ERROR: required dependency "%s" is missing.\n' \
            "$dependency" >&2
        if [[ "$dependency" == gcc ]]; then
            printf 'Install it with: sudo apt install build-essential\n' >&2
        else
            printf 'Install core utilities with: sudo apt install coreutils grep gawk\n' >&2
        fi
        exit 1
    fi
done

TEMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/g28-obscurity.XXXXXX")"
trap 'rm -rf -- "$TEMP_DIR"' EXIT
BIN="$TEMP_DIR/smbf_viz"
HELLO="$ROOT/programs/hello_world.bf"
PASSWORD_BF="$ROOT/programs/password.bf"
SELF_MODIFY="$ROOT/programs/self_modify.smbf"
PASSWORD='PASSWORD123'
ORIGINAL="$TEMP_DIR/original.smbf"
MODIFIED="$TEMP_DIR/modified.smbf"
TRACE="$TEMP_DIR/trace.txt"
SOURCE_CONTENTS="$(cat "$SELF_MODIFY")"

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

run_hello() {
    printf '\n== Experiment 1: conventional Brainfuck ==\n'
    printf 'Program: programs/hello_world.bf\n'
    capture_hello
    printf 'Actual output:\n'
    cat "$TEMP_DIR/hello.txt"
    printf 'Output check: PASS\n'
}

run_conventional_password() {
    printf '\n== Experiment 2: conventional Brainfuck password ==\n'
    printf 'Program: programs/password.bf\n'

    if ! grep -Fq "$PASSWORD" "$PASSWORD_BF"; then
        printf 'ERROR: password is missing from the Brainfuck source comment.\n' >&2
        return 1
    fi
    if ! command -v bf >/dev/null 2>&1; then
        printf 'External test: NOT PERFORMED (bf is not installed).\n'
        return 0
    fi

    printf '%s\n' "$PASSWORD" > "$TEMP_DIR/expected-password.txt"
    if ! bf "$PASSWORD_BF" > "$TEMP_DIR/password-output.txt"; then
        printf 'ERROR: external Brainfuck interpreter failed.\n' >&2
        return 1
    fi
    if ! cmp -s "$TEMP_DIR/expected-password.txt" \
        "$TEMP_DIR/password-output.txt"; then
        printf 'ERROR: external Brainfuck output did not match PASSWORD123 plus newline.\n' >&2
        return 1
    fi
    printf 'Actual output from bf:\n'
    cat "$TEMP_DIR/password-output.txt"
    printf 'External Brainfuck output check: PASS\n'
}

build_expected_source() {
    local prefix='<<<<<<<<<<<'
    local index

    for ((index = 0; index < 10; index++)); do
        prefix+='[-]>'
    done
    prefix+='[-]'

    EXPECTED_SOURCE="${prefix}${PASSWORD}"
}

verify_source_layout() {
    local source_size

    build_expected_source
    SOURCE_CONTENTS="$(cat "$SELF_MODIFY")"
    source_size="$(wc -c < "$SELF_MODIFY")"

    if [[ "$SOURCE_CONTENTS" != "$EXPECTED_SOURCE" ]]; then
        printf 'ERROR: self-modifying source must contain 11 left moves, 11 clear loops, and the final password suffix.\n' >&2
        return 1
    fi
    if [[ "$source_size" -ne $((${#EXPECTED_SOURCE} + 1)) ]]; then
        printf 'ERROR: self-modifying source must end with exactly one LF byte.\n' >&2
        return 1
    fi
    if ! grep -Fq "$PASSWORD" "$SELF_MODIFY"; then
        printf 'ERROR: password is missing from self-modifying source.\n' >&2
        return 1
    fi
}

read_snapshot_bytes() {
    local file="$1"
    local -n result="$2"
    local line
    local -a line_bytes

    result=()
    while IFS= read -r line; do
        read -r -a line_bytes <<< "$line"
        result+=("${line_bytes[@]}")
    done < <(od -An -v -tx1 "$file")
}

capture_self_modify() {
    local initial_check="$TEMP_DIR/initial-check.smbf"
    local final_check="$TEMP_DIR/final-check.smbf"

    if ! "$BIN" --trace \
        --original-snapshot "$ORIGINAL" \
        --snapshot "$MODIFIED" \
        "$SELF_MODIFY" > "$TRACE"; then
        printf 'ERROR: self-modifying program failed.\n' >&2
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
    if ! cmp -s "$ORIGINAL" "$initial_check" ||
       ! cmp -s "$MODIFIED" "$final_check"; then
        printf 'ERROR: traced and untraced runtime snapshots differ.\n' >&2
        return 1
    fi
}

verify_snapshots() {
    local -a original_bytes
    local -a modified_bytes
    local -a password_bytes
    local length
    local password_start
    local index
    local changed=0

    printf '%s' "$EXPECTED_SOURCE" > "$TEMP_DIR/expected-original.smbf"
    if ! cmp -s "$TEMP_DIR/expected-original.smbf" "$ORIGINAL"; then
        printf 'ERROR: original runtime snapshot does not match loaded source memory.\n' >&2
        return 1
    fi

    read_snapshot_bytes "$ORIGINAL" original_bytes
    read_snapshot_bytes "$MODIFIED" modified_bytes
    read -r -a password_bytes <<< \
        "$(printf '%s' "$PASSWORD" | od -An -v -tx1)"
    length="${#original_bytes[@]}"
    password_start=$((length - ${#password_bytes[@]}))

    if [[ "$length" -ne "${#modified_bytes[@]}" ||
          "${#password_bytes[@]}" -ne 11 ]]; then
        printf 'ERROR: runtime snapshot lengths do not match the password layout.\n' >&2
        return 1
    fi

    for ((index = 0; index < length; index++)); do
        if ((index < password_start)); then
            if [[ "${original_bytes[index]}" != "${modified_bytes[index]}" ]]; then
                printf 'ERROR: unexpected modification outside password memory at address %d.\n' \
                    "$((index - length))" >&2
                return 1
            fi
            continue
        fi

        if [[ "${original_bytes[index]}" != \
              "${password_bytes[index - password_start]}" ]]; then
            printf 'ERROR: original snapshot password byte mismatch at address %d.\n' \
                "$((index - length))" >&2
            return 1
        fi
        if [[ "${modified_bytes[index]}" != 00 ]]; then
            printf 'ERROR: password byte was not cleared at address %d.\n' \
                "$((index - length))" >&2
            return 1
        fi
        if [[ "${original_bytes[index]}" != "${modified_bytes[index]}" ]]; then
            changed=$((changed + 1))
        fi
    done

    if [[ "$changed" -ne 11 ]] || cmp -s "$ORIGINAL" "$MODIFIED"; then
        printf 'ERROR: expected eleven password bytes to change in runtime memory.\n' >&2
        return 1
    fi

    VERIFIED_ORIGINAL_BYTES=("${original_bytes[@]}")
    VERIFIED_MODIFIED_BYTES=("${modified_bytes[@]}")
    VERIFIED_PASSWORD_START="$password_start"
    VERIFIED_CHANGED="$changed"
}

publish_snapshots() {
    mkdir -p "$ROOT/results"
    cp -- "$ORIGINAL" "$ROOT/results/original.smbf"
    cp -- "$MODIFIED" "$ROOT/results/modified.smbf"
    if ! cmp -s "$ORIGINAL" "$ROOT/results/original.smbf" ||
       ! cmp -s "$MODIFIED" "$ROOT/results/modified.smbf"; then
        printf 'ERROR: published snapshots do not match runtime snapshots.\n' >&2
        return 1
    fi
}

show_trace_summary() {
    awk '
        function emit() {
            if (step == "") return
            ptr = step
            sub(/^.*PTR=/, "", ptr)
            sub(/[^0-9-].*$/, "", ptr)

            if (index(instruction, "INSTRUCTION: 0x3C") == 1 ||
                index(instruction, "INSTRUCTION: 0x3E") == 1) {
                print step " | " instruction " | " data
            } else if (index(instruction, "INSTRUCTION: 0x5B") == 1 &&
                       data !~ /\(0\)$/ && !seen_clear[ptr]) {
                print step " | clear-loop entry | " data
                seen_clear[ptr] = 1
            } else if (index(instruction, "INSTRUCTION: 0x5D") == 1 &&
                       data ~ /\(0\)$/) {
                print step " | clear-loop exit | " data
            }
        }
        /^STEP / {
            emit()
            step = $0
            instruction = ""
            data = ""
        }
        /^INSTRUCTION:/ { instruction = $0 }
        /^DATA AT PTR:/ { data = $0 }
        END { emit() }
    ' "$TRACE"
}

run_self_modification() {
    local original_hash
    local modified_hash
    local index
    local character

    verify_source_layout
    cp -- "$SELF_MODIFY" "$TEMP_DIR/source.before"
    capture_self_modify
    if ! cmp -s "$TEMP_DIR/source.before" "$SELF_MODIFY"; then
        printf 'ERROR: interpreter modified the source file on disk.\n' >&2
        return 1
    fi
    verify_snapshots
    publish_snapshots

    printf '\n== Password self-modification ==\n'
    printf 'Original password: %s\n' "$PASSWORD"
    printf 'Source suffix: the final 11 code-memory bytes at addresses -11 through -1.\n'
    printf 'Execution trace excerpt (pointer moves and clear-loop boundaries):\n'
    show_trace_summary

    printf '\nRuntime memory modification:\n'
    for ((index = 0; index < 11; index++)); do
        character="${PASSWORD:index:1}"
        printf '  %s at address %d -> 0x%s\n' \
            "$character" \
            "$((index - 11))" \
            "${VERIFIED_MODIFIED_BYTES[VERIFIED_PASSWORD_START + index]}"
    done

    printf 'Modified password bytes:'
    for ((index = 0; index < 11; index++)); do
        printf ' %s' \
            "${VERIFIED_MODIFIED_BYTES[VERIFIED_PASSWORD_START + index]}"
    done
    printf '\n'
    printf 'Changed memory positions: %d\n' "$VERIFIED_CHANGED"

    original_hash="$(sha256sum "$ROOT/results/original.smbf")"
    modified_hash="$(sha256sum "$ROOT/results/modified.smbf")"
    original_hash="${original_hash%% *}"
    modified_hash="${modified_hash%% *}"
    printf 'Original SHA-256: %s\n' "$original_hash"
    printf 'Modified SHA-256: %s\n' "$modified_hash"
    if [[ "$original_hash" == "$modified_hash" ]]; then
        printf 'ERROR: runtime snapshot SHA-256 values unexpectedly match.\n' >&2
        return 1
    fi
    printf 'SHA-256 comparison: PASS\n'
    printf 'Source file unchanged: PASS\n'
    printf 'Snapshots published: results/original.smbf and results/modified.smbf\n'

    if [[ "$ACTION" == trace ]]; then
        cp -- "$MODIFIED" "$ROOT/results/trace_snapshot.smbf"
        printf 'Trace snapshot saved to results/trace_snapshot.smbf.\n'
    fi
}

run_comparison() {
    printf '\n== Conventional interpreter comparison ==\n'
    if command -v bf >/dev/null 2>&1; then
        if ! bf "$HELLO" > "$TEMP_DIR/external-hello.txt"; then
            printf 'ERROR: external interpreter "bf" failed on Hello World.\n' >&2
            return 1
        fi
        if ! cmp -s "$TEMP_DIR/hello.txt" "$TEMP_DIR/external-hello.txt"; then
            printf 'ERROR: external interpreter output differs from this VM.\n' >&2
            return 1
        fi
        printf 'Interpreter: bf\n'
        printf 'Hello World output comparison: PASS\n'
    else
        printf 'External Hello World comparison: NOT PERFORMED (bf is not installed).\n'
        printf 'Conventional Brainfuck uses an instruction stream and a separate data tape;\n'
        printf 'this VM uses shared code/data memory, so data operations can alter instructions.\n'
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
    local original_hash
    local modified_hash

    printf '\n== Automated reliability checks ==\n'
    capture_hello
    printf 'PASS: Hello World output\n'
    run_conventional_password
    if command -v bf >/dev/null 2>&1; then
        printf 'PASS: external bf prints PASSWORD123 with a final newline\n'
    fi

    verify_source_layout
    printf 'PASS: password source literal, 11 left moves, 11 clear loops, and final suffix\n'
    cp -- "$SELF_MODIFY" "$TEMP_DIR/source.before"

    capture_self_modify
    verify_snapshots
    printf 'PASS: original runtime snapshot holds PASSWORD123 at addresses -11 through -1\n'
    printf 'PASS: modified runtime snapshot holds eleven zero bytes at those addresses\n'
    printf 'PASS: exactly eleven password bytes changed; other code bytes are unchanged\n'
    if ! cmp -s "$TEMP_DIR/source.before" "$SELF_MODIFY"; then
        printf 'ERROR: source file changed during the first execution.\n' >&2
        return 1
    fi
    printf 'PASS: original source file remains unchanged\n'

    cp -- "$ORIGINAL" "$TEMP_DIR/first-original.smbf"
    cp -- "$MODIFIED" "$TEMP_DIR/first-modified.smbf"
    original_hash="$(sha256sum "$ORIGINAL")"
    modified_hash="$(sha256sum "$MODIFIED")"
    if [[ "${original_hash%% *}" == "${modified_hash%% *}" ]]; then
        printf 'ERROR: runtime snapshot SHA-256 values unexpectedly match.\n' >&2
        return 1
    fi
    printf 'PASS: original and modified runtime snapshot hashes differ\n'

    capture_self_modify
    verify_snapshots
    if ! cmp -s "$TEMP_DIR/first-original.smbf" "$ORIGINAL" ||
       ! cmp -s "$TEMP_DIR/first-modified.smbf" "$MODIFIED"; then
        printf 'ERROR: repeated execution did not reproduce identical snapshots.\n' >&2
        return 1
    fi
    if ! cmp -s "$TEMP_DIR/source.before" "$SELF_MODIFY"; then
        printf 'ERROR: source file changed during repeated execution.\n' >&2
        return 1
    fi
    printf 'PASS: repeated execution reproduces identical snapshots\n'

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
    hello)
        run_hello
        ;;
    modify|trace)
        run_self_modification
        ;;
    test)
        run_tests
        ;;
    all)
        run_hello
        run_conventional_password
        run_self_modification
        run_comparison
        ;;
esac
