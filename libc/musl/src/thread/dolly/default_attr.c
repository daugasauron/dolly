#include "pthread_impl.h"

/* A thread's stack is 2 MiB unless asked otherwise, as today; linear memory
 * has no page protection, so no thread has a guard (pthread_create refuses
 * one asked for). */
unsigned __default_stacksize = 2 << 20;
unsigned __default_guardsize = 0;
