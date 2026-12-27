/* The gate every operation passes: the process's one import, and the signals
 * that interrupt it. The kernel reports a signal by failing a call with EINTR;
 * the gate takes it, runs its handler and restarts or ends the call. The
 * signal state (dispositions, each thread's mask and pending set) is kept
 * here, as musl's rt_sig* system calls see it (signal.c). */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <string.h>
#include <dolly/sockets.h>
#include "dolly.h"
#include "ksigaction.h"
#include "lock.h"

#define BIT(signal_number) (1ull << ((signal_number) - 1))

_Static_assert(SIGHUP == DOLLY_PROCESS_SIGHUP && SIGINT == DOLLY_PROCESS_SIGINT &&
               SIGQUIT == DOLLY_PROCESS_SIGQUIT && SIGABRT == DOLLY_PROCESS_SIGABRT &&
               SIGKILL == DOLLY_PROCESS_SIGKILL && SIGUSR1 == DOLLY_PROCESS_SIGUSR1 &&
               SIGUSR2 == DOLLY_PROCESS_SIGUSR2 && SIGPIPE == DOLLY_PROCESS_SIGPIPE &&
               SIGALRM == DOLLY_PROCESS_SIGALRM && SIGTERM == DOLLY_PROCESS_SIGTERM &&
               SIGCHLD == DOLLY_PROCESS_SIGCHLD && SIGWINCH == DOLLY_PROCESS_SIGWINCH,
               "the contract's signal numbers");

static struct k_sigaction actions[_NSIG];
static _Thread_local uint64_t blocked, pending;
static volatile int action_lock[1];
/* What the kernel was last told of the dispositions. */
static dolly_process_signal_dispositions reported;
/* The signal the kernel has handed over. It delivers no other, and it ends
 * the process 500 ms after a terminating one, until it hears that this one's
 * handler is over. */
static _Thread_local int32_t taken;
/* A vfork child (src/process/dolly/vfork.c) runs in this process. Its signal
 * dispositions and mask are a shadow only a spawn reads; the parent's mask
 * blocks every signal until the child has ended. */
int __dolly_vfork_child;
static uint64_t child_ignored, child_default, child_blocked, parent_blocked;

static int is_ignored(const struct k_sigaction *action) { return action->handler == SIG_IGN; }
static int is_default(const struct k_sigaction *action) { return action->handler == SIG_DFL; }

static uint64_t action_mask(const struct k_sigaction *action)
{
	return action->mask[0] | (uint64_t)action->mask[1] << 32;
}

/* Every hand-over and its end pass here. */
static int64_t kernel_call(uint32_t operation, const void *request, uint64_t request_size,
                           void *response, uint64_t capacity)
{
	const int64_t result = __dolly_process_raw(operation, request, request_size, response, capacity);
	if (operation == DOLLY_PROCESS_INTERRUPT_POLL && result == sizeof(taken)) {
		int32_t number;
		memcpy(&number, response, sizeof(number));
		if (number) taken = number;
	}
	if (operation == DOLLY_PROCESS_SIGNAL_ACKNOWLEDGE) taken = 0;
	return result;
}

/* A handler is over when it returns and when a jump leaves it; the jump has
 * to say so, since it never comes back to the call that delivered. */
long __dolly_handler_finished(void)
{
	int32_t number = taken, remaining;
	if (!number) return sizeof(remaining);
	return kernel_call(DOLLY_PROCESS_SIGNAL_ACKNOWLEDGE, &number, sizeof(number),
	                   &remaining, sizeof(remaining));
}

/* The kernel acts on the dispositions of the signals it numbers: it discards
 * an ignored signal, reaps for an ignored SIGCHLD and ends a process by a
 * signal it does not handle. Told after each change, under action_lock: the
 * call is never interrupted, so no handler runs inside it. */
static int64_t report_dispositions(void)
{
	dolly_process_signal_dispositions dispositions = {0};
	for (int number = 1; number < 32; ++number) {
		if (is_ignored(&actions[number])) dispositions.ignored_signals |= 1u << number;
		else if (!is_default(&actions[number])) dispositions.handled_signals |= 1u << number;
	}
	if (!memcmp(&dispositions, &reported, sizeof(reported))) return 0;
	const int64_t result = __dolly_process_raw(DOLLY_PROCESS_SIGNAL_DISPOSITIONS,
	                                           &dispositions, sizeof(dispositions), NULL, 0);
	if (result == 0) reported = dispositions;
	return result;
}

