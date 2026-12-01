/* Dynamic loading is dso@0's (host/dso/): its client, which cc -rdynamic
 * links, loads modules; without it dlopen refuses (ENOSYS). The client's
 * error message becomes dlerror's, which musl's dlerror.c keeps. */
#include <dlfcn.h>
#include <errno.h>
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

void *dlopen(const char *path, int flags)
{
	if (!dolly_dlopen) {
		__dolly_dl_refuse();
		return NULL;
	}
	void *handle = dolly_dlopen(path, flags);
	if (!handle) __dolly_dl_failed();
	return handle;
}
