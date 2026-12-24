/* The process: its ids, its one user, its limits and its entropy. */
#include <errno.h>
#include <limits.h>
#include <string.h>
#include <sys/random.h>
#include <sys/resource.h>
#include <sys/sysinfo.h>
#include <sys/utsname.h>
#include <time.h>
#include "dolly.h"
#include "pthread_impl.h"

weak int dolly_thread_self(void);

static long process_id(int parent)
{
	dolly_process_info_response response;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_INFO, NULL, 0, &response, sizeof(response));
	if (result < 0) return result;
	if (result != sizeof(response) || !response.pid || response.pid > INT32_MAX || response.parent_pid > INT32_MAX)
		return -EIO;
	return parent ? response.parent_pid : response.pid;
}

/* A process keeps its pid, exec included; its parent is 0 once that ends. */
long __dolly_sys_getpid(void)
{
	static long pid;
	if (pid <= 0) pid = process_id(0);
	return pid;
}

long __dolly_sys_getppid(void)
{
	return process_id(1);
}

long __dolly_sys_gettid(void)
{
	return __pthread_self()->tid;
}

/* The main thread's id, as musl's startup asks: threads@0's in a program
 * linked with -pthread, so that no thread's id is another's; otherwise the
 * process is its one thread. */
long __dolly_sys_set_tid_address(long address)
{
	const int tid = dolly_thread_self ? dolly_thread_self() : 0;
	return tid > 0 ? tid : __dolly_sys_getpid();
}

/* One user, id 0. A process may set the ids it has, as POSIX allows, and no
 * other (-1 leaves an id as it is). */
long __dolly_sys_getuid(void) { return 0; }
long __dolly_sys_geteuid(void) { return 0; }
long __dolly_sys_getgid(void) { return 0; }
long __dolly_sys_getegid(void) { return 0; }

static long ids(long real, long effective, long saved)
{
	unsigned *values[3] = {(unsigned *)real, (unsigned *)effective, (unsigned *)saved};
	for (int index = 0; index < 3; ++index) *values[index] = 0;
	return 0;
}

long __dolly_sys_getresuid(long real, long effective, long saved) { return ids(real, effective, saved); }
long __dolly_sys_getresgid(long real, long effective, long saved) { return ids(real, effective, saved); }

/* The one user's one group is 0. */
long __dolly_sys_getgroups(long size, long list)
{
	if (size < 0) return -EINVAL;
	if (size > 0) *(gid_t *)list = 0;
	return 1;
}

/* The one user holds no privilege to change its groups, its root or the
 * domain's name. */
long __dolly_sys_setgroups(long count, long list)
{
	return count > NGROUPS_MAX ? -EINVAL : -EPERM;
}

long __dolly_sys_chroot(long path)
{
	return -EPERM;
}

long __dolly_sys_setdomainname(long name, long length)
{
	return -EPERM;
}

static long set_ids(long real, long effective, long saved)
{
	const unsigned unchanged = -1;
	const unsigned values[3] = {real, effective, saved};
	for (int index = 0; index < 3; ++index)
		if (values[index] && values[index] != unchanged) return -EPERM;
	return 0;
}

long __dolly_sys_setuid(long id) { return set_ids(id, id, id); }
long __dolly_sys_setgid(long id) { return set_ids(id, id, id); }
long __dolly_sys_setreuid(long real, long effective) { return set_ids(real, effective, -1); }
long __dolly_sys_setregid(long real, long effective) { return set_ids(real, effective, -1); }
long __dolly_sys_setresuid(long real, long effective, long saved) { return set_ids(real, effective, saved); }
long __dolly_sys_setresgid(long real, long effective, long saved) { return set_ids(real, effective, saved); }

/* Dolly has no process groups: each process is its own group, and is told
 * that it leads a session, whether or not it was spawned to lead one that its
 * parent's end does not reach (docs/process-model.md). */
static long own_group(long pid)
{
	if (pid == 0) return __dolly_sys_getpid();
	if (pid < 0) return -ESRCH;
	const long result = __dolly_sys_kill(pid, 0);
	return result ? result : pid;
}

long __dolly_sys_getpgid(long pid) { return own_group(pid); }
long __dolly_sys_getsid(long pid) { return own_group(pid); }

/* A process is in its own group already; it joins no other. */
long __dolly_sys_setpgid(long pid, long group)
{
	const long self = __dolly_sys_getpid();
	return (pid == 0 || pid == self) && (group == 0 || group == self) ? 0 : -EPERM;
}

/* It leads its group already. A vfork child's program is spawned to lead a session. */
long __dolly_sys_setsid(void)
{
	return __dolly_vfork_child ? __dolly_vfork_session() : -EPERM;
}

/* No permission bits: the mask is kept for programs that read it back. */
long __dolly_sys_umask(long mask)
{
	static int current = 022;
	return __atomic_exchange_n(&current, mask & 0777, __ATOMIC_SEQ_CST);
}

long __dolly_sys_uname(long information)
{
	*(struct utsname *)information = (struct utsname){
		.sysname = "Dolly", .nodename = "dolly", .release = "0", .version = "dolly-process-0", .machine = "wasm64",
	};
	return 0;
}

