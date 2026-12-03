/* A created thread's stack is the one pthread_create gave it. The main
 * thread's is the one the linker placed, __stack_low to __stack_high: musl
 * finds it by growing a mapping below the stack until mremap fails with other
 * than ENOMEM, which Dolly's never does, so the search did not end. */
#define _GNU_SOURCE
#include "pthread_impl.h"

extern unsigned char __stack_low[], __stack_high[];

int pthread_getattr_np(pthread_t t, pthread_attr_t *a)
{
	*a = (pthread_attr_t){0};
	a->_a_detach = t->detach_state >= DT_DETACHED;
	a->_a_guardsize = t->guard_size;
	if (t->stack) {
		a->_a_stackaddr = (uintptr_t)t->stack;
		a->_a_stacksize = t->stack_size;
	} else {
		a->_a_stackaddr = (uintptr_t)__stack_high;
		a->_a_stacksize = __stack_high - __stack_low;
	}
	return 0;
}
