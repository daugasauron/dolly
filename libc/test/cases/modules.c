/* Dynamic loading (dso@0): this file built with -DMODULE -shared is the
 * module, beside the program as NAME.so; built with -rdynamic it is the
 * program, which loads it. Both share one libc: its errno, environment, heap,
 * stdio and function table. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#ifdef MODULE
int module_value = 41;
int module_constructed;
static _Thread_local int module_local = 5;

__attribute__((constructor)) static void construct(void) { module_constructed = getpid() > 0; }

int module_add(int value) { return value + module_value + module_local; }
/* The program's errno: a failed call here sets what the program reads. */
int module_close_badly(void) { return close(-1); }
const char *module_getenv(const char *name) { return getenv(name); }
/* The heap: allocated here, freed by the program. */
char *module_format(int value)
{
	char *text = NULL;
	return asprintf(&text, "value %d", value) < 0 ? NULL : text;
}
/* The function table: a pointer of the program called here. */
void module_sort(int *values, size_t count, int (*compare)(const void *, const void *))
{
	qsort(values, count, sizeof(*values), compare);
}
int module_print(FILE *file) { return fprintf(file, "from the module\n"); }
#else
#include "check.h"

static int descending(const void *left, const void *right)
{
	return *(const int *)right - *(const int *)left;
}

int main(void)
{
	char path[256] = {0};
	CHECK(readlink("/proc/self/exe", path, sizeof(path) - 4) > 0);
	strcat(path, ".so");
	CHECK(dlopen("/no/such/module.so", RTLD_NOW) == NULL && dlerror() != NULL);
	void *module = dlopen(path, RTLD_NOW | RTLD_LOCAL);
	CHECK(module != NULL);
	if (!module) return fprintf(stderr, "%s\n", dlerror()), 1;
	CHECK(dlsym(module, "module_absent") == NULL && dlerror() != NULL && dlerror() == NULL);

	int *constructed = dlsym(module, "module_constructed");
	int *value = dlsym(module, "module_value");
	int (*add)(int) = (int (*)(int))dlsym(module, "module_add");
	CHECK(constructed && *constructed == 1);
	CHECK(value && *value == 41 && add && add(1) == 47);
	*value = 1;
	CHECK(add(1) == 7);

	int (*close_badly)(void) = (int (*)(void))dlsym(module, "module_close_badly");
	errno = 0;
	CHECK(close_badly && close_badly() == -1 && errno == EBADF);

	const char *(*get)(const char *) = (const char *(*)(const char *))dlsym(module, "module_getenv");
	CHECK(setenv("MODULE_CHECK", "shared", 1) == 0 && get && get("MODULE_CHECK") && !strcmp(get("MODULE_CHECK"), "shared"));

	char *(*format)(int) = (char *(*)(int))dlsym(module, "module_format");
	char *text = format ? format(7) : NULL;
	CHECK(text && !strcmp(text, "value 7"));
	free(text);

	void (*sort)(int *, size_t, int (*)(const void *, const void *)) =
		(void (*)(int *, size_t, int (*)(const void *, const void *)))dlsym(module, "module_sort");
	int values[] = {2, 9, 4};
	if (sort) sort(values, 3, descending);
	CHECK(sort && values[0] == 9 && values[1] == 4 && values[2] == 2);

	int (*print)(FILE *) = (int (*)(FILE *))dlsym(module, "module_print");
	char buffer[64] = {0};
	FILE *memory = fmemopen(buffer, sizeof(buffer), "w");
	CHECK(memory && print && print(memory) == 16 && fclose(memory) == 0 && !strcmp(buffer, "from the module\n"));

	CHECK(dlclose(module) == 0);
	return failures != 0;
}
#endif
