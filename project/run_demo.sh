#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

GREEN='\033[0;32m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
RESET='\033[0m'

echo -e "${CYAN}"
echo "=============================================="
echo "       STATIC-LEAK SHIELD DEMONSTRATION"
echo "=============================================="
echo -e "${RESET}"

# Check dependencies
for tool in gcc strings grep; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo -e "${RED}[ERROR] Missing dependency: $tool${RESET}"
        exit 1
    fi
done

# ==========================================
# PHASE 1: COMPILATION
# ==========================================

echo -e "${YELLOW}[1/3] COMPILING C VIRTUAL MACHINE${RESET}"

gcc -std=c11 -Wall -Wextra -O0 \
    src/malbolge_vm.c -o malbolge_vm

echo -e "${GREEN}[OK] Compilation successful.${RESET}"

# ==========================================
# PHASE 2: STATIC ANALYSIS
# ==========================================

echo
echo -e "${YELLOW}[2/3] STATIC ANALYSIS${RESET}"

SECRET="STATIC-LEAK SHIELD DEMO ONLY"

echo "Checking secret.mb..."
echo

if strings secret.mb | grep -Fq "$SECRET"; then
    echo -e "${RED}[WARNING] Plaintext detected!${RESET}"
else
    echo -e "${GREEN}[OK] Plaintext message not found.${RESET}"
fi

echo
echo "Visible file contents:"
cat secret.mb

echo
echo "Checking compiled executable..."

if strings malbolge_vm | grep -Fq "$SECRET"; then
    echo -e "${RED}[WARNING] Plaintext detected in executable.${RESET}"
else
    echo -e "${GREEN}[OK] Demo message not found in executable.${RESET}"
fi

# ==========================================
# PHASE 3: RUNTIME EXECUTION
# ==========================================

echo
echo -e "${YELLOW}[3/3] RUNTIME EXECUTION${RESET}"

./malbolge_vm secret.mb

# ==========================================
# FINAL SUMMARY
# ==========================================

echo
echo -e "${CYAN}"
echo "=============================================="
echo "                 DEMO SUMMARY"
echo "=============================================="
echo -e "${RESET}"

echo "1. The source program stores numeric cells."
echo "2. The C VM interprets the instructions."
echo "3. Executed cells are modified in memory."
echo "4. The hidden message is reconstructed at runtime."

echo
echo -e "${GREEN}[DONE] Demonstration completed.${RESET}"

echo