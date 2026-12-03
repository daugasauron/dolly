/* Threads (built with -pthread both ways, as every threads* case): each
 * thread's stack, mutexes, barriers, once, thread-specific data and its destructors, semaphores,
 * thread-local storage and errno, detached threads in number, C11 threads, a
 * signal and SIGCHLD reaching the main thread inside pthread_join, a robust
 * mutex its owner left, with priority inheritance too, a priority-inheritance
 * mutex a thread waits for, a thread woken by a pipe at once, and vfork refused
 * while another thread runs. The signal is
 * the kernel's (dolly_kill), which a waiting thread takes. After
 * test/fixtures/threads-pthread.c. */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pthread.h>
#include <semaphore.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <threads.h>
#include <time.h>
#include <unistd.h>
#include <dolly/runtime.h>
#include "check.h"

extern char **environ;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER, robust, inherited;
static pthread_barrier_t barrier;
static pthread_once_t once = PTHREAD_ONCE_INIT;
static pthread_key_t key;
static sem_t done;
static atomic_int destroyed;
static int count, initialized, main_tid, shared_fd, ping[2], pong[2];
static _Thread_local int local = 17;
static volatile sig_atomic_t caught_tid, child_signals;

/* The stack pthread_getattr_np reports holds the caller's frame, the main
 * thread's too (CPython sizes its C recursion limit by it). */
static int on_own_stack(void)
{
	pthread_attr_t attributes;
	void *stack;
	size_t size;
	char here;
	if (pthread_getattr_np(pthread_self(), &attributes) || pthread_attr_getstack(&attributes, &stack, &size)) return 0;
	pthread_attr_destroy(&attributes);
	return &here >= (char *)stack && &here < (char *)stack + size;
}

static void initialize(void) { ++initialized; }
static void destroy(void *value) { if (value == (void *)29) atomic_fetch_add(&destroyed, 1); }
static void caught(int number) { caught_tid = gettid(); }
static void child_exited(int number) { child_signals = 1; }
static int c11(void *argument) { return (int)(long)argument; }

