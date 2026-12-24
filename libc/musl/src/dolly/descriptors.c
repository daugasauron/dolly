/* Descriptors: duplicates, pipes, flags, locks and readiness. */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/select.h>
#include "dolly.h"

_Static_assert(F_RDLCK == DOLLY_PROCESS_LOCK_SHARED && F_WRLCK == DOLLY_PROCESS_LOCK_EXCLUSIVE &&
               F_UNLCK == DOLLY_PROCESS_LOCK_UNLOCK, "struct flock encoding");

static long duplicate(long descriptor, uint32_t target, uint32_t flags)
{
	if (descriptor < 0) return -EBADF;
	const dolly_process_fd_dup_request request = {(uint32_t)descriptor, target, flags, 0};
	dolly_process_fd_dup_response response = {0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_DUP, &request, sizeof(request),
	                                          &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response) || response.reserved || response.descriptor > INT_MAX ||
	    (!(flags & DOLLY_PROCESS_FD_DUP_MINIMUM) && target != UINT32_MAX && response.descriptor != target) ||
	    ((flags & DOLLY_PROCESS_FD_DUP_MINIMUM) && response.descriptor < target)) return -EIO;
	return __dolly_made(response.descriptor);
}

long __dolly_sys_dup(long descriptor)
{
	return duplicate(descriptor, UINT32_MAX, 0);
}

/* A vfork child's duplicate onto TARGET replaces the parent's descriptor
 * there: kept first, and the source checked before, so that a failed call
 * leaves TARGET as it was. */
static long keep_target(long descriptor, long target)
{
	const long open = __dolly_sys_fcntl(descriptor, F_GETFD, 0);
	if (open < 0) return open;
	const long error = __dolly_vfork_keep(target);
	if (error) return error == -EBADF ? -EBUSY : error;
	__dolly_keep_locks(target);
	return 0;
}

long __dolly_sys_dup3(long descriptor, long target, long flags)
{
	if (target < 0) return -EBADF;
	if (descriptor == target || (flags & ~O_CLOEXEC)) return -EINVAL;
	const long error = __dolly_vfork_child ? keep_target(descriptor, target) : 0;
	if (error) return error;
	return duplicate(descriptor, target, flags & O_CLOEXEC ? DOLLY_PROCESS_FD_DUP_CLOEXEC : 0);
}

static long flags_get(uint32_t operation, long descriptor)
{
	if (descriptor < 0) return -EBADF;
	const dolly_process_fd_request request = {(uint32_t)descriptor, 0};
	dolly_process_fd_flags response = {0};
	const int64_t result = dolly_process_call(operation, &request, sizeof(request), &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response) || response.descriptor != (uint32_t)descriptor || response.flags > INT_MAX)
		return -EIO;
	return response.flags;
}

static long flags_set(uint32_t operation, long descriptor, uint32_t flags)
{
	if (descriptor < 0) return -EBADF;
	const dolly_process_fd_flags request = {(uint32_t)descriptor, flags};
	const int64_t result = dolly_process_call(operation, &request, sizeof(request), NULL, 0);
	return result < 0 ? result : result == 0 ? 0 : -EIO;
}

long __dolly_keep_locks(int descriptor)
{
	return flags_set(DOLLY_PROCESS_FD_SET_DESCRIPTOR_FLAGS, descriptor,
	                 DOLLY_PROCESS_FD_CLOEXEC | DOLLY_PROCESS_FD_KEEP_LOCKS);
}

static long status_flags(long descriptor)
{
	const long status = flags_get(DOLLY_PROCESS_FD_GET_FLAGS, descriptor);
	if (status < 0) return status;
	const int readable = status & DOLLY_PROCESS_FD_STATUS_READ, writable = status & DOLLY_PROCESS_FD_STATUS_WRITE;
	return (readable && writable ? O_RDWR : writable ? O_WRONLY : O_RDONLY) |
	       (status & DOLLY_PROCESS_FD_STATUS_APPEND ? O_APPEND : 0) |
	       (status & DOLLY_PROCESS_FD_STATUS_NONBLOCK ? O_NONBLOCK : 0);
}