/* The child's sigaction: the old action reads back as the shadow has it. */
static long child_action(int number, const struct k_sigaction *action, struct k_sigaction *previous)
{
	const int ignores = action && is_ignored(action);
	if (previous) {
		*previous = actions[number];
		if (child_ignored & BIT(number)) previous->handler = SIG_IGN;
		else if (child_default & BIT(number)) previous->handler = SIG_DFL;
	}
	if (action) {
		child_ignored &= ~BIT(number);
		child_default &= ~BIT(number);
		*(ignores ? &child_ignored : &child_default) |= BIT(number);
	}
	return 0;
}

long __dolly_signal_action(int signal_number, const struct k_sigaction *action,
                           struct k_sigaction *previous)
{
	if (signal_number < 1 || signal_number >= _NSIG ||
	    (action && (signal_number == SIGKILL || signal_number == SIGSTOP))) return -EINVAL;
	/* SA_ONSTACK uses the current stack when no alternate stack is set. No
	 * child stops, so SA_NOCLDSTOP is met by doing nothing. The flags are
	 * sigaction's int, which musl widens with its sign (SA_RESETHAND). */
	const unsigned known = SA_RESTART | SA_RESETHAND | SA_NODEFER | SA_SIGINFO | SA_ONSTACK | SA_NOCLDSTOP;
	if (action && ((unsigned)action->flags & ~known)) return -ENOTSUP;
	if (__dolly_vfork_child) return child_action(signal_number, action, previous);
	LOCK(action_lock);
	const struct k_sigaction kept = actions[signal_number];
	if (action) actions[signal_number] = *action;
	const int64_t result = report_dispositions();
	if (result < 0) actions[signal_number] = kept;
	else if (previous) *previous = kept;
	UNLOCK(action_lock);
	return result < 0 ? result : 0;
}

/* Runs the handlers of the pending signals the mask lets through: 2 when none
 * ran, 1 when every one that ran restarts calls (SA_RESTART), else 0. A signal
 * whose default ends the process ends it here. */
static int deliver_pending(void)
{
	const int saved_errno = errno;
	int restart = 2;
	for (int number = 1; number < _NSIG; ++number) {
		if (!(pending & BIT(number)) || (blocked & BIT(number))) continue;
		pending &= ~BIT(number);
		LOCK(action_lock);
		const struct k_sigaction action = actions[number];
		if (action.flags & SA_RESETHAND) {
			actions[number].handler = SIG_DFL;
			actions[number].flags &= ~SA_SIGINFO;
			report_dispositions();
		}
		UNLOCK(action_lock);
		if (is_ignored(&action)) continue;
		if (is_default(&action)) {
			if (number == SIGCHLD || number == SIGURG || number == SIGWINCH || number == SIGCONT) continue;
			if (number < 32 && ((DOLLY_PROCESS_SIGNAL_MASK >> number) & 1u)) __dolly_exit(128 + number, number);
			errno = saved_errno;
			return -1;
		}
		const uint64_t previous = blocked;
		blocked |= action_mask(&action);
		if (!(action.flags & SA_NODEFER)) blocked |= BIT(number);
		blocked &= ~(BIT(SIGKILL) | BIT(SIGSTOP));
		if (!(action.flags & SA_RESTART)) restart = 0;
		else if (restart == 2) restart = 1;
		if (action.flags & SA_SIGINFO) {
			siginfo_t information = {.si_signo = number, .si_code = SI_USER};
			((void (*)(int, siginfo_t *, void *))action.handler)(number, &information, NULL);
		} else action.handler(number);
		blocked = previous;
		number = 0; /* A handler may raise a signal again after restoring its disposition. */
	}
	errno = saved_errno;
	return restart;
}

long __dolly_raise(int signal_number)
{
	if (signal_number < 1 || signal_number >= _NSIG) return -EINVAL;
	if (signal_number == SIGKILL) __dolly_exit(128 + SIGKILL, SIGKILL);
	if (signal_number == SIGSTOP) return -ENOTSUP;
	pending |= BIT(signal_number);
	return deliver_pending() < 0 ? -ENOTSUP : 0;
}

/* The mask SET and HOW make of MASK. */
static uint64_t masked(int how, uint64_t mask, uint64_t set)
{
	mask = how == SIG_BLOCK ? mask | set : how == SIG_UNBLOCK ? mask & ~set : set;
	return mask & ~(BIT(SIGKILL) | BIT(SIGSTOP));
}

/* Returns deliver_pending's result. */
static int set_mask(int how, uint64_t set)
{
	blocked = masked(how, blocked, set);
	return deliver_pending();
}

