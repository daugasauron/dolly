// What Emscripten's emscripten_libc_stubs.o and emscripten_syscall_stubs.o
// defined, which the process sysroot leaves out (scripts/prepare-process-sysroot.sh):
// the same answers where they are true for Dolly, honest ones where they claimed
// what did not happen. execve, fork, vfork, posix_spawn, popen, pclose and flock,
// and the system calls of process ids, priorities, waits, limits, madvise and
// mprotect are Dolly's own elsewhere; getdate is musl's (scripts/build.sh).
#define _GNU_SOURCE
#include <errno.h>
#include <grp.h>
#include <pwd.h>
#include <signal.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/times.h>
#include <sys/wait.h>
#include <sys/xattr.h>
#include <time.h>
#include <unistd.h>

// The process's times as getrusage reports them, in clock ticks.
clock_t times(struct tms *buffer) {
  struct timespec now, used;
  if (clock_gettime(CLOCK_MONOTONIC, &now) != 0 ||
      clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &used) != 0) return (clock_t)-1;
  const long ticks = sysconf(_SC_CLK_TCK);
  if (buffer != NULL)
    *buffer = (struct tms){.tms_utime = used.tv_sec * ticks + used.tv_nsec / (1000000000 / ticks)};
  return now.tv_sec * ticks + now.tv_nsec / (1000000000 / ticks);
}

// waitpid's answer for a child, or any (P_ALL), that exits. No child stops or
// continues, and a child cannot be looked at and left waitable (WNOWAIT).
int waitid(idtype_t type, id_t id, siginfo_t *information, int options) {
  if (information == NULL || !(type == P_ALL || (type == P_PID && id > 0 && id <= INT32_MAX)) ||
      !(options & WEXITED) || (options & ~(WEXITED | WSTOPPED | WCONTINUED | WNOHANG))) {
    errno = EINVAL;
    return -1;
  }
  int status;
  const pid_t pid = waitpid(type == P_PID ? (pid_t)id : -1, &status, options & WNOHANG);
  if (pid < 0) return -1;
  memset(information, 0, sizeof(*information));
  if (pid == 0) return 0;
  information->si_signo = SIGCHLD;
  information->si_pid = pid;
  information->si_code = WIFSIGNALED(status) ? CLD_KILLED : CLD_EXITED;
  information->si_status = WIFSIGNALED(status) ? WTERMSIG(status) : WEXITSTATUS(status);
  return 0;
}

// The clock is the browser's: nothing in Dolly sets it.
int stime(const time_t *time) {
  (void)time;
  errno = EPERM;
  return -1;
}

int clock_getcpuclockid(pid_t pid, clockid_t *clock) {
  if (pid < 0) return ESRCH;
  if (pid != 0 && pid != getpid()) return ENOSYS;
  if (clock != NULL) *clock = CLOCK_PROCESS_CPUTIME_ID;
  return 0;
}

// Dolly has one user, id 0, and no user or group file. The user has an entry,
// so that a program finds who it runs as: named after the home the kernel
// gives a session, with HOME as its directory and Slop as its shell. A walk of
// the users yields that entry; there are no groups.
static const char user_name[] = "dolly", user_shell[] = "/bin/slop";

static const char *user_home(void) {
  const char *home = getenv("HOME");
  return home != NULL && home[0] == '/' ? home : "/home/dolly";
}

static int user_entry(struct passwd *entry, char *buffer, size_t size) {
  const char *home = user_home();
  const size_t home_size = strlen(home) + 1;
  if (size < sizeof(user_name) + sizeof(user_shell) + home_size + 1) return ERANGE;
  char *name = buffer, *shell = name + sizeof(user_name), *directory = shell + sizeof(user_shell), *empty = directory + home_size;
  memcpy(name, user_name, sizeof(user_name));
  memcpy(shell, user_shell, sizeof(user_shell));
  memcpy(directory, home, home_size);
  *empty = '\0';
  *entry = (struct passwd){.pw_name = name, .pw_passwd = empty, .pw_gecos = empty, .pw_dir = directory, .pw_shell = shell};
  return 0;
}

int getpwuid_r(uid_t uid, struct passwd *entry, char *buffer, size_t size, struct passwd **result) {
  *result = NULL;
  if (uid != 0) return 0;
  const int error = user_entry(entry, buffer, size);
  if (error == 0) *result = entry;
  return error;
}

int getpwnam_r(const char *name, struct passwd *entry, char *buffer, size_t size, struct passwd **result) {
  *result = NULL;
  return strcmp(name, user_name) == 0 ? getpwuid_r(0, entry, buffer, size, result) : 0;
}

static struct passwd *found_user(int error, struct passwd *found) {
  if (error != 0) errno = error;
  return found;
}

struct passwd *getpwuid(uid_t uid) {
  static struct passwd entry;
  static char buffer[4096 + 32];
  struct passwd *found;
  return found_user(getpwuid_r(uid, &entry, buffer, sizeof(buffer), &found), found);
}

struct passwd *getpwnam(const char *name) {
  return strcmp(name, user_name) == 0 ? getpwuid(0) : NULL;
}

static int users_walked;
void setpwent(void) { users_walked = 0; }
void endpwent(void) { users_walked = 0; }
struct passwd *getpwent(void) { return users_walked++ == 0 ? getpwuid(0) : NULL; }

