/* A case exits 0 when every CHECK holds, and names each one that does not. */
#include <stdio.h>
#include <stdlib.h>

static int failures;
#define CHECK(condition) \
	((condition) ? (void)0 : (void)(fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #condition), ++failures))
