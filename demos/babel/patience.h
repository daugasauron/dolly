/* What Box3D's threads do while they wait for each other inside a step. Upstream spins, and gives its turn away with
 * sched_yield, which in Dolly returns at once: a browser has no such call. Where other work holds the processors, the
 * thread that is waited for then doesn't run until the waiting ones have used up their turns. So a thread that has spun
 * for some microseconds sleeps for some. */
#pragma once
#ifndef PATIENCE
#define PATIENCE 4096
#endif
static inline void b3Patience(void) {
  static _Thread_local unsigned spun;
  static int never;
  if (PATIENCE && ++spun % (PATIENCE + !PATIENCE) == 0) __builtin_wasm_memory_atomic_wait32(&never, 0, 20000);
}
