/* Without sockets@0, whose client defines socket and its kin ahead of libc
 * (host/sockets/client.c), no address family is Dolly's. */
#include <errno.h>
#include "dolly.h"

long __dolly_sys_socket(long domain, long type, long protocol)
{
	return -EAFNOSUPPORT;
}

long __dolly_sys_socketpair(long domain, long type, long protocol, long descriptors)
{
	return -EAFNOSUPPORT;
}