/* F_SETFL ignores the access mode and creation flags; musl adds O_LARGEFILE. */
long __dolly_set_status_flags(int descriptor, int flags)
{
	const int ignored = O_ACCMODE | O_LARGEFILE | O_CLOEXEC | O_CREAT | O_DIRECTORY | O_EXCL | O_NOCTTY |
	                    O_NOFOLLOW | O_TRUNC;
	if (flags & ~(ignored | O_APPEND | O_NONBLOCK)) return -EINVAL;
	return flags_set(DOLLY_PROCESS_FD_SET_FLAGS, descriptor,
	                 (flags & O_APPEND ? DOLLY_PROCESS_FD_STATUS_APPEND : 0) |
	                 (flags & O_NONBLOCK ? DOLLY_PROCESS_FD_STATUS_NONBLOCK : 0));
}

long __dolly_sys_pipe2(long descriptors, long flags)
{
	if (flags & ~(O_CLOEXEC | O_NONBLOCK)) return -EINVAL;
	const dolly_process_pipe_request request = {flags & O_CLOEXEC ? DOLLY_PROCESS_FD_CLOEXEC : 0, 0};
	dolly_process_pipe_response response = {0};
	const int64_t result = dolly_process_call(DOLLY_PROCESS_FD_PIPE, &request, sizeof(request),
	                                          &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response) || response.read_descriptor > INT_MAX || response.write_descriptor > INT_MAX ||
	    response.read_descriptor == response.write_descriptor) return -EIO;
	__dolly_made(response.read_descriptor);
	__dolly_made(response.write_descriptor);
	if (flags & O_NONBLOCK) {
		long error = __dolly_set_status_flags(response.read_descriptor, O_NONBLOCK);
		if (!error) error = __dolly_set_status_flags(response.write_descriptor, O_NONBLOCK);
		if (error) {
			__dolly_sys_close(response.read_descriptor);
			__dolly_sys_close(response.write_descriptor);
			return error;
		}
	}
	int *pair = (int *)descriptors;
	pair[0] = response.read_descriptor;
	pair[1] = response.write_descriptor;
	return 0;
}

/* Only a request that waits is interrupted by a signal handler. */
static long lock_call(long descriptor, uint32_t flags, uint32_t type, const struct flock *range,
                      dolly_process_fd_lock_response *holder)
{
	if (descriptor < 0) return -EBADF;
	const dolly_process_fd_lock_request request = {
		(uint32_t)descriptor, flags, type, range ? (uint32_t)range->l_whence : 0,
		range ? range->l_start : 0, range ? range->l_len : 0,
	};
	int64_t result;
	do {
		result = dolly_process_call(DOLLY_PROCESS_FD_LOCK, &request, sizeof(request),
		                            holder, holder ? sizeof(*holder) : 0);
	} while (result == -EINTR && !(flags & DOLLY_PROCESS_LOCK_WAIT));
	if (result < 0) return result;
	return result == (holder ? (int64_t)sizeof(*holder) : 0) ? 0 : -EIO;
}

long __dolly_sys_flock(long descriptor, long operation)
{
	const long kind = operation & ~LOCK_NB;
	if (kind == LOCK_UN)
		return lock_call(descriptor, DOLLY_PROCESS_LOCK_DESCRIPTION, DOLLY_PROCESS_LOCK_UNLOCK, NULL, NULL);
	if (kind != LOCK_SH && kind != LOCK_EX) return -EINVAL;
	return lock_call(descriptor, DOLLY_PROCESS_LOCK_DESCRIPTION | (operation & LOCK_NB ? 0 : DOLLY_PROCESS_LOCK_WAIT),
	                 kind == LOCK_EX ? DOLLY_PROCESS_LOCK_EXCLUSIVE : DOLLY_PROCESS_LOCK_SHARED, NULL, NULL);
}

/* POSIX record locks: F_GETLK, F_SETLK and F_SETLKW. */
static long record_lock(long descriptor, long command, struct flock *lock)
{
	if (!lock) return -EFAULT;
	if (command != F_GETLK)
		return lock_call(descriptor, command == F_SETLKW && lock->l_type != F_UNLCK ? DOLLY_PROCESS_LOCK_WAIT : 0,
		                 lock->l_type, lock, NULL);
	dolly_process_fd_lock_response holder;
	const long result = lock_call(descriptor, DOLLY_PROCESS_LOCK_TEST, lock->l_type, lock, &holder);
	if (result) return result;
	lock->l_type = holder.type;
	if (holder.type != DOLLY_PROCESS_LOCK_UNLOCK) {
		lock->l_whence = SEEK_SET;
		lock->l_start = holder.start;
		lock->l_len = holder.length;
		lock->l_pid = holder.pid;
	}
	return 0;
}

