/* WebAssembly has no thread register: the pointer is a thread-local word. */
extern _Thread_local uintptr_t __dolly_thread_pointer;

static inline uintptr_t __get_tp()
{
	return __dolly_thread_pointer;
}

#define MC_PC __dolly_reserved
