/* What the kernel's libc asks of the kernel beside its files (kernel/fs.c): the clocks and entropy
 * over the browser's imports (abi/dolly-browser-0.wat), the heap's break, and the start. musl's
 * other system calls fold to ENOSYS (libc/musl/arch/dolly/syscall_arch.h). */
#include <errno.h>
#include <stdint.h>
#include <string.h>
#include <sys/ioctl.h>
#include <time.h>

#include "fs.h"
#include "process-kernel.h"

/* Milliseconds: since the epoch, and since the runtime Worker started. */
DOLLY_BROWSER_IMPORT(dolly_clock_realtime) double dolly_clock_realtime(void);
DOLLY_BROWSER_IMPORT(dolly_clock_monotonic) double dolly_clock_monotonic(void);
/* At most 65536 bytes a call; zero or a negative errno. */
DOLLY_BROWSER_IMPORT(dolly_entropy) int dolly_entropy(uint8_t *bytes, uintptr_t length);
/* The kernel's memory grows by pages, in a Worker of the runtime's own and never in the one this
 * code runs in (host/runtime/runtime.mjs says why): the old size in pages, or -1. */
DOLLY_BROWSER_IMPORT(dolly_memory_grow) int64_t dolly_memory_grow(int64_t pages);

long __dolly_sys_clock_gettime(long clock, long time) {
  if (clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC) return -EINVAL;
  const double milliseconds = clock == CLOCK_REALTIME ? dolly_clock_realtime() : dolly_clock_monotonic();
  struct timespec *out = (struct timespec *)time;
  out->tv_sec = (time_t)(milliseconds / 1000);
  out->tv_nsec = (long)((milliseconds - (double)out->tv_sec * 1000) * 1e6);
  if (out->tv_nsec >= 1000000000) out->tv_sec++, out->tv_nsec -= 1000000000;
  if (out->tv_nsec < 0) out->tv_sec--, out->tv_nsec += 1000000000;
  return 0;
}

/* Date.now counts milliseconds; performance.now is clamped to microseconds or coarser. */
long __dolly_sys_clock_getres(long clock, long resolution) {
  if (clock != CLOCK_REALTIME && clock != CLOCK_MONOTONIC) return -EINVAL;
  if (resolution != 0) *(struct timespec *)resolution = (struct timespec){0, clock == CLOCK_REALTIME ? 1000000 : 1000};
  return 0;
}

long __dolly_sys_getrandom(long bytes, long length, long flags) {
  (void)flags;
  for (long done = 0; done < length;) {
    const long count = length - done < 65536 ? length - done : 65536;
    const int status = dolly_entropy((uint8_t *)bytes + done, (uintptr_t)count);
    if (status < 0) return status;
    done += count;
  }
  return length;
}

/* The kernel's standard streams are a terminal of 80 columns to its stdio, which then writes boot
 * text a line at a time. */
long __dolly_sys_ioctl(long descriptor, long request, long argument) {
  if (!dolly_fs_terminal(descriptor)) return -ENOTTY;
  if (request != TIOCGWINSZ) return -EINVAL;
  *(struct winsize *)argument = (struct winsize){.ws_row = 24, .ws_col = 80};
  return 0;
}

/* The kernel runs one call at a time: a lock is never waited for, and it has no signals, so
 * abort traps (raise fails). Its one thread is thread 1. */
long __dolly_sys_futex(long word, long operation, long value, long timeout, long word2, long value3) {
  (void)word, (void)operation, (void)value, (void)timeout, (void)word2, (void)value3;
  return 0;
}
long __dolly_sys_rt_sigprocmask(long how, long set, long old, long size) {
  (void)how, (void)set;
  if (old != 0) memset((void *)old, 0, (size_t)size);
  return 0;
}
long __dolly_sys_rt_sigaction(long signal, long action, long old, long size) {
  (void)signal, (void)action;
  if (old != 0) memset((void *)old, 0, (size_t)size);
  return 0;
}
long __dolly_sys_tkill(long thread, long signal) { (void)thread, (void)signal; return -ENOSYS; }
/* The kernel does not exit: musl's start, whose __init_libc it runs, names exit. */
_Noreturn void exit(int status) { (void)status; __builtin_trap(); }
_Noreturn void _Exit(int status) { (void)status; __builtin_trap(); }
long __dolly_sys_set_tid_address(long address) { (void)address; return 1; }
/* Only for the secure start a setuid program has, and thread-local storage beyond musl's own. */
long __dolly_sys_ppoll(long descriptors, long count, long timeout, long mask, long size) {
  (void)descriptors, (void)count, (void)timeout, (void)mask, (void)size;
  return -ENOSYS;
}
long __dolly_sys_mmap(long address, long length, long protection, long flags, long descriptor, long offset) {
  (void)address, (void)length, (void)protection, (void)flags, (void)descriptor, (void)offset;
  return -ENOMEM;
}

void dolly_kernel_notify(volatile void *address) {
  (void)__builtin_wasm_memory_atomic_notify((int *)address, UINT32_MAX);
}

extern unsigned char __heap_base;
static uintptr_t heap_break = (uintptr_t)&__heap_base;

uintptr_t *dolly_kernel_heap_break(void) { return &heap_break; }

/* INCREMENT bytes from the break, which only grows: the allocator's memory (kernel/malloc.c). */
void *__dolly_sbrk(intptr_t increment) {
  const uintptr_t page = 65536, have = __builtin_wasm_memory_size(0) * page, wanted = heap_break + increment;
  if (increment < 0 || wanted < heap_break ||
      (wanted > have && dolly_memory_grow((int64_t)((wanted - have + page - 1) / page)) < 0)) {
    errno = ENOMEM;
    return (void *)-1;
  }
  void *start = (void *)heap_break;
  heap_break = wanted;
  return start;
}

void __wasm_init_tls(void *);
void __wasm_call_ctors(void);
void __init_libc(char **environment, char *name);

/* The kernel's start, which the boot loader calls once: its thread-local storage, the libc (no
 * environment, the page size in its auxiliary vector), the root, then the constructors. */
void _initialize(void) {
  static char *vector[] = {NULL, (char *)6 /* AT_PAGESZ */, (char *)65536, NULL, NULL};
  static char name[] = "dolly";
  __wasm_init_tls(__builtin_wasm_tls_base());
  __init_libc(vector, name);
  if (dolly_fs_start() != 0) __builtin_trap();
  __wasm_call_ctors();
}
