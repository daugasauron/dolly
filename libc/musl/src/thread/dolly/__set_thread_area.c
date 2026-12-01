#include "pthread_impl.h"

_Thread_local uintptr_t __dolly_thread_pointer;

int __set_thread_area(void *pointer)
{
	__dolly_thread_pointer = (uintptr_t)pointer;
	return 0;
}
