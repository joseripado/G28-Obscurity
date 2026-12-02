# Static-Leak Shield

An educational C and Bash project demonstrating static
inspection, ternary operations, memory mutation and runtime
output reconstruction.

## Requirements

- WSL2 / Ubuntu
- GCC
- Bash
- GNU strings

Install dependencies:

    sudo apt update
    sudo apt install build-essential binutils

## Run

    chmod +x run_demo.sh
    ./run_demo.sh

## Architecture

- `src/malbolge_vm.c`: educational virtual machine.
- `secret.mb`: numeric instruction and data cells.
- `run_demo.sh`: compilation, static inspection and execution.

## Secret message

The VM reconstructs a quote attributed to Alan Turing:

"We can only see a short distance ahead, but we can see plenty there that needs to be done."

The message is encoded as numerical instructions in `secret.mb`.