long __dolly_sys_fcntl(long descriptor, long command, long argument)
{
	switch (command) {
	case F_DUPFD:
	case F_DUPFD_CLOEXEC:
		if ((int)argument < 0) return -EINVAL;
		return duplicate(descriptor, (uint32_t)argument,
		                 DOLLY_PROCESS_FD_DUP_MINIMUM | (command == F_DUPFD_CLOEXEC ? DOLLY_PROCESS_FD_DUP_CLOEXEC : 0));
	case F_GETFD: {
		const long flags = flags_get(DOLLY_PROCESS_FD_GET_DESCRIPTOR_FLAGS, descriptor);
		if (flags < 0) return flags;
		if (flags & ~(DOLLY_PROCESS_FD_CLOEXEC | DOLLY_PROCESS_FD_KEEP_LOCKS)) return -EIO;
		return flags & DOLLY_PROCESS_FD_CLOEXEC ? FD_CLOEXEC : 0;
	}
	case F_SETFD: {
		if ((int)argument & ~FD_CLOEXEC) return -EINVAL;
		const long error = __dolly_vfork_child ? __dolly_vfork_keep(descriptor) : 0;
		if (error) return error;
		return flags_set(DOLLY_PROCESS_FD_SET_DESCRIPTOR_FLAGS, descriptor,
		                 (int)argument & FD_CLOEXEC ? DOLLY_PROCESS_FD_CLOEXEC : 0);
	}
	case F_GETFL:
		return status_flags(descriptor);
	case F_SETFL:
		return __dolly_set_status_flags(descriptor, (int)argument);
	case F_GETLK:
	case F_SETLK:
	case F_SETLKW:
		return record_lock(descriptor, command, (struct flock *)argument);
	default:
		return -EINVAL;
	}
}

long __dolly_poll(struct pollfd *descriptors, unsigned long count, uint64_t deadline)
{
	if (count && !descriptors) return -EFAULT;
	if (count > (DOLLY_PROCESS_PACKET_LIMIT - sizeof(dolly_process_poll_request)) / sizeof(dolly_process_poll_query))
		return -EINVAL;
	const size_t request_size = sizeof(dolly_process_poll_request) + count * sizeof(dolly_process_poll_query);
	const size_t response_size = sizeof(dolly_process_poll_response) + count * sizeof(dolly_process_poll_result);
	unsigned char *request = malloc(request_size), *response = malloc(response_size);
	long result = -ENOMEM;
	if (!request || !response) goto done;
	const dolly_process_poll_request header = {deadline, (uint32_t)count, 0};
	memcpy(request, &header, sizeof(header));
	dolly_process_poll_query *queries = (dolly_process_poll_query *)(request + sizeof(header));
	for (unsigned long index = 0; index < count; ++index) {
		const short events = descriptors[index].events;
		queries[index] = (dolly_process_poll_query){
			descriptors[index].fd < 0 ? DOLLY_PROCESS_POLL_IGNORED_DESCRIPTOR : (uint32_t)descriptors[index].fd,
			(events & (POLLIN | POLLRDNORM) ? DOLLY_PROCESS_POLL_READ : 0) |
				(events & (POLLOUT | POLLWRNORM) ? DOLLY_PROCESS_POLL_WRITE : 0) |
				(events & POLLPRI ? DOLLY_PROCESS_POLL_PRIORITY : 0),
			0,
		};
		descriptors[index].revents = 0;
	}
	const int64_t called = dolly_process_call(DOLLY_PROCESS_FD_POLL, request, request_size, response, response_size);
	if (called < 0) {
		result = called;
		goto done;
	}
	result = -EIO;
	dolly_process_poll_response answer;
	memcpy(&answer, response, sizeof(answer));
	if (called != (int64_t)response_size || answer.count != count || answer.ready > count || answer.reserved)
		goto done;
	const dolly_process_poll_result *results = (const dolly_process_poll_result *)(response + sizeof(answer));
	uint32_t ready = 0;
	for (unsigned long index = 0; index < count; ++index) {
		const uint16_t events = results[index].events;
		if (results[index].reserved || results[index].waiting) goto done;
		descriptors[index].revents = (events & DOLLY_PROCESS_POLL_READ ? descriptors[index].events & (POLLIN | POLLRDNORM) : 0) |
			(events & DOLLY_PROCESS_POLL_WRITE ? descriptors[index].events & (POLLOUT | POLLWRNORM) : 0) | (events & DOLLY_PROCESS_POLL_PRIORITY ? POLLPRI : 0) |
			(events & DOLLY_PROCESS_POLL_ERROR ? POLLERR : 0) | (events & DOLLY_PROCESS_POLL_HANGUP ? POLLHUP : 0) |
			(events & DOLLY_PROCESS_POLL_INVALID ? POLLNVAL : 0);
		if (descriptors[index].revents) ++ready;
	}
	if (ready == answer.ready) result = ready;
done:
	free(request);
	free(response);
	return result;
}

