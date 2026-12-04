/* wordexp on Dolly's libc: its shell started by vfork, words split, quoted and expanded. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wordexp.h>

int main(void)
{
	wordexp_t words;
	setenv("WHERE", "a place", 1);
	const int result = wordexp("one 'two three' \"$WHERE\" four\\ five", &words, 0);
	if (result) return printf("wordexp %d\n", result), 1;
	for (size_t index = 0; index < words.we_wordc; index++) printf("[%s]\n", words.we_wordv[index]);
	const int expected = words.we_wordc == 4 && !strcmp(words.we_wordv[0], "one") &&
		!strcmp(words.we_wordv[1], "two three") && !strcmp(words.we_wordv[2], "a place") &&
		!strcmp(words.we_wordv[3], "four five");
	wordfree(&words);
	if (!expected) return 2;
	if (wordexp("$(echo no)", &words, WRDE_NOCMD) != WRDE_CMDSUB) return 3;
	puts("wordexp passed");
	return 0;
}
