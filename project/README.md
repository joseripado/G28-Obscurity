# G28 Obscurity — Live Demo Guide

This educational Brainfuck-derived virtual machine demonstrates how runtime
changes to shared code/data memory can be observed and checked. The interpreter
is implemented in C; `run_demo.sh` compiles it and runs the experiments.

## Requirements

- Bash
- GCC (`build-essential` on Ubuntu)
- Coreutils (`sha256sum`, `cmp`, and `od`) and `grep`
- Optional external baseline: the `bf` package

On Ubuntu, install the required compiler and utilities with:

```bash
sudo apt update
sudo apt install build-essential coreutils grep
```

## Run the complete demonstration

From this directory:

```bash
./run_demo.sh
```

This compiles a fresh interpreter into a temporary directory, runs the
experiments in order, and saves the verified runtime memory snapshots to
`results/original.smbf` and `results/modified.smbf`. The temporary executable
is removed when the command exits.

Useful focused commands:

```bash
./run_demo.sh hello   # conventional Brainfuck baseline
./run_demo.sh modify  # self-modification, trace, and integrity check
./run_demo.sh trace   # same trace with the legacy focused command
./run_demo.sh test    # automated behavior and error-handling checks
```

The focused `trace` command also writes `results/trace_snapshot.smbf` for
compatibility with the earlier runner.

## What to expect

### 1. Conventional Brainfuck

`programs/hello_world.bf` runs and prints:

```text
Hello World!
```

The runner checks the actual output against the expected line before showing
it. This is the conventional behavior baseline.

### 2. Self-modifying execution

The initial instruction sequence is `<+.`. The trace shows each step, the
program counter (PC), the data pointer (PTR), and code-memory bytes:

1. `<` moves PTR from data cell `0` to code address `-1`.
2. `+` increments the byte at that address from `0x2E` (`.`) to `0x2F` (`/`).
3. The next fetch sees `/`. It is not a Brainfuck instruction, so this VM treats
   it as a no-op. No `.` instruction executes and the program produces no
   output.

Trailing CR/LF line endings in program files are excluded from the loaded code
memory. This keeps the final instruction at address `-1` even when the source
file ends with a newline.

### 3. Runtime integrity verification

The VM captures the initial code-memory snapshot after loading and the final
snapshot after execution. For `<+.` the expected bytes are:

```text
Original:  3c 2b 2e
Modified:  3c 2b 2f
Changed:   logical address -1, 0x2E ('.') -> 0x2F ('/')
```

The runner hashes those captured snapshots with SHA-256, checks that the
snapshots differ, and prints the current digests. Digests are calculated at
runtime; no digest is hardcoded. A hash detects a difference only when compared
against a trusted reference; it does not prevent modification.

### 4. Conventional interpreter comparison

The optional external baseline is **`bf`**, the fast Brainfuck interpreter
distributed in Ubuntu's `universe` archive. The audited Ubuntu package was
`20041219ubuntu7`; package versions can differ on other distributions. Install
it on Ubuntu with:

```bash
sudo apt install bf
```

The package depends on `libc6` and `libslang2` (which apt resolves). When `bf`
is on `PATH`, the runner executes the same `hello_world.bf` file and compares
its output byte-for-byte with this VM. If it is unavailable, the runner says
that the external run was **not performed** and presents the execution-model
comparison only; it does not claim an external match.

The model difference is shared code/data memory in this SMBF-style VM versus
conventional Brainfuck's instruction stream and separate data tape. Ordinary
Brainfuck has no instruction to rewrite its own program.

## Testing and recovery

Run the automated checks with:

```bash
./run_demo.sh test
bash -n run_demo.sh
git diff --check
```

The test command checks Hello World output, trace positions, original/final
memory snapshots, the exact `.` → `/` byte change, absence of self-modifying
program output, snapshot hashes, and clear errors for a missing program,
unmatched bracket, invalid option value, missing option argument, and
instruction limit.

If compilation or a required command fails, install the missing dependency
using the commands above and rerun `./run_demo.sh test`. If the external
comparison is desired, install `bf` and rerun the complete demo. The demo
rebuilds the interpreter and regenerates the result snapshots after successful
verification; do not edit the generated snapshots by hand.

## Connection to the presentation

- **Conventional Brainfuck:** establishes the normal execution baseline.
- **Self-modifying trace:** illustrates fetch/decode/execute and how dynamic
  analysis reveals a runtime code change that a source-only view misses.
- **Snapshot and SHA-256 comparison:** demonstrates integrity monitoring using
  actual pre- and post-execution memory rather than the unchanged source file.
- **External interpreter / model comparison:** separates conventional
  Brainfuck behavior from the shared-memory extension being demonstrated.

## Project layout

- `src/smbf_viz.c` — interpreter, execution trace, and memory snapshots.
- `programs/` — conventional and self-modifying examples.
- `results/` — snapshots generated by a successful complete demo.
- `run_demo.sh` — build, experiment, comparison, and test entry point.
