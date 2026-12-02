#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MEMORY_SIZE 1024
#define MAX_STEPS 1000
#define OUTPUT_SIZE 4096

/*
 * Educational Malbolge-inspired ternary VM.
 * This is NOT a standards-compliant Malbolge interpreter.
 */

typedef struct {
    int memory[MEMORY_SIZE];
    int A;
    int C;
    int D;
    int steps;
    char output[OUTPUT_SIZE];
    int output_len;
} VM;

/* Mix two values using base-3 digits. */
int trit_op(int x, int y) {
    static const int table[3][3] = {
        {1, 0, 0},
        {1, 0, 2},
        {2, 2, 1}
    };

    int result = 0;
    int place = 1;

    for (int i = 0; i < 6; i++) {
        int a = x % 3;
        int b = y % 3;

        result += table[a][b] * place;

        x /= 3;
        y /= 3;
        place *= 3;
    }

    return result;
}

/* Mutate an executed memory cell. */
int xlat2(int value) {
    static const int translation[] = {
        1, 3, 5, 7, 9, 11, 13, 15,
        17, 19, 21, 23, 25, 27, 29, 31
    };

    return translation[value % 16];
}

int load_program(VM *vm, const char *filename) {
    FILE *file = fopen(filename, "r");

    if (!file) {
        perror("Cannot open secret.mb");
        return 0;
    }

    int value;
    int position = 0;

    while (fscanf(file, "%d", &value) == 1) {
        if (position >= MEMORY_SIZE ||
            value < 0 || value >= 729) {
            fprintf(stderr, "Invalid program cell.\n");
            fclose(file);
            return 0;
        }

        vm->memory[position++] = value;
    }

    fclose(file);

    if (position == 0) {
        fprintf(stderr, "Empty program.\n");
        return 0;
    }

    return 1;
}

void vm_step(VM *vm) {
    int instruction = vm->memory[vm->C];
    int old_cell = instruction;

    printf(
        "[STEP %03d] A=%03d C=%03d D=%03d "
        "INSTR=%03d ",
        vm->steps + 1,
        vm->A,
        vm->C,
        vm->D,
        instruction
    );

    /*
     * Educational instruction:
     * 100 = output the next memory cell.
     * 0   = halt.
     */
    if (instruction == 100) {
        if (vm->C + 1 >= MEMORY_SIZE) {
            printf("ERROR: memory boundary\n");
            vm->C = MEMORY_SIZE;
            return;
        }

        int value = vm->memory[vm->C + 1];

        if (value < 0 || value > 255) {
            printf("ERROR: invalid output\n");
            vm->C = MEMORY_SIZE;
            return;
        }

        if (vm->output_len >= OUTPUT_SIZE - 1) {
            printf("ERROR: output buffer full\n");
            vm->C = MEMORY_SIZE;
            return;
        }

        vm->A = value;
        vm->output[vm->output_len++] = (char)value;

        vm->memory[vm->C] = xlat2(instruction);

        printf(
            "OUTPUT='%c' CELL %03d -> %03d\n",
            value >= 32 && value <= 126 ? value : '.',
            old_cell,
            vm->memory[vm->C]
        );

        vm->C += 2;
        vm->D++;

    } else if (instruction == 0) {
        printf("HALT\n");
        vm->C = MEMORY_SIZE;

    } else {
        vm->memory[vm->C] =
            xlat2(trit_op(instruction, vm->A));

        printf(
            "MUTATION %03d -> %03d\n",
            old_cell,
            vm->memory[vm->C]
        );

        vm->C++;
    }

    vm->steps++;
}

void vm_run(VM *vm) {
    printf("\n--- VIRTUAL MACHINE EXECUTION ---\n\n");

    while (vm->C < MEMORY_SIZE &&
           vm->steps < MAX_STEPS) {
        if (vm->memory[vm->C] == 0) {
            vm_step(vm);
            break;
        }

        vm_step(vm);
    }

    vm->output[vm->output_len] = '\0';

    if (vm->steps >= MAX_STEPS) {
        printf("\n[WARNING] Maximum steps reached.\n");
    }

    printf("\n--- FINAL RESULTS ---\n");
    printf("Total steps : %d\n", vm->steps);
    printf("Register A  : %d\n", vm->A);
    printf("Pointer C   : %d\n", vm->C);
    printf("Pointer D   : %d\n", vm->D);

    printf("\nPROGRAM OUTPUT:\n");
    printf("------------------------------------------\n");
    printf("%s\n", vm->output);
    printf("------------------------------------------\n");
}

int main(int argc, char *argv[]) {
    if (argc != 2) {
        fprintf(stderr, "Usage: %s secret.mb\n", argv[0]);
        return EXIT_FAILURE;
    }

    VM vm = {0};

    if (!load_program(&vm, argv[1])) {
        return EXIT_FAILURE;
    }

    printf("[OK] Program loaded into memory.\n");
    printf("[OK] Memory cells: 1024\n");

    vm_run(&vm);

    return EXIT_SUCCESS;
}
