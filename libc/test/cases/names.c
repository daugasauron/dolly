/* Names without a network: numeric addresses and ports convert, a host name
 * resolves to nothing, and a socket of the internet's families is refused. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <string.h>
#include <sys/socket.h>
#include "check.h"

int main(void)
{
	struct addrinfo hints = {.ai_family = AF_INET, .ai_socktype = SOCK_STREAM}, *found = NULL;
	CHECK(getaddrinfo("127.0.0.1", "8080", &hints, &found) == 0 && found);
	if (found) {
		const struct sockaddr_in *address = (const struct sockaddr_in *)found->ai_addr;
		CHECK(found->ai_family == AF_INET && ntohs(address->sin_port) == 8080);
		char host[64], service[16];
		CHECK(getnameinfo(found->ai_addr, found->ai_addrlen, host, sizeof(host), service, sizeof(service),
		                  NI_NUMERICHOST | NI_NUMERICSERV) == 0 && !strcmp(host, "127.0.0.1") && !strcmp(service, "8080"));
		freeaddrinfo(found);
	}
	hints.ai_flags = AI_NUMERICHOST;
	CHECK(getaddrinfo("not-a-number", "80", &hints, &found) == EAI_NONAME);
	hints.ai_flags = 0;
	CHECK(getaddrinfo("name.invalid", "80", &hints, &found) != 0);
	struct in6_addr six;
	CHECK(inet_pton(AF_INET6, "::1", &six) == 1);
	CHECK(socket(AF_INET, SOCK_STREAM, 0) == -1);
	return failures != 0;
}