/* A wait with MASK set for its duration, atomic over Dolly's signals: a
 * pending signal the mask unblocks interrupts before the wait, and the kernel
 * interrupts a poll it delivers into. */
static long poll_with_mask(struct pollfd *descriptors, unsigned long count, uint64_t deadline,
                           const uint64_t *mask)
{
	uint64_t previous;
	long result = mask ? __dolly_mask_swap(mask, &previous) : 0;
	if (!result) result = __dolly_poll(descriptors, count, deadline);
	if (mask) __dolly_signal_mask(SIG_SETMASK, &previous, NULL);
	return result;
}

long __dolly_sys_ppoll(long descriptors, long count, long timeout, long mask, long mask_size)
{
	uint64_t deadline;
	const long error = __dolly_deadline((const struct timespec *)timeout, &deadline);
	if (error) return error;
	if (mask && mask_size != sizeof(uint64_t)) return -EINVAL;
	return poll_with_mask((struct pollfd *)descriptors, count, deadline, (const uint64_t *)mask);
}

/* select over poll: the descriptors of the three sets, then their answers. */
long __dolly_sys_pselect6(long count, long readers, long writers, long errors, long timeout, long mask)
{
	fd_set *sets[3] = {(fd_set *)readers, (fd_set *)writers, (fd_set *)errors};
	static const short wanted[3] = {POLLIN, POLLOUT, POLLPRI};
	if (count < 0 || count > FD_SETSIZE) return -EINVAL;
	uint64_t deadline;
	const long error = __dolly_deadline((const struct timespec *)timeout, &deadline);
	if (error) return error;
	const struct { const uint64_t *set; size_t size; } *signals = (const void *)mask;
	if (signals && signals->set && signals->size != sizeof(uint64_t)) return -EINVAL;
	struct pollfd descriptors[FD_SETSIZE];
	unsigned long used = 0;
	for (int descriptor = 0; descriptor < count; ++descriptor) {
		short events = 0;
		for (int set = 0; set < 3; ++set)
			if (sets[set] && FD_ISSET(descriptor, sets[set])) events |= wanted[set];
		if (events) descriptors[used++] = (struct pollfd){descriptor, events, 0};
	}
	long ready = poll_with_mask(descriptors, used, deadline, signals ? signals->set : NULL);
	if (ready < 0) return ready;
	for (unsigned long index = 0; index < used; ++index)
		if (descriptors[index].revents & POLLNVAL) return -EBADF;
	for (int set = 0; set < 3; ++set)
		if (sets[set]) FD_ZERO(sets[set]);
	ready = 0;
	for (unsigned long index = 0; index < used; ++index) {
		const struct pollfd *polled = &descriptors[index];
		const short answers[3] = {POLLIN | POLLHUP | POLLERR, POLLOUT | POLLERR, POLLPRI};
		for (int set = 0; set < 3; ++set) {
			if ((polled->events & wanted[set]) && (polled->revents & answers[set])) {
				FD_SET(polled->fd, sets[set]);
				++ready;
			}
		}
	}
	return ready;
}
