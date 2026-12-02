/* openpty over the kernel's pseudo-terminals (abi/dolly-pty-0.wat), in place
 * of musl's, which opens /dev/ptmx. Neither descriptor is inherited by a
 * spawned program unless it is mapped. `name` is for display: a slave has no
 * path, and the program on it opens it as /dev/tty. */
#include <errno.h>
#include <pty.h>
#include <stdio.h>
#include <termios.h>
#include <unistd.h>
#include <dolly/pty.h>
#include "../../dolly/dolly.h"

int openpty(int *master, int *slave, char *name, const struct termios *mode, const struct winsize *size)
{
	const dolly_pty_request request = {0, DOLLY_PTY_CLOEXEC, size ? size->ws_row : 24, size ? size->ws_col : 80};
	dolly_pty_descriptors opened;
	const int64_t result = dolly_process_call(DOLLY_PTY_OPEN, &request, sizeof(request), &opened, sizeof(opened));
	if (result != sizeof(opened)) {
		errno = result < 0 ? -result : EIO;
		return -1;
	}
	__dolly_made(opened.master);
	__dolly_made(opened.slave);
	if (mode && tcsetattr(opened.slave, TCSANOW, mode)) {
		const int error = errno;
		close(opened.master);
		close(opened.slave);
		errno = error;
		return -1;
	}
	*master = opened.master;
	*slave = opened.slave;
	if (name) sprintf(name, "/dev/pts/%u", opened.number);
	return 0;
}
