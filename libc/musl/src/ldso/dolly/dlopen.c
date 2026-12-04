/* Dynamic loading is dso@0's (host/dso/): its client, which cc -rdynamic
 * links, loads modules; without it dlopen refuses (ENOSYS). The client's
 * error message becomes dlerror's, which musl's dlerror.c keeps. A name
 * without a slash is searched for as musl's dynamic linker searches
 * (ldso/dynlink.c): LD_LIBRARY_PATH, the program's run path, then the
 * directories /etc/ld-musl-dolly.path lists, or /lib:/usr/local/lib:/usr/lib. */
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#include "dynlink.h"
#include "dl.h"

weak void *dolly_dlopen(const char *path, int flags);
weak char *dolly_dlerror(void);

void __dolly_dl_failed(void)
{
	const char *message = dolly_dlerror ? dolly_dlerror() : NULL;
	if (message) __dl_seterr("%s", message);
}

void __dolly_dl_refuse(void)
{
	errno = ENOSYS;
	__dl_seterr("dynamic loading needs a program linked with -rdynamic and host module dso@0");
}

static int read_all(int descriptor, void *bytes, size_t size)
{
	for (size_t done = 0; done < size;) {
		const ssize_t count = read(descriptor, (char *)bytes + done, size - done);
		if (count <= 0) return -1;
		done += count;
	}
	return 0;
}

static int64_t read_u32_leb(int descriptor)
{
	uint64_t value = 0;
	for (int shift = 0; shift < 35; shift += 7) {
		unsigned char byte;
		if (read_all(descriptor, &byte, 1) != 0) return -1;
		value |= (uint64_t)(byte & 0x7f) << shift;
		if (!(byte & 0x80)) return value <= UINT32_MAX ? (int64_t)value : -1;
	}
	return -1;
}

/* The run path cc keeps in a program as its custom section dolly.runpath
 * (-Wl,-rpath, joined by colons): musl reads the main program's DT_RUNPATH
 * from its dynamic section in memory, which a WebAssembly module's sections
 * are not, so it comes from the file. NULL without one. */
static char *read_run_path(const char *program)
{
	static const char section[] = "dolly.runpath";
	const int descriptor = open(program, O_RDONLY|O_CLOEXEC);
	if (descriptor < 0) return NULL;
	char *run_path = NULL;
	unsigned char header[8];
	if (read_all(descriptor, header, sizeof header) == 0 && !memcmp(header, "\0asm\1\0\0\0", 8)) {
		unsigned char id;
		while (read_all(descriptor, &id, 1) == 0) {
			const int64_t size = read_u32_leb(descriptor);
			const off_t start = lseek(descriptor, 0, SEEK_CUR);
			if (size < 0 || start < 0) break;
			const int64_t name_size = id == 0 ? read_u32_leb(descriptor) : -1;
			char name[sizeof section - 1];
			if (name_size == sizeof name && read_all(descriptor, name, sizeof name) == 0 &&
			    !memcmp(name, section, sizeof name)) {
				const off_t here = lseek(descriptor, 0, SEEK_CUR);
				const int64_t length = size - (here - start);
				if (here >= 0 && length >= 0 && (run_path = malloc(length + 1))) {
					if (read_all(descriptor, run_path, length) == 0) run_path[length] = 0;
					else free(run_path), run_path = NULL;
				}
				break;
			}
			if (lseek(descriptor, start + size, SEEK_SET) < 0) break;
		}
	}
	close(descriptor);
	return run_path;
}

/* The program's run path with $ORIGIN, or ${ORIGIN}, as the directory of
 * /proc/self/exe, as musl's fixup_rpath expands it; a run path naming any
 * other variable is not searched. */
static char *program_run_path(void)
{
	char program[PATH_MAX];
	const ssize_t size = readlink("/proc/self/exe", program, sizeof program - 1);
	if (size < 0) return NULL;
	program[size] = 0;
	char *run_path = read_run_path(program);
	if (!run_path || !strchr(run_path, '$')) return run_path;
	size_t origins = 0;
	for (const char *s = run_path; (s = strchr(s, '$')); s++, origins++) {
		if (strncmp(s, "$ORIGIN", 7) && strncmp(s, "${ORIGIN}", 9)) {
			free(run_path);
			return NULL;
		}
	}
	const char *slash = strrchr(program, '/');
	const char *origin = slash ? program : ".";
	const size_t origin_size = slash ? (size_t)(slash - program) : 1;
	char *expanded = malloc(strlen(run_path) + origins * origin_size + 1);
	if (expanded) {
		char *d = expanded;
		const char *s = run_path, *t;
		while ((t = strchr(s, '$'))) {
			memcpy(d, s, t - s);
			d += t - s;
			memcpy(d, origin, origin_size);
			d += origin_size;
			s = t + 7 + 2 * (t[1] == '{');
		}
		strcpy(d, s);
	}
	free(run_path);
	return expanded;
}

/* The first of directories (separated by colons or newlines) where name opens,
 * its path in buffer: 0, or -1 when none, or -2 when an error other than the
 * file's absence stops the search, as musl's path_open. */
static int search_directories(const char *name, const char *directories, char *buffer, size_t size)
{
	for (;;) {
		directories += strspn(directories, ":\n");
		const size_t length = strcspn(directories, ":\n");
		if (length - 1 >= INT_MAX) return -1;
		if ((size_t)snprintf(buffer, size, "%.*s/%s", (int)length, directories, name) < size) {
			const int descriptor = open(buffer, O_RDONLY|O_CLOEXEC);
			if (descriptor >= 0) {
				close(descriptor);
				return 0;
			}
			switch (errno) {
			case ENOENT:
			case ENOTDIR:
			case EACCES:
			case ENAMETOOLONG:
				break;
			default:
				return -2;
			}
		}
		directories += length;
	}
}

static int search_system_directories(const char *name, char *buffer, size_t size)
{
	const int descriptor = open("/etc/ld-musl-" LDSO_ARCH ".path", O_RDONLY|O_CLOEXEC);
	if (descriptor < 0) {
		if (errno != ENOENT) return -1;
		return search_directories(name, "/lib:/usr/local/lib:/usr/lib", buffer, size);
	}
	struct stat metadata;
	char *directories = NULL;
	if (!fstat(descriptor, &metadata) && (directories = malloc(metadata.st_size + 1)) &&
	    read_all(descriptor, directories, metadata.st_size) == 0)
		directories[metadata.st_size] = 0;
	else
		free(directories), directories = NULL;
	close(descriptor);
	const int found = directories ? search_directories(name, directories, buffer, size) : -1;
	free(directories);
	return found;
}

static int search_library(const char *name, char *buffer, size_t size)
{
	int found = -1;
	const char *environment = getenv("LD_LIBRARY_PATH");
	if (environment) found = search_directories(name, environment, buffer, size);
	if (found == -1) {
		char *run_path = program_run_path();
		if (run_path) found = search_directories(name, run_path, buffer, size);
		free(run_path);
	}
	if (found == -1) found = search_system_directories(name, buffer, size);
	if (found == -1) errno = ENOENT;
	return found;
}

void *dlopen(const char *file, int flags)
{
	if (!dolly_dlopen) {
		__dolly_dl_refuse();
		return NULL;
	}
	char buffer[PATH_MAX];
	const char *path = file;
	if (file && !strchr(file, '/')) {
		if (search_library(file, buffer, sizeof buffer) != 0) {
			__dl_seterr("Error loading shared library %s: %m", file);
			return NULL;
		}
		path = buffer;
	}
	void *handle = dolly_dlopen(path, flags);
	if (!handle) __dolly_dl_failed();
	return handle;
}
