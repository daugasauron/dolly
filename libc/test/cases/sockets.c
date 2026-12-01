/* Local stream sockets, sockets@0's (linked with -ldolly-sockets, whose client
 * defines the socket calls ahead of libc): a pair, and a listener on a path
 * that a child connects to. The case runs itself as the child (argv[1] the
 * path). */
#define _GNU_SOURCE
#include <errno.h>
#include <spawn.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>
#include "check.h"

extern char **environ;

static struct sockaddr_un address(const char *path)
{
	struct sockaddr_un named = {.sun_family = AF_UNIX};
	strncpy(named.sun_path, path, sizeof(named.sun_path) - 1);
	return named;
}

static int child(const char *path)
{
	const int peer = socket(AF_UNIX, SOCK_STREAM, 0);
	const struct sockaddr_un named = address(path);
	char text[8] = {0};
	if (peer < 0 || connect(peer, (const struct sockaddr *)&named, sizeof(named))) return 2;
	if (send(peer, "child", 5, 0) != 5) return 3;
	if (recv(peer, text, sizeof(text) - 1, 0) != 6 || strcmp(text, "parent")) return 4;
	return close(peer) ? 5 : 0;
}

int main(int argc, char **argv)
{
	if (argc > 1) return child(argv[1]);
	int pair[2];
	char text[16] = {0};
	CHECK(socketpair(AF_UNIX, SOCK_STREAM, 0, pair) == 0);
	CHECK(write(pair[0], "ping", 4) == 4 && read(pair[1], text, sizeof(text)) == 4 && !memcmp(text, "ping", 4));
	CHECK(send(pair[1], "pong", 4, 0) == 4 && recv(pair[0], text, sizeof(text), 0) == 4 && !memcmp(text, "pong", 4));
	CHECK(shutdown(pair[0], SHUT_WR) == 0 && read(pair[1], text, sizeof(text)) == 0);
	CHECK(close(pair[0]) == 0 && close(pair[1]) == 0);

	char path[64];
	snprintf(path, sizeof(path), "/tmp/sockets-%d", (int)getpid());
	unlink(path);
	const struct sockaddr_un named = address(path);
	const int listener = socket(AF_UNIX, SOCK_STREAM, 0);
	CHECK(listener >= 0 && bind(listener, (const struct sockaddr *)&named, sizeof(named)) == 0 && listen(listener, 1) == 0);
	char self[256] = {0};
	CHECK(readlink("/proc/self/exe", self, sizeof(self) - 1) > 0);
	char *arguments[] = {"sockets", path, NULL};
	pid_t pid;
	CHECK(posix_spawn(&pid, self, NULL, NULL, arguments, environ) == 0);
	const int connection = accept(listener, NULL, NULL);
	memset(text, 0, sizeof(text));
	CHECK(connection >= 0 && recv(connection, text, sizeof(text), 0) == 5 && !strcmp(text, "child"));
	CHECK(send(connection, "parent", 6, 0) == 6);
	int status;
	CHECK(waitpid(pid, &status, 0) == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0);
	CHECK(close(connection) == 0 && close(listener) == 0 && unlink(path) == 0);
	return failures != 0;
}
