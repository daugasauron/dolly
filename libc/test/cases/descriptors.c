/* Duplicates, pipes, descriptor and status flags, locks and readiness. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <string.h>
#include <sys/file.h>
#include <sys/select.h>
#include <unistd.h>
#include "check.h"

int main(void)
{
	int pipe_ends[2];
	CHECK(pipe(pipe_ends) == 0);
	CHECK(write(pipe_ends[1], "abc", 3) == 3);
	char buffer[16] = {0};
	CHECK(read(pipe_ends[0], buffer, sizeof(buffer)) == 3 && !memcmp(buffer, "abc", 3));

	struct pollfd polled[2] = {{pipe_ends[0], POLLIN, 0}, {pipe_ends[1], POLLOUT, 0}};
	CHECK(poll(polled, 2, 0) == 1 && polled[0].revents == 0 && (polled[1].revents & POLLOUT));
	CHECK(write(pipe_ends[1], "d", 1) == 1);
	CHECK(poll(polled, 1, 1000) == 1 && (polled[0].revents & POLLIN));
	fd_set readers;
	FD_ZERO(&readers);
	FD_SET(pipe_ends[0], &readers);
	struct timeval none = {0, 0};
	CHECK(select(pipe_ends[0] + 1, &readers, NULL, NULL, &none) == 1 && FD_ISSET(pipe_ends[0], &readers));
	CHECK(read(pipe_ends[0], buffer, 1) == 1);
	FD_SET(pipe_ends[0], &readers);
	struct timeval short_wait = {0, 20000};
	CHECK(select(pipe_ends[0] + 1, &readers, NULL, NULL, &short_wait) == 0 && !FD_ISSET(pipe_ends[0], &readers));
	struct pollfd closed = {99, POLLIN, 0};
	CHECK(poll(&closed, 1, 0) == 1 && closed.revents == POLLNVAL);

	CHECK(fcntl(pipe_ends[0], F_SETFL, O_NONBLOCK) == 0 && (fcntl(pipe_ends[0], F_GETFL) & O_NONBLOCK));
	CHECK(read(pipe_ends[0], buffer, 1) == -1 && errno == EAGAIN);
	CHECK((fcntl(pipe_ends[1], F_GETFL) & O_ACCMODE) == O_WRONLY);

	const int copy = dup(pipe_ends[1]);
	CHECK(copy > pipe_ends[1]);
	CHECK(dup2(copy, 20) == 20 && fcntl(20, F_GETFD) == 0);
	CHECK(dup3(copy, 21, O_CLOEXEC) == 21 && fcntl(21, F_GETFD) == FD_CLOEXEC);
	CHECK(fcntl(21, F_SETFD, 0) == 0 && fcntl(21, F_GETFD) == 0);
	CHECK(fcntl(copy, F_DUPFD, 30) >= 30);
	CHECK(fcntl(copy, F_DUPFD_CLOEXEC, 40) >= 40);
	CHECK(dup2(copy, copy) == copy);
	CHECK(dup(99) == -1 && errno == EBADF);
	CHECK(write(20, "e", 1) == 1);
	CHECK(fcntl(pipe_ends[0], F_SETFL, 0) == 0 && read(pipe_ends[0], buffer, 1) == 1 && buffer[0] == 'e');
	CHECK(pipe2(pipe_ends, O_CLOEXEC | O_NONBLOCK) == 0 && fcntl(pipe_ends[0], F_GETFD) == FD_CLOEXEC);
	CHECK(fcntl(pipe_ends[1], F_GETFL) & O_NONBLOCK);

	char path[] = "/tmp/descriptors-XXXXXX";
	const int file = mkstemp(path);
	CHECK(file >= 0);
	CHECK(flock(file, LOCK_EX) == 0 && flock(file, LOCK_UN) == 0);
	CHECK(flock(file, LOCK_SH | LOCK_NB) == 0);
	struct flock range = {.l_type = F_WRLCK, .l_whence = SEEK_SET, .l_start = 0, .l_len = 10};
	CHECK(fcntl(file, F_SETLK, &range) == 0);
	range.l_type = F_RDLCK;
	CHECK(fcntl(file, F_GETLK, &range) == 0 && range.l_type == F_UNLCK);
	range.l_type = F_UNLCK;
	CHECK(fcntl(file, F_SETLK, &range) == 0);
	CHECK(unlink(path) == 0);
	return failures != 0;
}
