/* A process starts here (crt/dolly/crt1.c): its thread-local storage, the
 * signal state exec or spawn left it, then its arguments and environment laid
 * out as musl's __libc_start_main reads them from a Linux stack. */
#include <elf.h>
#include <limits.h>
#include <string.h>
#include "atomic.h"
#include "dolly.h"
#include "libc.h"

void __wasm_init_tls(void *);
void __wasm_call_ctors(void);
int __libc_start_main(int (*)(int, char **, char **), int, char **, void (*)(void), void (*)(void),
                      void (*)(void));

hidden int __dolly_argument_count;
hidden char **__dolly_arguments;
static int (*program_main)(void);

/* musl's _init, which runs the constructors. */
void _init(void)
{
	__wasm_call_ctors();
}

static int call_main(int argc, char **argv, char **envp)
{
	return program_main();
}

/* Through the gate: a signal sent to the process before it read its
 * arguments (SIGWINCH from a terminal's resize, to every process holding the
 * terminal) fails the call with EINTR until the process has taken it. */
static uint64_t strings_size(uint32_t operation, uint32_t *count)
{
	dolly_process_vector_sizes sizes = {0};
	if (dolly_process_call(operation, NULL, 0, &sizes, sizeof(sizes)) != sizeof(sizes)) a_crash();
	*count = sizes.count;
	return sizes.bytes;
}

/* COUNT strings into SLOT, then a null pointer; returns the slot after it. */
static char **strings(uint32_t operation, char *bytes, uint64_t size, uint32_t count, char **slot)
{
	if (dolly_process_call(operation, NULL, 0, bytes, size) != (int64_t)size) a_crash();
	for (uint32_t index = 0; index < count; ++index, bytes += strlen(bytes) + 1) *slot++ = bytes;
	*slot++ = NULL;
	return slot;
}

_Noreturn void __dolly_start(int (*main)(void))
{
	__wasm_init_tls(__builtin_wasm_tls_base());
	/* What exec carried over, before a call a pending signal could interrupt. */
	__dolly_signal_start();
	__dolly_start_clocks();
	uint32_t argument_count, environment_count;
	const uint64_t argument_bytes = strings_size(DOLLY_PROCESS_ARGUMENT_SIZES, &argument_count);
	const uint64_t environment_bytes = strings_size(DOLLY_PROCESS_ENVIRONMENT_SIZES, &environment_count);
	char *bytes = __builtin_alloca(argument_bytes + environment_bytes);
	/* argv, NULL, envp, NULL, then the auxiliary vector: the page size. */
	char **vector = __builtin_alloca((argument_count + environment_count + 6) * sizeof(char *));
	char **slot = strings(DOLLY_PROCESS_ARGUMENTS, bytes, argument_bytes, argument_count, vector);
	slot = strings(DOLLY_PROCESS_ENVIRONMENT, bytes + argument_bytes, environment_bytes, environment_count, slot);
	slot[0] = (char *)AT_PAGESZ;
	slot[1] = (char *)PAGESIZE;
	slot[2] = slot[3] = NULL;
	__dolly_argument_count = argument_count;
	__dolly_arguments = vector;
	program_main = main;
	__libc_start_main(call_main, argument_count, vector, 0, 0, 0);
	__builtin_trap();
}
