/* What LLVM's WebAssembly setjmp lowering calls (-mllvm -wasm-enable-sjlj):
 * setjmp records the function invocation and the label to return to, and
 * longjmp throws the buffer as the __c_longjmp exception (c_longjmp.S), which
 * the invocation that recorded it catches and tests. */
#include <stdint.h>

struct jump_buffer {
	void *invocation;
	uint32_t label;
	struct { void *buffer; int value; } argument;
};

_Static_assert(sizeof(struct jump_buffer) <= 8 * sizeof(unsigned long), "it fits musl's __jmp_buf");

void __wasm_setjmp(void *buffer, uint32_t label, void *invocation)
{
	struct jump_buffer *jump = buffer;
	if (!label || !invocation) __builtin_trap();
	jump->invocation = invocation;
	jump->label = label;
}

uint32_t __wasm_setjmp_test(void *buffer, void *invocation)
{
	struct jump_buffer *jump = buffer;
	if (!jump->label || !invocation) __builtin_trap();
	return jump->invocation == invocation ? jump->label : 0;
}

_Noreturn void __wasm_longjmp(void *buffer, int value)
{
	struct jump_buffer *jump = buffer;
	jump->argument.buffer = buffer;
	jump->argument.value = value ? value : 1;
	__builtin_wasm_throw(1, &jump->argument);
}
