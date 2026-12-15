/* The kernel's filesystem (kernel/fs.c) and what it reads of the kernel's memory. */
#ifndef DOLLY_KERNEL_FS_H
#define DOLLY_KERNEL_FS_H

#include <stddef.h>
#include <stdint.h>

/* The root as the kernel starts, with /dev and /tmp, and the kernel's standard streams as its
 * descriptors 0 to 2: 0 or a negative errno. */
int dolly_fs_start(void);
/* Whether a kernel descriptor reads a standard stream or the terminal (isatty). */
int dolly_fs_terminal(long descriptor);
/* The heap's break (kernel/sys.c), and the bytes malloc holds free below it (kernel/malloc.c). */
uintptr_t *dolly_kernel_heap_break(void);
size_t dolly_kernel_malloc_free(void);

#endif