static void *work(void *argument)
{
	const long id = (long)argument;
	CHECK(local == 17 && gettid() != main_tid && on_own_stack());
	local = id;
	CHECK(pthread_once(&once, initialize) == 0 && pthread_setspecific(key, (void *)29) == 0);
	unsigned char *mapped = mmap(NULL, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	CHECK(mapped != MAP_FAILED);
	memset(mapped, id, 65536);
	const int waited = pthread_barrier_wait(&barrier);
	CHECK(waited == 0 || waited == PTHREAD_BARRIER_SERIAL_THREAD);
	for (int i = 0; i < 16; ++i) {
		const unsigned char byte = id;
		CHECK(write(shared_fd, &byte, 1) == 1);
	}
	CHECK(mapped[0] == id && mapped[65535] == id && munmap(mapped, 65536) == 0);
	errno = id + 100;
	for (int i = 0; i < 1000; ++i) {
		const size_t size = 65536 + i;
		unsigned char *memory = malloc(size);
		CHECK(memory != NULL);
		memory[0] = id;
		memory[size - 1] = id + 1;
		pthread_mutex_lock(&lock);
		++count;
		pthread_mutex_unlock(&lock);
		CHECK(memory[0] == id && memory[size - 1] == id + 1);
		free(memory);
	}
	CHECK(local == id && errno == id + 100);
	CHECK(sem_post(&done) == 0);
	return (void *)(id + 30);
}

static void *detached(void *argument)
{
	sem_post(&done);
	return argument;
}

static void *signal_sender(void *unused)
{
	usleep(20000);
	dolly_kill(getpid(), SIGTERM);
	for (int i = 0; i < 2000 && !caught_tid; ++i) usleep(1000);
	return caught_tid ? (void *)321 : NULL;
}

static void *spawn_child(void *unused)
{
	pid_t child;
	char *arguments[] = {"true", NULL};
	if (posix_spawnp(&child, "true", NULL, NULL, arguments, environ)) return NULL;
	for (int i = 0; i < 2000 && !child_signals; ++i) usleep(1000);
	return waitpid(child, NULL, 0) == child && child_signals ? (void *)1 : NULL;
}

static void *leave_locked(void *unused)
{
	pthread_mutex_lock(&robust);
	return NULL;
}

static void *take_inherited(void *unused)
{
	return pthread_mutex_lock(&inherited) == 0 && pthread_mutex_unlock(&inherited) == 0 ? (void *)1 : NULL;
}

/* Echoes bytes until a zero, waiting in poll like an async runtime's driver. */
static void *echo(void *unused)
{
	struct pollfd readable = {ping[0], POLLIN, 0};
	unsigned char byte = 1;
	while (byte && poll(&readable, 1, -1) == 1 && read(ping[0], &byte, 1) == 1) write(pong[1], &byte, 1);
	return NULL;
}

int main(void)
{
	main_tid = gettid();
	CHECK(on_own_stack());
	CHECK(sched_yield() == 0 && sysconf(_SC_NPROCESSORS_ONLN) > 1);
	char path[] = "/tmp/threads-XXXXXX";
	shared_fd = mkstemp(path);
	pthread_t workers[4];
	CHECK(shared_fd >= 0 && pthread_barrier_init(&barrier, NULL, 4) == 0);
	CHECK(pthread_key_create(&key, destroy) == 0 && sem_init(&done, 0, 0) == 0);
	for (long i = 0; i < 4; ++i) CHECK(pthread_create(&workers[i], NULL, work, (void *)(i + 1)) == 0);
	for (long i = 0; i < 4; ++i) {
		void *result = NULL;
		CHECK(sem_wait(&done) == 0 && pthread_join(workers[i], &result) == 0 && result == (void *)(i + 31));
	}
	CHECK(count == 4000 && initialized == 1 && atomic_load(&destroyed) == 4 && local == 17);
	CHECK(lseek(shared_fd, 0, SEEK_CUR) == 64 && close(shared_fd) == 0 && unlink(path) == 0);
	CHECK(pthread_key_delete(key) == 0 && pthread_barrier_destroy(&barrier) == 0);

	pthread_attr_t attributes;
	CHECK(pthread_attr_init(&attributes) == 0);
	CHECK(pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED) == 0);
	for (int i = 0; i < 100; ++i) {
		pthread_t child;
		CHECK(pthread_create(&child, &attributes, detached, NULL) == 0 && sem_wait(&done) == 0);
	}
	CHECK(pthread_attr_destroy(&attributes) == 0 && sem_destroy(&done) == 0);

	thrd_t thread;
	int result = 0;
	CHECK(thrd_create(&thread, c11, (void *)123) == thrd_success);
	CHECK(thrd_join(thread, &result) == thrd_success && result == 123);

	struct sigaction on_term = {.sa_handler = caught}, on_child = {.sa_handler = child_exited};
	pthread_t helper;
	void *joined = NULL;
	CHECK(sigaction(SIGTERM, &on_term, NULL) == 0);
	CHECK(pthread_create(&helper, NULL, signal_sender, NULL) == 0);
	CHECK(pthread_join(helper, &joined) == 0 && joined == (void *)321 && caught_tid == main_tid);
	CHECK(sigaction(SIGCHLD, &on_child, NULL) == 0);
	CHECK(pthread_create(&helper, NULL, spawn_child, NULL) == 0);
	CHECK(pthread_join(helper, &joined) == 0 && joined);

	for (int protocol = PTHREAD_PRIO_NONE; protocol <= PTHREAD_PRIO_INHERIT; ++protocol) {
		pthread_mutexattr_t mutex_attributes;
		CHECK(pthread_mutexattr_init(&mutex_attributes) == 0);
		CHECK(pthread_mutexattr_setrobust(&mutex_attributes, PTHREAD_MUTEX_ROBUST) == 0);
		CHECK(pthread_mutexattr_setprotocol(&mutex_attributes, protocol) == 0);
		CHECK(pthread_mutex_init(&robust, &mutex_attributes) == 0);
		CHECK(pthread_create(&helper, NULL, leave_locked, NULL) == 0 && pthread_join(helper, NULL) == 0);
		CHECK(pthread_mutex_lock(&robust) == EOWNERDEAD && pthread_mutex_consistent(&robust) == 0);
		CHECK(pthread_mutex_unlock(&robust) == 0 && pthread_mutex_destroy(&robust) == 0);
	}
	pthread_mutexattr_t inheriting;
	CHECK(pthread_mutexattr_init(&inheriting) == 0);
	CHECK(pthread_mutexattr_setprotocol(&inheriting, PTHREAD_PRIO_INHERIT) == 0);
	CHECK(pthread_mutex_init(&inherited, &inheriting) == 0 && pthread_mutex_lock(&inherited) == 0);
	CHECK(pthread_create(&helper, NULL, take_inherited, NULL) == 0);
	usleep(20000);
	CHECK(pthread_mutex_trylock(&inherited) == EBUSY);
	CHECK(pthread_mutex_unlock(&inherited) == 0 && pthread_join(helper, &joined) == 0 && joined);

	CHECK(pipe(ping) == 0 && pipe(pong) == 0 && pthread_create(&helper, NULL, echo, NULL) == 0);
	/* A vfork child would rewrite the descriptors the other threads use. */
	CHECK(vfork() == -1 && errno == ENOSYS);
	struct timespec started, finished;
	clock_gettime(CLOCK_MONOTONIC, &started);
	for (unsigned char byte = 100; byte; --byte) {
		unsigned char echoed = 0;
		CHECK(write(ping[1], &byte, 1) == 1 && read(pong[0], &echoed, 1) == 1 && echoed == byte);
	}
	clock_gettime(CLOCK_MONOTONIC, &finished);
	CHECK(write(ping[1], "", 1) == 1 && pthread_join(helper, NULL) == 0);
	CHECK((finished.tv_sec - started.tv_sec) * 1000 + (finished.tv_nsec - started.tv_nsec) / 1000000 < 500);
	return failures != 0;
}
