/* The jumps: <setjmp.h> names longjmp and _longjmp dolly_longjmp, and makes
 * sigsetjmp a macro that calls dolly_sigsetjmp, then setjmp in the caller
 * (libc/setjmp.patch), since LLVM lowers only a call spelled setjmp. */
#include <setjmp.h>
#include <signal.h>
#include <string.h>
#include "../../dolly/dolly.h"

/* The jump itself, whatever <setjmp.h> makes of the name longjmp. */
_Noreturn void __dolly_jump(jmp_buf, int) __asm__("longjmp");

/* The mask stays as the handler had it, as on Linux. A jump out of a handler
 * counts as its end. */
_Noreturn void dolly_longjmp(jmp_buf environment, int value)
{
	__dolly_handler_finished();
	__dolly_jump(environment, value);
}

/* Whether siglongjmp restores the mask, and which, in the words musl's
 * jmp_buf keeps for that. */
int dolly_sigsetjmp(sigjmp_buf environment, int save)
{
	environment->__fl = save != 0;
	if (save) __dolly_signal_mask(SIG_BLOCK, NULL, (uint64_t *)environment->__ss);
	return 0;
}

_Noreturn void siglongjmp(sigjmp_buf environment, int value)
{
	__dolly_handler_finished();
	if (environment->__fl) __dolly_signal_mask(SIG_SETMASK, (const uint64_t *)environment->__ss, NULL);
	__dolly_jump(environment, value);
}
