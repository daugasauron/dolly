/* threads@0 calls dolly_thread_start(tid, block) in a thread's new Worker:
 * the stack pointer is the block's first word, then __dolly_thread_main runs
 * (pthread_create.c). cc -pthread exports it, which links this member. */
.text
.globl dolly_thread_start
.globaltype __stack_pointer, i64
.functype __dolly_thread_main (i32, i64) -> (i64)
dolly_thread_start:
  .functype dolly_thread_start (i32, i64) -> (i64)
  local.get 1
  i64.load 0
  global.set __stack_pointer
  local.get 0
  local.get 1
  call __dolly_thread_main
  end_function
