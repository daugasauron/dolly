/* Handlers, masks, the timer, restarts, SIGPIPE and jumps out of a handler. */
#define _GNU_SOURCE
#include <errno.h>
#include <setjmp.h>
#include <signal.h>
#include <string.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
#include "check.h"

static volatile sig_atomic_t received, alarms;
static int pipe_ends[2];
static sigjmp_buf jump;

static void count(int signal_number) { received = signal_number; }
static void on_alarm(int signal_number) { ++alarms; (void)write(pipe_ends[1], "!", 1); }
static void leave(int signal_number) { siglongjmp(jump, signal_number); }

static void handle(int signal_number, void (*handler)(int), int flags)
{
	struct sigaction action = {.sa_handler = handler, .sa_flags = flags};
	sigemptyset(&action.sa_mask);
	sigaction(signal_number, &action, NULL);
}

static void arm(long microseconds)
{
	const struct itimerval timer = {{0, 0}, {0, microseconds}};
	setitimer(ITIMER_REAL, &timer, NULL);
}

static int blocked(int signal_number)
{
	sigset_t mask;
	sigprocmask(SIG_BLOCK, NULL, &mask);
	return sigismember(&mask, signal_number);
}

int main(void)
{
	handle(SIGUSR1, count, 0);
	CHECK(raise(SIGUSR1) == 0 && received == SIGUSR1);
	received = 0;
	CHECK(kill(getpid(), SIGUSR1) == 0 && received == SIGUSR1);
	struct sigaction old;
	CHECK(sigaction(SIGUSR1, NULL, &old) == 0 && old.sa_handler == count);
	CHECK(sigaction(SIGKILL, &old, NULL) == -1 && errno == EINVAL);

	/* A blocked signal waits, pending, until the mask lets it through. */
	sigset_t mask, previous;
	sigemptyset(&mask);
	sigaddset(&mask, SIGUSR1);
	received = 0;
	CHECK(sigprocmask(SIG_BLOCK, &mask, &previous) == 0 && raise(SIGUSR1) == 0 && received == 0);
	sigset_t pending;
	CHECK(sigpending(&pending) == 0 && sigismember(&pending, SIGUSR1));
	CHECK(sigprocmask(SIG_SETMASK, &previous, NULL) == 0 && received == SIGUSR1);
	handle(SIGUSR2, SIG_IGN, 0);
	CHECK(raise(SIGUSR2) == 0);

	/* The timer interrupts a pause, a sleep, and a read unless SA_RESTART. */
	CHECK(pipe(pipe_ends) == 0);
	handle(SIGALRM, on_alarm, 0);
	arm(20000);
	CHECK(pause() == -1 && errno == EINTR && alarms == 1);
	char byte;
	CHECK(read(pipe_ends[0], &byte, 1) == 1);
	arm(20000);
	CHECK(read(pipe_ends[0], &byte, 1) == -1 && errno == EINTR && alarms == 2);
	CHECK(read(pipe_ends[0], &byte, 1) == 1);
	handle(SIGALRM, on_alarm, SA_RESTART);
	arm(20000);
	CHECK(read(pipe_ends[0], &byte, 1) == 1 && byte == '!' && alarms == 3);
	arm(20000);
	const struct timespec second = {1, 0};
	struct timespec left = {0, 0};
	CHECK(nanosleep(&second, &left) == -1 && errno == EINTR && left.tv_sec == 0 && left.tv_nsec > 0);
	CHECK(alarms == 4 && read(pipe_ends[0], &byte, 1) == 1);
	struct itimerval timer;
	CHECK(getitimer(ITIMER_REAL, &timer) == 0 && !timer.it_value.tv_sec && !timer.it_value.tv_usec);
	CHECK(alarm(100) == 0 && alarm(0) >= 99);

	/* A write nobody reads: SIGPIPE, then EPIPE. */
	handle(SIGPIPE, count, 0);
	received = 0;
	CHECK(close(pipe_ends[0]) == 0 && write(pipe_ends[1], "x", 1) == -1 && errno == EPIPE && received == SIGPIPE);
	handle(SIGPIPE, SIG_IGN, 0);
	CHECK(write(pipe_ends[1], "x", 1) == -1 && errno == EPIPE);

	/* A jump out of a handler; siglongjmp restores the mask sigsetjmp saw. */
	handle(SIGUSR1, leave, 0);
	CHECK(sigprocmask(SIG_BLOCK, &mask, NULL) == 0);
	const int jumped = sigsetjmp(jump, 1);
	if (!jumped) {
		CHECK(sigprocmask(SIG_UNBLOCK, &mask, NULL) == 0);
		raise(SIGUSR1);
		CHECK(!"the handler jumps");
	}
	CHECK(jumped == SIGUSR1 && blocked(SIGUSR1));
	CHECK(sigprocmask(SIG_UNBLOCK, &mask, NULL) == 0 && !blocked(SIGUSR1));
	handle(SIGUSR1, count, SA_RESETHAND);
	received = 0;
	CHECK(raise(SIGUSR1) == 0 && received == SIGUSR1 && sigaction(SIGUSR1, NULL, &old) == 0 && old.sa_handler == SIG_DFL);
	return failures != 0;
}
