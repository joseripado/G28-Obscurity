#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

mkdir -p build results

command -v gcc >/dev/null 2>&1 || {
    echo "Install GCC: sudo apt install build-essential"
    exit 1
}

gcc -std=c11 -O2 -Wall -Wextra -pedantic \
    src/smbf_viz.c -o build/smbf_viz

case "${1:-all}" in

    hello)
        echo "DEMO 1 - HELLO WORLD"
        ./build/smbf_viz programs/hello_world.bf
        echo
        ;;

    modify)
        echo "DEMO - SELF-MODIFYING CODE"

        cp programs/self_modify.smbf results/original.smbf

        echo
        echo "ORIGINAL SHA-256:"
        sha256sum results/original.smbf

        echo
        echo "EXECUTION TRACE:"
        ./build/smbf_viz --trace \
            --snapshot results/modified.smbf \
            programs/self_modify.smbf

        echo
        echo "MODIFIED SHA-256:"
        sha256sum results/modified.smbf

        if cmp -s results/original.smbf results/modified.smbf; then
            echo "ERROR: No modification detected."
            exit 1
        fi

        echo
        echo "SUCCESS: Source modification detected."
        ;;

    trace)
        ./build/smbf_viz --trace --delay 150 \
            --snapshot results/trace_snapshot.smbf \
            programs/self_modify.smbf
        ;;

    all)
        echo "======================================"
        echo "G28 SECURITY - LIVE DEMONSTRATION"
        echo "======================================"

        echo
        echo "DEMO 1 - STANDARD BRAINFUCK"
        ./build/smbf_viz programs/hello_world.bf
        echo
        echo

        echo "DEMO 2 - SELF-MODIFYING CODE"
        cp programs/self_modify.smbf results/original.smbf

        echo "Original SHA-256:"
        sha256sum results/original.smbf

        ./build/smbf_viz --trace \
            --snapshot results/modified.smbf \
            programs/self_modify.smbf

        echo
        echo "Modified SHA-256:"
        sha256sum results/modified.smbf

        cmp -s results/original.smbf results/modified.smbf &&
            { echo "ERROR: Modification not detected."; exit 1; }

        echo
        echo "SUCCESS: Modification and hash difference verified."
        ;;

    *)
        echo "Usage: ./run_demo.sh [all|hello|modify|trace]"
        exit 1
        ;;
esac
