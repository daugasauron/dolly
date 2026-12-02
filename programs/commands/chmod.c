// chmod [-R] MODE FILE...: Dolly stores no permission bits, so a build's chmod
// (config.status's chmod +x, an install step's) is accepted and changes nothing.
// Each FILE must exist and MODE must have a mode's form; the mode is kept nowhere.
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>

// Octal, or clauses of u, g, o and a with +, - or = and the permissions.
static int mode_form(const char *mode) {
  const size_t length = strlen(mode);
  if (length > 0 && strspn(mode, "01234567") == length) return length <= 4;
  return length > 0 && strspn(mode, "ugoa+-=rwxXst,") == length && strpbrk(mode, "+-=") != NULL;
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "--help") == 0) {
    fputs("usage: chmod [-R] MODE FILE...\n"
          "Dolly stores no permission bits: chmod checks that each FILE exists and that\n"
          "MODE has a mode's form, and changes nothing.\n", stdout);
    return 0;
  }
  int index = 1;
  // -R, -c, -f and -v change what is reported or walked, and nothing is changed.
  while (index < argc && argv[index][0] == '-' && argv[index][1] != '\0' &&
         strspn(argv[index] + 1, "Rcfv") == strlen(argv[index] + 1)) index++;
  if (index < argc && strcmp(argv[index], "--") == 0) index++;
  if (argc - index < 2) {
    fputs("usage: chmod [-R] MODE FILE...\n", stderr);
    return 2;
  }
  if (!mode_form(argv[index])) {
    fprintf(stderr, "chmod: %s: not a mode\n", argv[index]);
    return 1;
  }
  int status = 0;
  for (int file = index + 1; file < argc; file++) {
    struct stat metadata;
    if (stat(argv[file], &metadata) != 0) {
      fprintf(stderr, "chmod: %s: %s\n", argv[file], strerror(errno));
      status = 1;
    }
  }
  return status;
}
