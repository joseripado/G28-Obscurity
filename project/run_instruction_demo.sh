#!/usr/bin/env bash

set -u

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)" || exit 1
cd "$ROOT" || exit 1

BIN="$ROOT/build/smbf_viz"
PROGRAM="$ROOT/programs/instruction_modify.smbf"
RESULTS="$ROOT/results"

TMP="$(mktemp -d)" || exit 1
trap 'rm -rf "$TMP"' EXIT

if [[ ! -x "$BIN" || ! -f "$PROGRAM" ]]; then
    echo "ERROR: Missing interpreter or program."
    echo "Run bash repair_project.sh first."
    exit 1
fi

mkdir -p "$RESULTS" || exit 1

if ! "$BIN" --trace \
    --original-snapshot "$TMP/original.smbf" \
    --snapshot "$TMP/modified.smbf" \
    "$PROGRAM" > "$TMP/trace.txt"; then

    echo "ERROR: Instruction experiment failed."
    exit 1
fi

original_hex="$(od -An -v -tx1 "$TMP/original.smbf" | tr -d ' \n')"
modified_hex="$(od -An -v -tx1 "$TMP/modified.smbf" | tr -d ' \n')"

if [[ "$original_hex" != "3c2b2e" ]]; then
    echo "ERROR: Original bytes are incorrect: $original_hex"
    exit 1
fi

if [[ "$modified_hex" != "3c2b2f" ]]; then
    echo "ERROR: Modified bytes are incorrect: $modified_hex"
    exit 1
fi

if ! cp "$TMP/original.smbf" "$RESULTS/instruction_original.smbf" ||
   ! cp "$TMP/modified.smbf" "$RESULTS/instruction_modified.smbf" ||
   ! cp "$TMP/trace.txt" "$RESULTS/instruction_trace.txt"; then

    echo "ERROR: Could not save evidence."
    exit 1
fi

echo "== Instruction self-modification: <+. =="

cat "$TMP/trace.txt"

echo
echo "Original bytes:  $original_hex"
echo "Modified bytes: $modified_hex"

echo "Original SHA-256:"
sha256sum "$TMP/original.smbf"

echo "Modified SHA-256:"
sha256sum "$TMP/modified.smbf"

echo "Instruction modification check: PASS"
