#define _GNU_SOURCE
/* Local stream sockets, which the kernel serves (abi/dolly-sockets-0.wat):
 * AF_UNIX streams between processes, under musl's src/network/ functions.
 * Every other family, type, protocol, flag and option is refused here. */
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/uio.h>
#include <sys/un.h>
#include <dolly/sockets.h>
#include "dolly.h"

_Static_assert(sizeof(((struct sockaddr_un *)0)->sun_path) > DOLLY_SOCKET_PATH_MAX, "sun_path");

/* What one SEND packet carries, and one receive of several buffers. */
#define CHUNK 16384u

static int valid(long descriptor)
{
	return descriptor >= 0 && descriptor <= INT_MAX;
}

static int64_t socket_call(uint32_t operation, long descriptor, uint32_t argument, void *response, size_t capacity)
{
	if (!valid(descriptor)) return -EBADF;
	const dolly_socket_request request = {(uint32_t)descriptor, argument};
	return dolly_process_call(operation, &request, sizeof(request), response, capacity);
}

/* A call that answers nothing: zero, or a negative errno. */
static long empty(int64_t result)
{
	return result > 0 ? -EIO : result;
}

static uint32_t descriptor_flags(long flags)
{
	return (flags & SOCK_CLOEXEC ? DOLLY_SOCKET_CLOEXEC : 0) | (flags & SOCK_NONBLOCK ? DOLLY_SOCKET_NONBLOCK : 0);
}

/* No network family, datagram or other protocol exists to ask the kernel for. */
static long create(uint32_t operation, long domain, long type, long protocol, dolly_socket_descriptors *created)
{
	if (domain != AF_UNIX) return -EAFNOSUPPORT;
	if ((type & ~(SOCK_NONBLOCK | SOCK_CLOEXEC)) != SOCK_STREAM) return -EPROTOTYPE;
	if (protocol != 0) return -EPROTONOSUPPORT;
	const int64_t result = socket_call(operation, 0, descriptor_flags(type), created, sizeof(*created));
	if (result != sizeof(*created)) return result < 0 ? result : -EIO;
	__dolly_made(created->first);
	if (operation == DOLLY_SOCKET_PAIR) __dolly_made(created->second);
	return 0;
}

long __dolly_sys_socket(long domain, long type, long protocol)
{
	dolly_socket_descriptors created;
	const long result = create(DOLLY_SOCKET_CREATE, domain, type, protocol, &created);
	return result ? result : created.first;
}

long __dolly_sys_socketpair(long domain, long type, long protocol, long descriptors)
{
	if (!descriptors) return -EFAULT;
	dolly_socket_descriptors created;
	const long result = create(DOLLY_SOCKET_PAIR, domain, type, protocol, &created);
	if (result) return result;
	((int *)descriptors)[0] = created.first;
	((int *)descriptors)[1] = created.second;
	return 0;
}

/* BIND or CONNECT with the path of a local address. An abstract name (a
 * leading NUL) is the empty path here, as outside Linux. */
static long address_call(uint32_t operation, long descriptor, long address, long length)
{
	const struct sockaddr_un *named = (const struct sockaddr_un *)address;
	const size_t header = offsetof(struct sockaddr_un, sun_path);
	if (!named || (unsigned long)length < sizeof(named->sun_family)) return -EINVAL;
	if (named->sun_family != AF_UNIX) return -EAFNOSUPPORT;
	const size_t size = (unsigned long)length > header ? strnlen(named->sun_path, length - header) : 0;
	if (size == 0) return -ENOENT;
	if (size > DOLLY_SOCKET_PATH_MAX) return -ENAMETOOLONG;
	if (!valid(descriptor)) return -EBADF;
	const dolly_socket_request request = {(uint32_t)descriptor, 0};
	return empty(__dolly_call_with_path(operation, &request, sizeof(request), named->sun_path, size, NULL, 0));
}

long __dolly_sys_bind(long descriptor, long address, long length)
{
	return address_call(DOLLY_SOCKET_BIND, descriptor, address, length);
}

long __dolly_sys_connect(long descriptor, long address, long length)
{
	return address_call(DOLLY_SOCKET_CONNECT, descriptor, address, length);
}

