/* Dynamic loading in a program with threads (threads@0): built as modules.c
 * is, and with -pthread. A module the main thread loads is placed in every
 * thread's Worker, that of a thread started before the load included, and
 * keeps its thread-locals per thread. */
#define _GNU_SOURCE
#ifdef MODULE
static _Thread_local int calls;

int module_count(void) { return ++calls; }
#else
#include <dlfcn.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include "check.h"

static int (*count)(void);
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t loaded = PTHREAD_COND_INITIALIZER;
static int ready;

/* Started before the load: it waits, then calls the module in its own Worker. */
static void *before(void *unused)
{
	pthread_mutex_lock(&lock);
	while (!ready) pthread_cond_wait(&loaded, &lock);
	pthread_mutex_unlock(&lock);
	return (void *)(intptr_t)(count() == 1 && count() == 2);
}

static void *after(void *unused)
{
	return (void *)(intptr_t)(count() == 1);
}

int main(void)
{
	pthread_t early, late;
	CHECK(pthread_create(&early, NULL, before, NULL) == 0);
	char path[256] = {0};
	CHECK(readlink("/proc/self/exe", path, sizeof(path) - 4) > 0);
	strcat(path, ".so");
	void *module = dlopen(path, RTLD_NOW);
	if (!module) return fprintf(stderr, "%s\n", dlerror()), 1;
	count = (int (*)(void))dlsym(module, "module_count");
	CHECK(count && count() == 1 && count() == 2);

	pthread_mutex_lock(&lock);
	ready = 1;
	pthread_cond_broadcast(&loaded);
	pthread_mutex_unlock(&lock);
	void *result = NULL;
	CHECK(pthread_join(early, &result) == 0 && result == (void *)1);
	CHECK(pthread_create(&late, NULL, after, NULL) == 0 && pthread_join(late, &result) == 0 && result == (void *)1);
	CHECK(count() == 3);
	CHECK(dlclose(module) == 0);
	return failures != 0;
}
#endif
