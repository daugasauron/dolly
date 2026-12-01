/* Formatted output and streams on files, the environment and the arguments. */
#include <errno.h>
#include <string.h>
#include <unistd.h>
#include "check.h"

int main(int argc, char **argv)
{
	CHECK(argc == 1 && strstr(argv[0], "stdio"));
	CHECK(getenv("HOME") && getenv("HOME")[0] == '/');
	CHECK(setenv("LIBC_CASE", "1", 1) == 0 && !strcmp(getenv("LIBC_CASE"), "1"));

	char text[128];
	snprintf(text, sizeof(text), "%d %5.2f %s %x %lld %Lg", -42, 3.14159, "str", 255, -1ll, 1.5L);
	CHECK(!strcmp(text, "-42  3.14 str ff -1 1.5"));
	CHECK(!strcmp(strerror(ENOENT), "No such file or directory"));
	double value;
	int number;
	CHECK(sscanf("12 2.5e3", "%d %lf", &number, &value) == 2 && number == 12 && value == 2500);
	CHECK(strtod("0x1p-3", NULL) == 0.125);

	char path[] = "/tmp/stdio-XXXXXX";
	const int descriptor = mkstemp(path);
	CHECK(descriptor >= 0 && close(descriptor) == 0);
	FILE *file = fopen(path, "w+");
	CHECK(file != NULL);
	for (int line = 0; line < 1000; ++line) fprintf(file, "line %d\n", line);
	CHECK(fflush(file) == 0 && ftell(file) == 8890);
	rewind(file);
	char *read_line = NULL;
	size_t capacity = 0;
	int count = 0;
	while (getline(&read_line, &capacity, file) > 0) ++count;
	CHECK(count == 1000 && !strcmp(read_line, "line 999\n"));
	CHECK(fseek(file, 5, SEEK_SET) == 0 && fgets(text, sizeof(text), file) && !strcmp(text, "0\n"));
	CHECK(fclose(file) == 0 && remove(path) == 0);
	CHECK(fopen(path, "r") == NULL && errno == ENOENT);
	free(read_line);

	FILE *temporary = tmpfile();
	CHECK(temporary && fputs("temporary", temporary) >= 0 && fclose(temporary) == 0);
	printf("standard output %s\n", "works");
	return failures != 0 || fflush(stdout) != 0;
}
