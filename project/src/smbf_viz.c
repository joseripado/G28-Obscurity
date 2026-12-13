#define _POSIX_C_SOURCE 200809L

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <time.h>
#include <errno.h>
#include <limits.h>

#define TAPE_SIZE 65536
#define ORIGIN (TAPE_SIZE / 2)

typedef struct {
    unsigned char tape[TAPE_SIZE];
    long pc;
    long ptr;
    long code_start;
    long code_end;
    unsigned long steps;
    unsigned long max_steps;
    unsigned int delay_ms;
    bool trace;
    const char *original_snapshot;
    const char *snapshot;
} VM;

static void fail(const char *message) {
    fprintf(stderr, "Error: %s\n", message);
    exit(EXIT_FAILURE);
}

static long index_of(long position) {
    long index = ORIGIN + position;

    if (index < 0 || index >= TAPE_SIZE) {
        fail("Memory boundary exceeded.");
    }

    return index;
}

static unsigned char read_memory(VM *vm, long position) {
    return vm->tape[index_of(position)];
}

static void write_memory(VM *vm, long position, unsigned char value) {
    vm->tape[index_of(position)] = value;
}

static void pause_ms(unsigned int milliseconds) {
    if (milliseconds == 0) return;

    struct timespec delay = {
        .tv_sec = milliseconds / 1000,
        .tv_nsec = (long)(milliseconds % 1000) * 1000000L
    };

    nanosleep(&delay, NULL);
}


static long find_matching_bracket(
    VM *vm,
    long position,
    unsigned char opening,
    unsigned char closing,
    int direction
) {
    long depth = 1;

    for (long i = position + direction;
         i >= vm->code_start && i <= vm->code_end;
         i += direction) {

        unsigned char instruction = read_memory(vm, i);

        if (direction > 0) {
            if (instruction == opening) depth++;
            else if (instruction == closing) depth--;
        } else {
            if (instruction == closing) depth++;
            else if (instruction == opening) depth--;
        }

        if (depth == 0) return i;
    }

    fail("Unmatched loop bracket.");
    return position;
}

static void show_trace(VM *vm) {
    if (!vm->trace) return;

    unsigned char instruction = read_memory(vm, vm->pc);
    unsigned char data = read_memory(vm, vm->ptr);

    printf("\nSTEP %lu | PC=%ld | PTR=%ld\n",
           vm->steps, vm->pc, vm->ptr);
    if (instruction >= 0x20 && instruction <= 0x7E) {
        printf("INSTRUCTION: 0x%02X ('%c')\n",
               instruction, instruction);
    } else {
        printf("INSTRUCTION: 0x%02X (non-printable)\n", instruction);
    }
    printf("DATA AT PTR: 0x%02X (%u)\n", data, data);

    if (vm->ptr >= vm->code_start &&
        vm->ptr <= vm->code_end) {
        printf("NOTICE: PTR addresses code memory.\n");
    }

    printf("CODE MEMORY:");

    for (long i = vm->code_start; i <= vm->code_end; i++) {
        unsigned char value = read_memory(vm, i);

        printf(" %ld:%02X", i, value);
        if (i == vm->pc) printf("[PC]");
        if (i == vm->ptr) printf("[PTR]");
    }

    printf("\n");
    pause_ms(vm->delay_ms);
}

static void save_snapshot(VM *vm, const char *path) {
    if (path == NULL) return;

    FILE *file = fopen(path, "wb");
    if (file == NULL) {
        perror("Cannot create snapshot");
        exit(EXIT_FAILURE);
    }

    size_t length = (size_t)(vm->code_end - vm->code_start + 1);
    size_t index = (size_t)index_of(vm->code_start);

    if (fwrite(&vm->tape[index], 1, length, file) != length) {
        perror("Cannot write snapshot");
        (void)fclose(file);
        exit(EXIT_FAILURE);
    }

    if (fclose(file) != 0) {
        perror("Cannot close snapshot");
        exit(EXIT_FAILURE);
    }
}

static unsigned long parse_unsigned(const char *text, const char *option) {
    char *end = NULL;

    if (text[0] == '\0' || text[0] == '-') {
        fprintf(stderr, "Error: Invalid value for %s.\n", option);
        exit(EXIT_FAILURE);
    }

    errno = 0;
    unsigned long value = strtoul(text, &end, 10);
    if (errno == ERANGE || end == text || *end != '\0') {
        fprintf(stderr, "Error: Invalid value for %s.\n", option);
        exit(EXIT_FAILURE);
    }

    return value;
}

