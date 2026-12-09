#include <ctype.h>
#include <stdio.h>
#include <string.h>

// TEXT with Bash's echo -e escapes; 0 when \c ends the output.
static int put_escaped(const char *text) {
  static const char names[] = "abefnrtv\\", bytes[] = "\a\b\033\f\n\r\t\v\\";
  for (; *text != '\0'; text++) {
    if (*text != '\\' || text[1] == '\0') { fputc(*text, stdout); continue; }
    const char *named = strchr(names, *++text);
    if (named != NULL) fputc(bytes[named - names], stdout);
    else if (*text == 'c') return 0;
    else if (*text == '0' || (*text == 'x' && isxdigit((unsigned char)text[1]))) {
      const int base = *text == 'x' ? 16 : 8;
      int value = 0;
      for (int digits = 0; digits < (base == 16 ? 2 : 3) && (base == 16 ? isxdigit((unsigned char)text[1])
           : text[1] >= '0' && text[1] <= '7'); digits++, text++)
        value = value * base + (isdigit((unsigned char)text[1]) ? text[1] - '0' : (text[1] | 0x20) - 'a' + 10);
      fputc(value, stdout);
    } else {
      fputc('\\', stdout);
      fputc(*text, stdout);
    }
  }
  return 1;
}

// Slop links this file and runs the same code itself for the echo that PATH
// finds in /bin (DOLLY_SHELL_UTILITY).
int echo_utility(int argc, char **argv) {
  int newline = 1, escapes = 0, first = 1;
  // -n, and Bash's -e and -E, which agents' scripts use: only words of those
  // letters are options, so `echo --help` prints --help, as POSIX has it.
  for (; first < argc && argv[first][0] == '-' && argv[first][1] != '\0' &&
         strspn(argv[first] + 1, "neE") == strlen(argv[first] + 1); first++) {
    for (const char *option = argv[first] + 1; *option != '\0'; option++) {
      if (*option == 'n') newline = 0;
      else escapes = *option == 'e';
    }
  }
  for (int index = first; index < argc; index++) {
    if (index != first) fputc(' ', stdout);
    if (!escapes) fputs(argv[index], stdout);
    else if (!put_escaped(argv[index])) { newline = 0; break; }
  }
  if (newline) fputc('\n', stdout);
  fflush(stdout);
  return ferror(stdout) ? 1 : 0;
}

#ifndef DOLLY_SHELL_UTILITY
int main(int argc, char **argv) { return echo_utility(argc, argv); }
#endif