/* The caller's address limit (RLIMIT_AS, and RLIMIT_DATA as the same), the
 * kernel's: the ceiling of the memory a program it or a child starts gets. Its
 * hard limit is none: there is no privilege to keep it. */
static long memory_limit(long pid, const struct rlimit *wanted, struct rlimit *old)
{
	if (pid != 0 && pid != __dolly_sys_getpid()) return -EPERM;
	if (wanted && (wanted->rlim_cur == 0 || wanted->rlim_cur > wanted->rlim_max)) return -EINVAL;
	const uint64_t limit = wanted ? wanted->rlim_cur : 0;
	uint64_t previous;
	const int64_t result = dolly_process_call(DOLLY_PROCESS_MEMORY_LIMIT, wanted ? &limit : NULL,
		wanted ? sizeof(limit) : 0, &previous, sizeof(previous));
	/* A kernel from before address limits (a round's first pass) has none to report. */
	if (result == -ENOSYS && !wanted) previous = RLIM_INFINITY;
	else if (result < 0) return result;
	else if (result != sizeof(previous)) return -EIO;
	if (old) *old = (struct rlimit){previous, RLIM_INFINITY};
	return 0;
}

/* The other limits every process has, which nothing can change: the kernel's
 * descriptor and process tables, and the stack. Setting one to what it is
 * succeeds; any other value is refused. */
long __dolly_sys_prlimit64(long pid, long resource, long new_limit, long old_limit)
{
	if (resource == RLIMIT_AS || resource == RLIMIT_DATA)
		return memory_limit(pid, (const struct rlimit *)new_limit, (struct rlimit *)old_limit);
	const rlim_t limit = resource == RLIMIT_NOFILE ? 1024 : resource == RLIMIT_NPROC ? 56
		: resource == RLIMIT_STACK ? (rlim_t)8 << 20 : RLIM_INFINITY;
	const struct rlimit *wanted = (const struct rlimit *)new_limit;
	if (wanted && (wanted->rlim_cur != limit || wanted->rlim_max != limit)) return -EPERM;
	if (old_limit) *(struct rlimit *)old_limit = (struct rlimit){limit, limit};
	return 0;
}

/* One scheduling priority, nice 0, which the kernel's encoding gives as 20
 * (musl's getpriority answers 20 minus it): setting it is all that succeeds. */
static long priority_target(long which, long who)
{
	if (which != PRIO_PROCESS && which != PRIO_PGRP && which != PRIO_USER) return -EINVAL;
	if (who == 0 || (which == PRIO_USER ? 0 : !__dolly_sys_kill(who, 0))) return 0;
	return -ESRCH;
}

long __dolly_sys_getpriority(long which, long who)
{
	const long target = priority_target(which, who);
	return target < 0 ? target : 20;
}

long __dolly_sys_setpriority(long which, long who, long priority)
{
	const long target = priority_target(which, who);
	return target < 0 ? target : priority == 0 ? 0 : -EPERM;
}

/* Dolly does not account CPU time (time.c): a process's user time is the
 * time since it started, its system time and its children's times zero. */
long __dolly_sys_getrusage(long who, long usage)
{
	if (who != RUSAGE_SELF && who != RUSAGE_THREAD && who != RUSAGE_CHILDREN) return -EINVAL;
	struct timespec used = {0};
	if (who != RUSAGE_CHILDREN) {
		const long result = __dolly_sys_clock_gettime(CLOCK_PROCESS_CPUTIME_ID, (long)&used);
		if (result) return result;
	}
	*(struct rusage *)usage = (struct rusage){.ru_utime = {used.tv_sec, used.tv_nsec / 1000}};
	return 0;
}

/* The memory a process has is what its memory has grown to, and all of it is
 * its own; it grows on demand to the program's maximum. No load average is
 * kept (getloadavg refuses) and the kernel counts no processes for one. */
long __dolly_sys_sysinfo(long information)
{
	const size_t memory = __builtin_wasm_memory_size(0) * PAGESIZE;
	*(struct sysinfo *)information = (struct sysinfo){
		.uptime = __dolly_monotonic_now() / 1000000000u, .totalram = memory, .freeram = memory, .mem_unit = 1,
	};
	return 0;
}

long __dolly_sys_getrandom(long buffer, long length, long flags)
{
	if (flags & ~(GRND_NONBLOCK | GRND_RANDOM)) return -EINVAL;
	unsigned char *cursor = (unsigned char *)buffer;
	for (size_t remaining = length; remaining;) {
		const size_t chunk = remaining > DOLLY_PROCESS_PACKET_LIMIT ? DOLLY_PROCESS_PACKET_LIMIT : remaining;
		const int64_t result = dolly_process_call(DOLLY_PROCESS_RANDOM, NULL, 0, cursor, chunk);
		if (result < 0) return result;
		if (result != (int64_t)chunk) return -EIO;
		cursor += chunk;
		remaining -= chunk;
	}
	return length;
}