/* A negative backlog asks for the most, as on Linux; the kernel bounds it. */
long __dolly_sys_listen(long descriptor, long backlog)
{
	return empty(socket_call(DOLLY_SOCKET_LISTEN, descriptor, (uint32_t)backlog, NULL, 0));
}

/* The path a socket or its peer was bound to; an unnamed socket's address is
 * its family alone. */
static long name(long descriptor, uint32_t which, long address, long length)
{
	struct sockaddr_un local = {.sun_family = AF_UNIX};
	const int64_t size = socket_call(DOLLY_SOCKET_NAME, descriptor, which, local.sun_path, DOLLY_SOCKET_PATH_MAX);
	if (size < 0) return size;
	socklen_t *capacity = (socklen_t *)length;
	if (!address || !capacity) return -EFAULT;
	const socklen_t full = offsetof(struct sockaddr_un, sun_path) + (size ? size + 1 : 0);
	memcpy((void *)address, &local, *capacity < full ? *capacity : full);
	*capacity = full;
	return 0;
}

long __dolly_sys_getsockname(long descriptor, long address, long length)
{
	return name(descriptor, 0, address, length);
}

long __dolly_sys_getpeername(long descriptor, long address, long length)
{
	return name(descriptor, DOLLY_SOCKET_PEER, address, length);
}

long __dolly_sys_accept4(long descriptor, long address, long length, long flags)
{
	if (flags & ~(SOCK_NONBLOCK | SOCK_CLOEXEC)) return -EINVAL;
	dolly_socket_descriptors accepted;
	const int64_t result = socket_call(DOLLY_SOCKET_ACCEPT, descriptor, descriptor_flags(flags),
	                                   &accepted, sizeof(accepted));
	if (result != sizeof(accepted)) return result < 0 ? result : -EIO;
	if (address) name(accepted.first, DOLLY_SOCKET_PEER, address, length);
	return __dolly_made(accepted.first);
}

long __dolly_sys_accept(long descriptor, long address, long length)
{
	return __dolly_sys_accept4(descriptor, address, length, 0);
}

long __dolly_sys_shutdown(long descriptor, long how)
{
	if (how != SHUT_RD && how != SHUT_WR && how != SHUT_RDWR) return -EINVAL;
	return empty(socket_call(DOLLY_SOCKET_SHUTDOWN, descriptor,
		(how != SHUT_WR ? DOLLY_SOCKET_SHUTDOWN_READ : 0) | (how != SHUT_RD ? DOLLY_SOCKET_SHUTDOWN_WRITE : 0),
		NULL, 0));
}

/* Gathers VECTORS into packets until all is sent or a send fails. Each takes
 * at least a byte or waits, so a blocking socket sends all and a nonblocking
 * one what fits; an error after some bytes returns them. A send to a peer
 * that is gone raises SIGPIPE unless MSG_NOSIGNAL, as on Linux. */
static long send_vectors(long descriptor, const struct iovec *vector, long count, long flags)
{
	if (flags & ~(MSG_DONTWAIT | MSG_NOSIGNAL)) return -EOPNOTSUPP;
	if (!valid(descriptor)) return -EBADF;
	struct { dolly_socket_request header; unsigned char bytes[CHUNK]; } packet;
	packet.header = (dolly_socket_request){(uint32_t)descriptor, flags & MSG_DONTWAIT ? DOLLY_SOCKET_DONTWAIT : 0};
	size_t completed = 0, offset = 0;
	do {
		size_t size = 0;
		for (long index = 0; index < count && size < CHUNK; ++index) {
			const size_t start = index == 0 ? offset : 0;
			const size_t part = vector[index].iov_len - start < CHUNK - size ? vector[index].iov_len - start : CHUNK - size;
			memcpy(packet.bytes + size, (const unsigned char *)vector[index].iov_base + start, part);
			size += part;
		}
		dolly_process_io_result response = {0};
		const int64_t result = dolly_process_call(DOLLY_SOCKET_SEND, &packet, sizeof(packet.header) + size,
		                                          &response, sizeof(response));
		if (result == -EPIPE && !completed && !(flags & MSG_NOSIGNAL)) __dolly_raise(SIGPIPE);
		if (result >= 0 && (result != sizeof(response) || response.size > size || (size && !response.size)))
			return completed ? (long)completed : -EIO;
		if (result < 0) return completed ? (long)completed : result;
		completed += response.size;
		size_t sent = response.size;
		while (count > 0 && sent >= vector[0].iov_len - offset) {
			sent -= vector[0].iov_len - offset;
			++vector;
			--count;
			offset = 0;
		}
		offset += sent;
	} while (count > 0);
	return completed;
}

