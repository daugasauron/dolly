/* Standard input to standard output (libc/test/session.mjs: pipes, Ctrl+C). */
#include <unistd.h>

int main(void)
{
	char buffer[4096];
	ssize_t count;
	while ((count = read(0, buffer, sizeof(buffer))) > 0)
		if (write(1, buffer, count) != count) return 1;
	return count < 0;
}
