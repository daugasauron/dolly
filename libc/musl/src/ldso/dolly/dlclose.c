#include <dlfcn.h>
#include "dynlink.h"
#include "dl.h"

weak int dolly_dlclose(void *handle);

int dlclose(void *handle)
{
	if (!dolly_dlclose) {
		__dolly_dl_refuse();
		return -1;
	}
	const int result = dolly_dlclose(handle);
	if (result) __dolly_dl_failed();
	return result;
}