void __dolly_vfork_signals(int begin)
{
	if (!begin) {
		set_mask(SIG_SETMASK, parent_blocked);
		return;
	}
	child_ignored = __dolly_signals_ignored();
	child_default = 0;
	child_blocked = parent_blocked = blocked;
	blocked = masked(SIG_SETMASK, 0, -1);
}

long __dolly_signal_mask(int how, const uint64_t *set, uint64_t *previous)
{
	if (set && how != SIG_BLOCK && how != SIG_UNBLOCK && how != SIG_SETMASK) return -EINVAL;
	if (__dolly_vfork_child) {
		const uint64_t kept = child_blocked;
		if (set) child_blocked = masked(how, child_blocked, *set);
		if (previous) *previous = kept;
		return 0;
	}
	const uint64_t kept = blocked;
	if (set && set_mask(how, *set) < 0) return -ENOTSUP;
	if (previous) *previous = kept;
	return 0;
}

uint64_t __dolly_signals_pending(void)
{
	return pending;
}

/* Sets the mask a wait runs with, as ppoll, pselect6 and rt_sigsuspend do:
 * -EINTR when a signal it unblocks was delivered at once. */
long __dolly_mask_swap(const uint64_t *mask, uint64_t *previous)
{
	if (__dolly_vfork_child) return __dolly_signal_mask(SIG_SETMASK, mask, previous);
	*previous = blocked;
	const int delivered = set_mask(SIG_SETMASK, *mask);
	return delivered < 0 ? -ENOTSUP : delivered < 2 ? -EINTR : 0;
}

/* Whether a call that failed with EINTR may have waited: Linux interrupts one
 * only while it waits, and libxcb, for one, ends its X connection on a writev
 * that fails with anything but EAGAIN. */
static int may_wait(uint32_t operation, const void *request)
{
	uint32_t descriptor;
	switch (operation) {
	case DOLLY_PROCESS_CLOCK_SLEEP:
		return 1;
	case DOLLY_PROCESS_WAIT:
		return !(((const dolly_process_wait_request *)request)->flags & DOLLY_PROCESS_WAIT_NONBLOCK);
	case DOLLY_PROCESS_FD_LOCK:
		return ((const dolly_process_fd_lock_request *)request)->flags & DOLLY_PROCESS_LOCK_WAIT;
	case DOLLY_PROCESS_FD_POLL: {
		/* A count (FIONREAD) is answered at once; poll itself Linux interrupts even with no time to wait. */
		const struct { dolly_process_poll_request header; dolly_process_poll_query first; } *poll = request;
		return !poll->header.count || !(poll->first.events & DOLLY_PROCESS_POLL_COUNT);
	}
	case DOLLY_PROCESS_FD_READ:
	case DOLLY_PROCESS_FD_WRITE:
		descriptor = ((const dolly_process_fd_io_request *)request)->descriptor;
		break;
	case DOLLY_SOCKET_SEND:
	case DOLLY_SOCKET_RECEIVE:
		if (((const dolly_socket_request *)request)->argument & DOLLY_SOCKET_DONTWAIT) return 0;
		/* fall through */
	case DOLLY_SOCKET_ACCEPT:
	case DOLLY_SOCKET_CONNECT:
		descriptor = ((const dolly_socket_request *)request)->descriptor;
		break;
	default:
		return 0;
	}
	const dolly_process_fd_request named = {descriptor, 0};
	dolly_process_fd_flags flags = {0};
	if (__dolly_process_raw(DOLLY_PROCESS_FD_GET_FLAGS, &named, sizeof(named), &flags, sizeof(flags)) == sizeof(flags) &&
	    (flags.flags & DOLLY_PROCESS_FD_STATUS_NONBLOCK)) return 0;
	dolly_process_stat_response file = {0};
	return __dolly_process_raw(DOLLY_PROCESS_FD_STAT, &named, sizeof(named), &file, sizeof(file)) != sizeof(file) ||
	       file.file_type != DOLLY_PROCESS_FILE_REGULAR;
}

/* After a call returned EINTR: delivers the signal the kernel hands over.
 * Zero when the call is to be made again, otherwise what it returns. */
static int64_t interrupted(uint32_t operation, const void *request)
{
	int32_t number = 0;
	if (kernel_call(DOLLY_PROCESS_INTERRUPT_POLL, NULL, 0, &number, sizeof(number)) != sizeof(number) || !number)
		return -EINTR;
	pending |= BIT(number);
	/* Asked while this signal holds the next one back, which would fail these calls too. */
	const int waits = may_wait(operation, request);
	const int restart = deliver_pending();
	if (__dolly_handler_finished() != sizeof(number)) return -EIO;
	if (restart < 0) return -ENOTSUP;
	if (!waits || restart == 2) return 0;
	return restart && operation != DOLLY_PROCESS_FD_POLL && operation != DOLLY_PROCESS_CLOCK_SLEEP ? 0 : -EINTR;
}