static void load_program(VM *vm, const char *filename) {
    FILE *file = fopen(filename, "rb");

    if (file == NULL) {
        perror("Cannot open program");
        exit(EXIT_FAILURE);
    }

    if (fseek(file, 0, SEEK_END) != 0)
        fail("Cannot seek program.");

    long length = ftell(file);

    while (length > 0) {
        if (fseek(file, length - 1, SEEK_SET) != 0)
            fail("Cannot seek program.");

        int value = fgetc(file);
        if (value != '\n' && value != '\r') break;
        length--;
    }

    if (length <= 0 || length >= ORIGIN)
        fail("Invalid program size.");

    rewind(file);

    vm->code_start = -length;
    vm->code_end = -1;
    vm->pc = vm->code_start;
    vm->ptr = 0;

    for (long i = 0; i < length; i++) {
        int value = fgetc(file);

        if (value == EOF)
            fail("Unexpected end of program.");

        write_memory(vm, vm->code_start + i,
                     (unsigned char)value);
    }

    fclose(file);
}

static void execute(VM *vm) {
    while (vm->pc <= vm->code_end) {
        if (vm->steps >= vm->max_steps)
            fail("Maximum instruction count reached.");

        unsigned char instruction = read_memory(vm, vm->pc);

        show_trace(vm);
        vm->steps++;

        switch (instruction) {
            case '>':
                vm->ptr++;
                (void)index_of(vm->ptr);
                break;

            case '<':
                vm->ptr--;
                (void)index_of(vm->ptr);
                break;

            case '+':
                write_memory(vm, vm->ptr,
                    (unsigned char)(read_memory(vm, vm->ptr) + 1));
                break;

            case '-':
                write_memory(vm, vm->ptr,
                    (unsigned char)(read_memory(vm, vm->ptr) - 1));
                break;

            case '.':
                putchar(read_memory(vm, vm->ptr));
                fflush(stdout);
                break;

            case ',':
            {
                int input = getchar();
                write_memory(vm, vm->ptr,
                    input == EOF ? 0 : (unsigned char)input);
                break;
            }

            case '[':
                if (read_memory(vm, vm->ptr) == 0) {
                    vm->pc = find_matching_bracket(
                        vm, vm->pc, '[', ']', 1);
                }
                break;

            case ']':
                if (read_memory(vm, vm->ptr) != 0) {
                    vm->pc = find_matching_bracket(
                        vm, vm->pc, '[', ']', -1);
                }
                break;

            default:
                /* Unknown bytes are treated as no-ops. */
                break;
        }

        vm->pc++;
    }

    save_snapshot(vm, vm->snapshot);

    if (vm->trace) {
        printf("\nEXECUTION FINISHED\n");
        printf("Steps: %lu\n", vm->steps);
        printf("Final PC: %ld\n", vm->pc);
        printf("Final PTR: %ld\n", vm->ptr);
    }
}

int main(int argc, char **argv) {
    VM vm = {0};

    vm.max_steps = 1000000;
    vm.trace = false;
    vm.delay_ms = 0;
    vm.snapshot = NULL;

    const char *program = NULL;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--trace") == 0) {
            vm.trace = true;
        } else if (strcmp(argv[i], "--delay") == 0) {
            if (i + 1 >= argc) fail("Missing value for --delay.");
            unsigned long delay = parse_unsigned(argv[++i], "--delay");
            if (delay > UINT_MAX) fail("Value for --delay is too large.");
            vm.delay_ms = (unsigned int)delay;
        } else if (strcmp(argv[i], "--max-steps") == 0) {
            if (i + 1 >= argc) fail("Missing value for --max-steps.");
            vm.max_steps = parse_unsigned(argv[++i], "--max-steps");
        } else if (strcmp(argv[i], "--original-snapshot") == 0) {
            if (i + 1 >= argc)
                fail("Missing value for --original-snapshot.");
            vm.original_snapshot = argv[++i];
        } else if (strcmp(argv[i], "--snapshot") == 0) {
            if (i + 1 >= argc) fail("Missing value for --snapshot.");
            vm.snapshot = argv[++i];
        } else if (argv[i][0] == '-') {
            fail("Unknown option.");
        } else if (program == NULL) {
            program = argv[i];
        } else {
            fail("Only one program can be executed.");
        }
    }

    if (program == NULL) {
        fprintf(stderr,
            "Usage: smbf_viz [--trace] [--delay MS] "
            "[--max-steps COUNT] [--original-snapshot FILE] "
            "[--snapshot FILE] program.smbf\n");
        return EXIT_FAILURE;
    }

    load_program(&vm, program);
    save_snapshot(&vm, vm.original_snapshot);
    execute(&vm);

    return EXIT_SUCCESS;
}
