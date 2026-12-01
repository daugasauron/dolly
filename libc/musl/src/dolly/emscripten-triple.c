/* Until the compiler has Dolly's triple (DESIGN.md step 10, which deletes this
 * file): on Emscripten's, clang rewrites printf calls without floating-point
 * arguments to these (llvm/lib/Analysis/TargetLibraryInfo.cpp), which only
 * Emscripten's libc defines. */
#include <stdarg.h>
#include <stdio.h>

int iprintf(const char *restrict format, ...)
{
	va_list arguments;
	va_start(arguments, format);
	const int result = vprintf(format, arguments);
	va_end(arguments);
	return result;
}

int fiprintf(FILE *restrict stream, const char *restrict format, ...)
{
	va_list arguments;
	va_start(arguments, format);
	const int result = vfprintf(stream, format, arguments);
	va_end(arguments);
	return result;
}

int siprintf(char *restrict buffer, const char *restrict format, ...)
{
	va_list arguments;
	va_start(arguments, format);
	const int result = vsprintf(buffer, format, arguments);
	va_end(arguments);
	return result;
}

__attribute__((alias("iprintf"))) int __small_printf(const char *restrict, ...);
__attribute__((alias("fiprintf"))) int __small_fprintf(FILE *restrict, const char *restrict, ...);
__attribute__((alias("siprintf"))) int __small_sprintf(char *restrict, const char *restrict, ...);