int64_t dolly_process_call(uint32_t operation, const void *request, uint64_t request_size,
                           void *response, uint64_t capacity)
{
	for (;;) {
		const int64_t result = kernel_call(operation, request, request_size, response, capacity);
		if (result != -EINTR) return result;
		const int64_t ended = interrupted(operation, request);
		if (ended != 0) return ended;
	}
}

/* rt_sigtimedwait: the first of SET pending, taken from the kernel while the
 * wait lasts; EINTR when a handler of another signal ran, EAGAIN at the
 * deadline. */
long __dolly_signal_wait(uint64_t set, siginfo_t *information, uint64_t deadline)
{
	const dolly_process_poll_request request = {deadline, 0, 0};
	dolly_process_poll_response response;
	for (;;) {
		const uint64_t ready = pending & set;
		if (ready) {
			const int number = __builtin_ctzll(ready) + 1;
			pending &= ~BIT(number);
			if (information) *information = (siginfo_t){.si_signo = number, .si_code = SI_USER};
			return number;
		}
		const int64_t result = kernel_call(DOLLY_PROCESS_FD_POLL, &request, sizeof(request),
		                                   &response, sizeof(response));
		if (result >= 0) return -EAGAIN;
		if (result != -EINTR) return result;
		int32_t number = 0;
		if (kernel_call(DOLLY_PROCESS_INTERRUPT_POLL, NULL, 0, &number, sizeof(number)) != sizeof(number) || !number)
			return -EINTR;
		pending |= BIT(number);
		const int restart = (set & BIT(number)) ? 2 : deliver_pending();
		if (__dolly_handler_finished() != sizeof(number)) return -EIO;
		if (restart < 2) return restart < 0 ? -ENOTSUP : -EINTR;
	}
}

/* The signals ignored, which a spawned or exec'd program starts ignoring. */
uint64_t __dolly_signals_ignored(void)
{
	if (__dolly_vfork_child) return child_ignored;
	uint64_t ignored = 0;
	LOCK(action_lock);
	for (int number = 1; number < _NSIG; ++number)
		if (is_ignored(&actions[number])) ignored |= BIT(number);
	UNLOCK(action_lock);
	return ignored;
}

/* EXEC, carrying the signal state the program has when the kernel takes the
 * call (a handler that a pending signal runs first may change it): the mask,
 * the ignored signals and those taken from the kernel but not delivered, of
 * the signals the kernel numbers. Returns only on failure. */
long __dolly_exec(dolly_process_exec_request *request, uint64_t size)
{
	for (;;) {
		const uint64_t ignored = __dolly_signals_ignored();
		request->signals = (dolly_process_exec_state){0};
		for (int number = 1; number < 32; ++number) {
			if (blocked & BIT(number)) request->signals.blocked_signals |= 1u << number;
			if (pending & BIT(number)) request->signals.pending_signals |= 1u << number;
			if (ignored & BIT(number)) request->signals.ignored_signals |= 1u << number;
		}
		const int64_t result = kernel_call(DOLLY_PROCESS_EXEC, request, size, NULL, 0);
		if (result != -EINTR) return result < 0 ? result : -EIO;
		/* EINTR with no signal to take, as inside a handler: call again. */
		const int64_t ended = interrupted(DOLLY_PROCESS_EXEC, request);
		if (ended != 0 && ended != -EINTR) return ended;
	}
}

/* The signal state the program that exec replaced, or the spawning one, left
 * this one, read before any call a pending signal could interrupt. The kernel
 * knows these ignored signals already. */
void __dolly_signal_start(void)
{
	dolly_process_exec_state state;
	if (__dolly_process_raw(DOLLY_PROCESS_EXEC, NULL, 0, &state, sizeof(state)) != sizeof(state)) return;
	reported.ignored_signals = state.ignored_signals;
	for (int number = 1; number < 32; ++number) {
		const uint32_t bit = 1u << number;
		if (number == SIGKILL || number == SIGSTOP) continue;
		if (state.blocked_signals & bit) blocked |= BIT(number);
		if (state.pending_signals & bit) pending |= BIT(number);
		if (state.ignored_signals & bit) actions[number].handler = SIG_IGN;
	}
}
