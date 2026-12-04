/* Mappings: anonymous, a private copy of a file, a shared one written back. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include "check.h"

int main(void)
{
	char *anonymous = mmap(NULL, 100000, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	CHECK(anonymous != MAP_FAILED && !anonymous[0] && !anonymous[99999]);
	memset(anonymous, 1, 100000);
	CHECK(munmap(anonymous + 4096, 4096) == -1 && errno == EINVAL);
	CHECK(munmap(anonymous, 100000) == 0);
	CHECK(mmap(NULL, 4096, PROT_READ | PROT_EXEC, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0) == MAP_FAILED);

	char path[] = "/tmp/mappings-XXXXXX";
	const int file = mkstemp(path);
	CHECK(file >= 0 && write(file, "0123456789", 10) == 10);
	char *copy = mmap(NULL, 10, PROT_READ | PROT_WRITE, MAP_PRIVATE, file, 0);
	CHECK(copy != MAP_FAILED && !memcmp(copy, "0123456789", 10));
	copy[0] = 'X';
	CHECK(munmap(copy, 10) == 0);
	char *shared = mmap(NULL, 10, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
	CHECK(shared != MAP_FAILED && shared[0] == '0');
	shared[0] = 'S';
	CHECK(msync(shared, 10, MS_SYNC) == 0);
	char byte = 0;
	CHECK(pread(file, &byte, 1, 0) == 1 && byte == 'S');
	shared[1] = 'T';
	CHECK(close(file) == 0 && munmap(shared, 10) == 0);
	const int again = open(path, O_RDONLY);
	char text[11] = {0};
	CHECK(read(again, text, 10) == 10 && !strcmp(text, "ST23456789"));
	CHECK(mmap(NULL, 10, PROT_READ | PROT_WRITE, MAP_SHARED, again, 0) == MAP_FAILED && errno == EACCES);
	int ends[2];
	CHECK(pipe(ends) == 0 && mmap(NULL, 10, PROT_READ, MAP_PRIVATE, ends[0], 0) == MAP_FAILED && errno == ENODEV);
	CHECK(close(again) == 0 && unlink(path) == 0);
	return failures != 0;
}
