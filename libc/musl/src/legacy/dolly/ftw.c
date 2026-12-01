/* ftw is nftw with the callback's fourth argument dropped. musl calls the
 * three-argument callback through nftw's four-argument type, which
 * WebAssembly's typed indirect calls trap on: this calls it with the three it
 * takes. */
#include <ftw.h>

static _Thread_local int (*callback)(const char *, const struct stat *, int);

static int three_arguments(const char *path, const struct stat *status, int type, struct FTW *position)
{
	return callback(path, status, type);
}

int ftw(const char *path, int (*function)(const char *, const struct stat *, int), int descriptors)
{
	int (*const outer)(const char *, const struct stat *, int) = callback;
	callback = function;
	const int result = nftw(path, three_arguments, descriptors, FTW_PHYS);
	callback = outer;
	return result;
}
