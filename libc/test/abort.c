/* Ends by SIGABRT, its handler having run (libc/test/session.mjs: 134). */
#include <signal.h>
#include <stdlib.h>
#include <unistd.h>

static void handler(int signal_number)
{
	(void)write(2, "handled\n", 8);
}

int main(void)
{
	signal(SIGABRT, handler);
	abort();
}
