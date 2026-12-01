/* Dynamic loading in a program without dso@0's client refuses (ENOSYS) and
 * says why once; dladdr names the program for its own functions and data. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <string.h>
#include "check.h"

static int data = 1;

int main(int argc, char **argv)
{
	errno = 0;
	CHECK(dlopen(NULL, RTLD_NOW) == NULL && errno == ENOSYS);
	CHECK(dlerror() != NULL && dlerror() == NULL);
	CHECK(dlsym(RTLD_DEFAULT, "main") == NULL && dlerror() != NULL);
	Dl_info info;
	CHECK(dladdr((void *)main, &info) == 1 && strstr(info.dli_fname, "loading"));
	CHECK(dladdr(&data, &info) == 1);
	void *heap = malloc(16);
	CHECK(dladdr(heap, &info) == 0);
	free(heap);
	return failures != 0;
}
