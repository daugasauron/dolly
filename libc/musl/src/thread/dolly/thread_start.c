/* threads@0 calls dolly_thread_start(tid, block) in a thread's new Worker:
 * the stack pointer is the block's first word, then __dolly_thread_main runs
 * (pthread_create.c). cc -pthread exports it, which links this member. C
 * cannot set the stack pointer, and Dolly's cc assembles no .S file, so the
 * function is module assembly, as upstream libunwind defines its tag. */
__asm__(
	".text\n"
	".globl dolly_thread_start\n"
	".globaltype __stack_pointer, i64\n"
	".functype __dolly_thread_main (i32, i64) -> (i64)\n"
	"dolly_thread_start:\n"
	"  .functype dolly_thread_start (i32, i64) -> (i64)\n"
	"  local.get 1\n"
	"  i64.load 0\n"
	"  global.set __stack_pointer\n"
	"  local.get 0\n"
	"  local.get 1\n"
	"  call __dolly_thread_main\n"
	"  end_function\n");
