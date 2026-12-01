#include <features.h>

/* The start code calls __main_void: a program's main(void) is named so, and
 * one with arguments __main_argc_argv, which this member calls. */
int __main_argc_argv(int, char **);
hidden extern int __dolly_argument_count;
hidden extern char **__dolly_arguments;

int __main_void(void)
{
	return __main_argc_argv(__dolly_argument_count, __dolly_arguments);
}
