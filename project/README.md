# G28 Obscurity — Password Self-Modification Demo

This educational demonstration contrasts ordinary Brainfuck execution with a
Brainfuck-derived C virtual machine that stores code and data in one memory
tape. It shows a visible password being printed by conventional Brainfuck and
then cleared from the VM's **runtime code-memory copy**.

## Requirements

- Bash
- GCC (`build-essential` on Ubuntu)
- Coreutils (`sha256sum`, `cmp`, `od`, `wc`) and `grep`, `awk`
- External conventional interpreter `bf` for the password-output check

On Ubuntu, install the tools with:

```bash
sudo apt update
sudo apt install build-essential coreutils grep gawk bf
```

The runner treats `bf` as optional so the other experiments remain usable
without it. When it is missing, the external password test is explicitly
reported as **not performed**.

## Run the demonstrations

From this directory:

```bash
./run_demo.sh hello
./run_demo.sh modify
./run_demo.sh trace
./run_demo.sh test
./run_demo.sh
```

- `hello` runs the existing conventional Hello World baseline.
- `modify` runs the self-modifying password experiment and publishes verified
  snapshots.
- `trace` runs the same experiment and also saves
  `results/trace_snapshot.smbf`.
- `test` checks outputs, memory bytes, source preservation, repeatability, and
  error handling.
- `all` runs Hello World, the conventional password program, self-modification,
  integrity checks, and the external Hello World comparison.

The runner compiles the C interpreter into a temporary directory on every
invocation. It never uses a stale checked-in executable.

## Stage 1 — conventional Brainfuck password

`programs/password.bf` visibly contains `PASSWORD123` in a comment. Conventional
Brainfuck interpreters recognize only `><+-.,[]` as instructions and ignore
the other comment characters, including the letters and digits in the
password. The actual Brainfuck instructions construct the ASCII values,
execute output instructions, and produce `PASSWORD123` followed by a newline.

Run it directly with:

```bash
bf programs/password.bf
```

The runner captures this external interpreter's output and checks it byte for
byte when `bf` is installed. It does not substitute a shell `printf` for the
Brainfuck execution.

## Stage 2 — self-modifying runtime password memory

`programs/self_modify.smbf` contains eleven `<` instructions, eleven `[-]`
clear loops (with ten `>` moves between adjacent password bytes), and
`PASSWORD123` as its final eleven source bytes before the trailing LF.
The runner validates this exact layout and the C interpreter trims trailing
CR/LF when loading the program.

The VM loads the source into negative logical memory addresses; the data
pointer begins at address `0`. Therefore, the final eleven bytes occupy
addresses `-11` through `-1`.

1. The eleven `<` instructions move the data pointer from `0` to `-11`.
2. Each `[-]` loop repeatedly subtracts one from its current byte until the
   byte reaches zero.
3. Ten `>` instructions move between the eleven password locations. The last
   clear leaves the pointer at `-1`.
4. The program counter subsequently reaches the now-zero password bytes; those
   bytes are unknown no-op instructions in this VM.

The runner executes with the VM's trace enabled. To keep terminal output
readable, it displays trace records for pointer movement and each clear
loop's entry and zero-valued exit; the complete trace is captured while the
program runs.

## Stage 3 — runtime snapshots and SHA-256

Before execution, the interpreter captures the loaded code-memory region in
`results/original.smbf`. After execution, it captures that same runtime region
in `results/modified.smbf`. The runner reads both snapshots and verifies:

- The original snapshot has the eleven ASCII password bytes at `-11` through
  `-1`.
- The modified snapshot has eleven `0x00` bytes at those addresses.
- Exactly those eleven bytes changed; all other code-memory bytes are
  unchanged.
- SHA-256 digests calculated from the snapshots differ.

Digest values are generated from each run's snapshots, not hardcoded. The
original source file is also compared before and after execution to verify that
it remains unchanged.

## Important security limitation

This experiment modifies only the VM's in-memory runtime copy. The original
source file still contains `PASSWORD123`, and `results/original.smbf` preserves
the initial memory state as evidence. This does **not** securely erase the
source file, terminal history, or any other copy of the password.

## Validation and recovery

Run:

```bash
bash -n run_demo.sh
./run_demo.sh hello
./run_demo.sh modify
./run_demo.sh test
./run_demo.sh
git diff --check
```

If `bf` is installed, also run `bf programs/password.bf` and verify the exact
output `PASSWORD123` followed by a newline. Without `bf`, the runner prints
that the external password test was not performed; install it with
`sudo apt install bf` and retry that check.

For missing compiler or utilities, install the required packages above and
rerun `./run_demo.sh test`. A failing snapshot, changed source, wrong output,
or nondeterministic repeat causes a clear nonzero failure rather than a
success-shaped fallback.
