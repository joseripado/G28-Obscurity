#define _POSIX_C_SOURCE 200809L

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdbool.h>
#include <time.h>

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

    printf("\n--------------------------------------\n");
    printf("STEP: %lu\n", vm->steps);
    printf("PC:   %ld\n", vm->pc);
    printf("PTR:  %ld\n", vm->ptr);
    printf("INSTRUCTION: '%c' (0x%02X)\n",
           instruction, instruction);
    printf("DATA: 0x%02X (%u)\n", data, data);

    if (vm->ptr >= vm->code_start &&
        vm->ptr <= vm->code_end) {
        printf("NOTICE: PTR IS INSIDE CODE MEMORY.\n");
    }

    printf("CODE: ");

    for (long i = vm->code_start; i <= vm->code_end; i++) {
        unsigned char value = read_memory(vm, i);

        if (i == vm->pc)
            printf("[PC:%02X] ", value);
        else if (i == vm->ptr)
            printf("[PTR:%02X] ", value);
        else
            printf("%02X ", value);
    }

    printf("\n");
    pause_ms(vm->delay_ms);
}

static void save_snapshot(VM *vm) {
    if (vm->snapshot == NULL) return;

    FILE *file = fopen(vm->snapshot, "wb");

    if (file == NULL) {
        perror("Cannot create snapshot");
        exit(EXIT_FAILURE);
    }

    for (long i = vm->code_start; i <= vm->code_end; i++) {
        fputc(read_memory(vm, i), file);
    }

    fclose(file);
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

    save_snapshot(vm);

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
        } else if (strcmp(argv[i], "--delay") == 0 && i + 1 < argc) {
            vm.delay_ms = (unsigned int)strtoul(argv[++i], NULL, 10);
        } else if (strcmp(argv[i], "--max-steps") == 0 && i + 1 < argc) {
            vm.max_steps = strtoul(argv[++i], NULL, 10);
        } else if (strcmp(argv[i], "--snapshot") == 0 && i + 1 < argc) {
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
            "[--snapshot FILE] program.smbf\n");
        return EXIT_FAILURE;
    }

    load_program(&vm, program);
    execute(&vm);

    return EXIT_SUCCESS;
}
