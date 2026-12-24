/* ioctl: descriptor flags and the terminal. The contract carries the
 * terminal's discipline as Dolly's mode bits (include/dolly/runtime.h);
 * termios and the request numbers are the libc's. */
#include <dolly/runtime.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <termios.h>
#include <unistd.h>
#include "dolly.h"

static long terminal_call(uint32_t operation, long descriptor, uint32_t flags,
                          dolly_process_terminal_response *response)
{
	const dolly_process_terminal_request request = {operation, (uint32_t)descriptor, flags, 0, 0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_TERMINAL, &request, sizeof(request),
	                                          response, sizeof(*response));
	if (result < 0) return result;
	return result == sizeof(*response) ? 0 : -EIO;
}

static long terminal_mode(long descriptor)
{
	dolly_process_terminal_response response;
	const long result = terminal_call(DOLLY_PROCESS_TERMINAL_MODE_GET, descriptor, 0, &response);
	return result ? result : response.value;
}

/* The terminal performs no input mapping or flow control, its only signal key
 * is VINTR (Ctrl+C unless a program sets another), and a non-canonical read
 * returns the bytes available: at least one (VMIN 1), or none at once or
 * after VTIME (VMIN 0). TCGETS reports exactly that. TCSETS* rejects requests
 * for anything else: VMIN above 1; under ISIG, VINTR off (there is always a
 * key), VQUIT other than off or VINTR's own key, which then sends SIGINT
 * (Emacs sets both to C-g and handles them alike), and VSUSP on, as there is
 * no job control. As POSIX allows, it ignores attributes that cannot apply to
 * a terminal without a line, such as speeds, parity and break handling. */
static long mode_of(const struct termios *attributes)
{
	const tcflag_t unsupported_input = IGNCR | IUCLC | IXON | IXOFF | IXANY | ISTRIP;
	const cc_t *keys = attributes->c_cc;
	if ((attributes->c_iflag & unsupported_input) || (attributes->c_oflag & ~(tcflag_t)(OPOST | ONLCR)) ||
	    ((attributes->c_lflag & ISIG) && (!keys[VINTR] || (keys[VQUIT] && keys[VQUIT] != keys[VINTR]) || keys[VSUSP])) ||
	    keys[VMIN] > 1) return -EINVAL;
	/* The mode names the key when it is not Ctrl+C. */
	uint32_t mode = keys[VINTR] == 3 ? 0 : (uint32_t)keys[VINTR] << DOLLY_TERMINAL_INTERRUPT_SHIFT;
	if (!keys[VMIN]) mode |= DOLLY_TERMINAL_VMIN_ZERO;
	mode |= (uint32_t)keys[VTIME] << DOLLY_TERMINAL_VTIME_SHIFT;
	if (attributes->c_lflag & ICANON) mode |= DOLLY_TERMINAL_CANONICAL;
	if (attributes->c_lflag & ECHO) mode |= DOLLY_TERMINAL_ECHO;
	if (attributes->c_lflag & ISIG) mode |= DOLLY_TERMINAL_ISIG;
	if (attributes->c_lflag & NOFLSH) mode |= DOLLY_TERMINAL_NOFLSH;
	if (attributes->c_oflag & OPOST) mode |= DOLLY_TERMINAL_OPOST;
	if (attributes->c_oflag & ONLCR) mode |= DOLLY_TERMINAL_ONLCR;
	if (attributes->c_iflag & ICRNL) mode |= DOLLY_TERMINAL_ICRNL;
	if (attributes->c_iflag & INLCR) mode |= DOLLY_TERMINAL_INLCR;
	return mode;
}

static struct termios attributes_of(uint32_t mode)
{
	struct termios attributes = {0};
	if (mode & DOLLY_TERMINAL_OPOST) attributes.c_oflag |= OPOST;
	if (mode & DOLLY_TERMINAL_ONLCR) attributes.c_oflag |= ONLCR;
	if (mode & DOLLY_TERMINAL_ICRNL) attributes.c_iflag |= ICRNL;
	if (mode & DOLLY_TERMINAL_INLCR) attributes.c_iflag |= INLCR;
	/* musl's cfgetospeed reads the speed from c_cflag; B0 would mean hung up. */
	attributes.c_cflag = CS8 | CREAD | B38400;
	if (mode & DOLLY_TERMINAL_ISIG) attributes.c_lflag |= ISIG;
	if (mode & DOLLY_TERMINAL_NOFLSH) attributes.c_lflag |= NOFLSH;
	if (mode & DOLLY_TERMINAL_CANONICAL) attributes.c_lflag |= ICANON;
	if (mode & DOLLY_TERMINAL_ECHO) attributes.c_lflag |= ECHO | ECHOE | ECHOK;
	const unsigned interrupt = (mode & DOLLY_TERMINAL_INTERRUPT) >> DOLLY_TERMINAL_INTERRUPT_SHIFT;
	attributes.c_cc[VINTR] = interrupt ? interrupt : 3;
	attributes.c_cc[VERASE] = 127;
	attributes.c_cc[VKILL] = 21;
	attributes.c_cc[VEOF] = 4;
	attributes.c_cc[VMIN] = mode & DOLLY_TERMINAL_VMIN_ZERO ? 0 : 1;
	attributes.c_cc[VTIME] = (mode & DOLLY_TERMINAL_VTIME) >> DOLLY_TERMINAL_VTIME_SHIFT;
	attributes.__c_ispeed = attributes.__c_ospeed = B38400;
	return attributes;
}

