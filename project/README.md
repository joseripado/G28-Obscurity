# G28 Security - Self-Modifying Brainfuck

## Project objective

This project demonstrates self-modifying code through an
educational Brainfuck-derived virtual machine.

The interpreter is implemented in C. Bash automates compilation,
execution, experiments and SHA-256 comparisons.

## Requirements

- Linux or WSL Ubuntu
- GCC
- Bash
- sha256sum

Install GCC:

    sudo apt update
    sudo apt install build-essential

## Run the complete demonstration

    ./run_demo.sh

Individual demonstrations:

    ./run_demo.sh hello
    ./run_demo.sh modify
    ./run_demo.sh trace

## Structure

- src/smbf_viz.c: virtual machine and interpreter.
- programs/: example programs.
- build/: compiled executable.
- results/: generated snapshots and reports.
- run_demo.sh: demonstration automation.

## Memory model

The source code is loaded into negative logical memory positions.
The data pointer begins at position zero.

Both code and data use the same byte-addressable memory tape.
A data operation can therefore modify a byte containing a
future instruction.

## Security concepts

- Self-modifying code.
- Shared code/data memory.
- Fetch/decode/execute cycle.
- Runtime tracing.
- Static versus dynamic analysis.
- SHA-256 integrity comparison.

## Important limitation

This is an educational SMBF-style interpreter. It is not a
claim of compatibility with every historical SMBF dialect.

SHA-256 is a hash function, not encryption. A hash does not
prevent modification. Integrity checking requires comparison
against a trusted reference digest.