struct group *getgrnam(const char *name) {
  (void)name;
  errno = ENOENT;
  return NULL;
}

struct group *getgrgid(gid_t gid) {
  (void)gid;
  errno = ENOENT;
  return NULL;
}

int getgrnam_r(const char *name, struct group *entry, char *buffer, size_t size, struct group **result) {
  (void)name; (void)entry; (void)buffer; (void)size;
  *result = NULL;
  return ENOENT;
}

int getgrgid_r(gid_t gid, struct group *entry, char *buffer, size_t size, struct group **result) {
  (void)gid; (void)entry; (void)buffer; (void)size;
  *result = NULL;
  return ENOENT;
}

void setgrent(void) {}
void endgrent(void) {}
struct group *getgrent(void) { return NULL; }

// The one user holds no privilege to change its root or groups.
int chroot(const char *path) {
  (void)path;
  errno = EPERM;
  return -1;
}

int setgroups(size_t count, const gid_t *groups) {
  (void)groups;
  errno = count > (size_t)sysconf(_SC_NGROUPS_MAX) ? EINVAL : EPERM;
  return -1;
}

// Handlers run on the stack of the call they interrupt (docs/process-model.md).
int sigaltstack(const stack_t *restrict stack, stack_t *restrict previous) {
  (void)stack; (void)previous;
  errno = ENOSYS;
  return -1;
}

// No load average is kept.
int getloadavg(double averages[], int count) {
  (void)averages; (void)count;
  return -1;
}

// Files have no extended attributes: each call fails as on a Linux filesystem
// that keeps none (Godot's Unix file access links them).
static int no_attributes(void) {
  errno = ENOTSUP;
  return -1;
}
ssize_t getxattr(const char *path, const char *name, void *value, size_t size) { return no_attributes(); }
ssize_t lgetxattr(const char *path, const char *name, void *value, size_t size) { return no_attributes(); }
ssize_t fgetxattr(int descriptor, const char *name, void *value, size_t size) { return no_attributes(); }
ssize_t listxattr(const char *path, char *list, size_t size) { return no_attributes(); }
ssize_t llistxattr(const char *path, char *list, size_t size) { return no_attributes(); }
ssize_t flistxattr(int descriptor, char *list, size_t size) { return no_attributes(); }
int setxattr(const char *path, const char *name, const void *value, size_t size, int flags) { return no_attributes(); }
int lsetxattr(const char *path, const char *name, const void *value, size_t size, int flags) { return no_attributes(); }
int fsetxattr(int descriptor, const char *name, const void *value, size_t size, int flags) { return no_attributes(); }
int removexattr(const char *path, const char *name) { return no_attributes(); }
int lremovexattr(const char *path, const char *name) { return no_attributes(); }
int fremovexattr(int descriptor, const char *name) { return no_attributes(); }

// dlopen and dlsym of code that cc did not map to the dso@0 client's names.
void __dl_seterr(const char *, ...);

void *__dlsym(void *restrict handle, const char *restrict name, void *restrict caller) {
  (void)handle; (void)name; (void)caller;
  __dl_seterr("dynamic loading needs a program linked with -rdynamic and host module dso@0");
  return NULL;
}

void *dlopen(const char *path, int flags) {
  (void)path; (void)flags;
  __dl_seterr("dynamic loading needs a program linked with -rdynamic and host module dso@0");
  return NULL;
}

// Nothing waits to be written: the filesystem is kernel memory.
int __syscall_sync(void) { return 0; }

// The one user's ids are 0, and its one group is 0.
int __syscall_getgroups32(int count, gid_t list[]) {
  if (count < 0) return -EINVAL;
  if (count > 0) list[0] = 0;
  return 1;
}

int __syscall_getresuid32(uid_t *real, uid_t *effective, uid_t *saved) {
  *real = *effective = *saved = 0;
  return 0;
}

int __syscall_getresgid32(gid_t *real, gid_t *effective, gid_t *saved) {
  *real = *effective = *saved = 0;
  return 0;
}

// No page of a process's memory is ever written out: locked is how it always is.
int __syscall_mlock(const void *address, size_t length) {
  (void)address; (void)length;
  return 0;
}

int __syscall_munlock(const void *address, size_t length) {
  (void)address; (void)length;
  return 0;
}

int __syscall_mlockall(int flags) {
  (void)flags;
  return 0;
}

int __syscall_munlockall(void) { return 0; }

// A mapping neither moves nor grows: realloc copies.
int __syscall_mremap(void *address, size_t size, size_t new_size, int flags, void *new_address) {
  (void)address; (void)size; (void)new_size; (void)flags; (void)new_address;
  return -ENOMEM;
}

// No process accounting is kept, and no page is ever out of memory to report.
int __syscall_acct(const char *path) {
  (void)path;
  return -ENOSYS;
}

int __syscall_mincore(void *address, size_t length, unsigned char *residency) {
  (void)address; (void)length; (void)residency;
  return -ENOSYS;
}

// The one user holds no privilege to name the domain.
int __syscall_setdomainname(const char *name, size_t length) {
  (void)name; (void)length;
  return -EPERM;
}