/* Output is never queued, so only unread input can be discarded. */
static long discard_input(long descriptor)
{
	dolly_process_terminal_response response;
	long result;
	do result = terminal_call(DOLLY_PROCESS_TERMINAL_READ, descriptor, 0, &response);
	while (!result && response.value >= 0);
	return result;
}

/* FIONREAD: what a read has waiting in a pipe, a socket or a terminal, or of a file from its offset. */
static long bytes_waiting(long descriptor, int *count)
{
	const struct { dolly_process_poll_request header; dolly_process_poll_query query; } request = {
		{0, 1, 0}, {(uint32_t)descriptor, DOLLY_PROCESS_POLL_COUNT, 0}};
	struct { dolly_process_poll_response header; dolly_process_poll_result result; } response;
	int64_t called;
	/* It never waits, so a signal that arrives meanwhile does not end it. */
	do called = dolly_process_call(DOLLY_PROCESS_FD_POLL, &request, sizeof(request), &response, sizeof(response));
	while (called == -EINTR);
	if (called < 0) return called;
	if (called != sizeof(response)) return -EIO;
	if (response.result.waiting != DOLLY_PROCESS_POLL_UNCOUNTED) {
		*count = response.result.waiting;
		return 0;
	}
	struct stat file;
	const long status = __dolly_sys_fstat(descriptor, (long)&file);
	if (status < 0) return status;
	if (!S_ISREG(file.st_mode)) return -ENOTTY;
	const long offset = __dolly_sys_lseek(descriptor, 0, SEEK_CUR);
	if (offset < 0) return offset;
	const long left = file.st_size - offset;
	*count = left < 0 ? 0 : left > INT_MAX ? INT_MAX : left;
	return 0;
}

long __dolly_sys_ioctl(long descriptor, long request, long argument)
{
	dolly_process_terminal_response response;
	long result;
	switch ((int)request) {
	case FIOCLEX:
	case FIONCLEX:
		return __dolly_sys_fcntl(descriptor, F_SETFD, (int)request == FIOCLEX ? FD_CLOEXEC : 0);
	case FIONBIO: {
		if (!argument) return -EFAULT;
		const long flags = __dolly_sys_fcntl(descriptor, F_GETFL, 0);
		if (flags < 0) return flags;
		return __dolly_set_status_flags(descriptor, *(const int *)argument ? flags | O_NONBLOCK : flags & ~O_NONBLOCK);
	}
	case TCGETS: {
		if (!argument) return -EFAULT;
		const long mode = terminal_mode(descriptor);
		if (mode < 0) return mode;
		*(struct termios *)argument = attributes_of(mode);
		return 0;
	}
	case TCSETS:
	case TCSETSW:
	case TCSETSF: {
		if (!argument) return -EFAULT;
		const long mode = mode_of((const struct termios *)argument);
		if (mode < 0) return mode;
		if ((result = terminal_call(DOLLY_PROCESS_TERMINAL_MODE_SET, descriptor, mode, &response))) return result;
		return (int)request == TCSETSF ? discard_input(descriptor) : 0;
	}
	/* These pass an int. */
	case TCFLSH: {
		const long mode = terminal_mode(descriptor);
		if (mode < 0) return mode;
		if ((int)argument == TCOFLUSH) return 0;
		if ((int)argument != TCIFLUSH && (int)argument != TCIOFLUSH) return -EINVAL;
		return discard_input(descriptor);
	}
	/* tcdrain() is TCSBRK with a nonzero argument; break and flow control
	 * have no meaning without a line. */
	case TCSBRK:
	case TCXONC: {
		const long mode = terminal_mode(descriptor);
		if (mode < 0) return mode;
		return (int)request == TCSBRK && (int)argument ? 0 : -ENOTSUP;
	}
	case TIOCGWINSZ:
		if (!argument) return -EFAULT;
		if ((result = terminal_call(DOLLY_PROCESS_TERMINAL_SIZE, descriptor, 0, &response))) return result;
		*(struct winsize *)argument = (struct winsize){.ws_row = response.rows, .ws_col = response.columns};
		return 0;
	case FIONREAD:
		return argument ? bytes_waiting(descriptor, (int *)argument) : -EFAULT;
	/* What login_tty asks for the child it starts: its terminal is the one its
	 * descriptors 0 to 2 name, so there is nothing to set. */
	case TIOCSCTTY: {
		const long mode = terminal_mode(descriptor);
		return mode < 0 ? mode : 0;
	}
	/* Every process is its own group (docs/process-model.md): the kernel
	 * names the caller's while it has the terminal. Nothing gives a terminal
	 * to another group, so TIOCSPGRP (tcsetpgrp) fails ENOTTY below. */
	case TIOCGPGRP:
		if (!argument) return -EFAULT;
		if ((result = terminal_call(DOLLY_PROCESS_TERMINAL_FOREGROUND, descriptor, 0, &response))) return result;
		*(pid_t *)argument = response.value;
		return 0;
	/* A pseudo-terminal takes a size at either end; the display's terminal is
	 * the page's to size (EPERM). */
	case TIOCSWINSZ: {
		if (!argument) return -EFAULT;
		const struct winsize *size = (const struct winsize *)argument;
		return terminal_call(DOLLY_PROCESS_TERMINAL_SIZE_SET, descriptor, (uint32_t)size->ws_row << 16 | size->ws_col,
		                     &response);
	}
	default: {
		const long flags = __dolly_sys_fcntl(descriptor, F_GETFL, 0);
		return flags < 0 ? flags : -ENOTTY;
	}
	}
}
