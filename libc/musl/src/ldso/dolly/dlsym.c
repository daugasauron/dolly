#include <dlfcn.h>
#include "dynlink.h"
#include "dl.h"

weak void *dolly_dlsym(void *handle, const char *name);

void *dlsym(void *restrict handle, const char *restrict name)
{
	if (!dolly_dlsym) {
		__dolly_dl_refuse();
		return NULL;
	}
	void *symbol = dolly_dlsym(handle, name);
	if (!symbol) __dolly_dl_failed();
	return symbol;
}