/* A stream is connected: it takes no destination. */
long __dolly_sys_sendto(long descriptor, long buffer, long length, long flags, long address, long address_length)
{
	if (address) return -EISCONN;
	const struct iovec vector = {(void *)buffer, length};
	return send_vectors(descriptor, &vector, 1, flags);
}

/* Descriptors and credentials do not travel: control data is refused. */
long __dolly_sys_sendmsg(long descriptor, long message, long flags)
{
	const struct msghdr *header = (const struct msghdr *)message;
	if (header->msg_controllen) return -EOPNOTSUPP;
	if (header->msg_name) return -EISCONN;
	return send_vectors(descriptor, header->msg_iov, header->msg_iovlen, flags);
}

/* As read with a flag. A receive raises no SIGPIPE, so MSG_NOSIGNAL is met by
 * doing nothing, as on Linux. */
static long receive(long descriptor, void *buffer, size_t length, long flags)
{
	if (flags & ~(MSG_DONTWAIT | MSG_NOSIGNAL)) return -EOPNOTSUPP;
	return socket_call(DOLLY_SOCKET_RECEIVE, descriptor, flags & MSG_DONTWAIT ? DOLLY_SOCKET_DONTWAIT : 0,
	                   buffer, length > DOLLY_PROCESS_PACKET_LIMIT ? DOLLY_PROCESS_PACKET_LIMIT : length);
}

/* A stream reports no source. */
long __dolly_sys_recvfrom(long descriptor, long buffer, long length, long flags, long address, long address_length)
{
	if (address && address_length) *(socklen_t *)address_length = 0;
	return receive(descriptor, (void *)buffer, length, flags);
}

long __dolly_sys_recvmsg(long descriptor, long message, long flags)
{
	struct msghdr *header = (struct msghdr *)message;
	unsigned char bytes[CHUNK];
	size_t size = 0;
	for (int index = 0; index < header->msg_iovlen; ++index) size += header->msg_iov[index].iov_len;
	const long received = receive(descriptor, bytes, size < CHUNK ? size : CHUNK, flags);
	for (long index = 0, offset = 0; offset < received; ++index) {
		const size_t room = header->msg_iov[index].iov_len, left = received - offset;
		const size_t part = room < left ? room : left;
		memcpy(header->msg_iov[index].iov_base, bytes + offset, part);
		offset += part;
	}
	if (received >= 0) header->msg_namelen = header->msg_controllen = header->msg_flags = 0;
	return received;
}

/* Fixed answers about a descriptor the kernel confirms is a socket. */
static long probe(long descriptor)
{
	char path[DOLLY_SOCKET_PATH_MAX];
	const int64_t result = socket_call(DOLLY_SOCKET_NAME, descriptor, 0, path, sizeof(path));
	return result < 0 ? result : 0;
}

long __dolly_sys_getsockopt(long descriptor, long level, long option, long value, long length)
{
	const long probed = probe(descriptor);
	if (probed) return probed;
	if (level != SOL_SOCKET || (option != SO_TYPE && option != SO_ERROR)) return -ENOPROTOOPT;
	socklen_t *size = (socklen_t *)length;
	const int answer = option == SO_TYPE ? SOCK_STREAM : 0;
	if (!value || !size || *size < sizeof(answer)) return -EINVAL;
	memcpy((void *)value, &answer, sizeof(answer));
	*size = sizeof(answer);
	return 0;
}

long __dolly_sys_setsockopt(long descriptor, long level, long option, long value, long length)
{
	const long probed = probe(descriptor);
	return probed ? probed : -ENOPROTOOPT;
}
