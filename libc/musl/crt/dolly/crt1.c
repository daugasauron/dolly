#include <stdint.h>

_Noreturn void __dolly_start(int (*)(void));
uintptr_t *__dolly_heap_break(void);
/* The program's main(void), or libc's call of its main(argc, argv)
 * (src/dolly/main_void.c): clang names the two forms apart on WebAssembly. */
int __main_void(void);

/* Where the heap's break is kept, which the page reads as the memory a
 * threaded program uses (abi/dolly-process-0.wat). */
__attribute__((export_name("dolly_heap_break"))) uintptr_t *dolly_heap_break(void)
{
	return __dolly_heap_break();
}

void _start(void)
{
	__dolly_start(__main_void);
}
