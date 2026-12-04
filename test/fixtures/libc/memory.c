/* The allocator: many blocks, a large zeroed one that grows the memory,
 * alignment, reallocation and a stream that allocates as it grows. */
#include <malloc.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "check.h"

int main(void)
{
	char *blocks[1000];
	for (int index = 0; index < 1000; ++index) {
		const size_t size = (size_t)(index * 7919 % 100000) + 1;
		blocks[index] = malloc(size);
		CHECK(blocks[index] && (uintptr_t)blocks[index] % _Alignof(max_align_t) == 0);
		if (blocks[index]) memset(blocks[index], index, size);
	}
	for (int index = 0; index < 1000; index += 2) free(blocks[index]);
	char *big = calloc(1, 64u << 20);
	CHECK(big && !big[12345] && !big[(64u << 20) - 1]);
	void *aligned = NULL;
	CHECK(posix_memalign(&aligned, 4096, 100000) == 0 && (uintptr_t)aligned % 4096 == 0);
	CHECK(posix_memalign(&aligned, 3, 16) != 0);
	char *grown = malloc(10);
	CHECK(grown && memcpy(grown, "123456789", 10));
	grown = realloc(grown, 1 << 20);
	CHECK(grown && !strcmp(grown, "123456789") && malloc_usable_size(grown) >= 1 << 20);
	CHECK(blocks[1][0] == 1 && blocks[999][0] == (char)999);

	char *text = NULL;
	size_t length = 0;
	FILE *stream = open_memstream(&text, &length);
	for (int index = 0; index < 10000; ++index) fprintf(stream, "%d,", index);
	CHECK(fclose(stream) == 0 && length == 48890 && !strncmp(text, "0,1,2,", 6));
	free(text);
	free(big);
	free(grown);
	for (int index = 1; index < 1000; index += 2) free(blocks[index]);
	return failures != 0;
}
