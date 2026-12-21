#define _XOPEN_SOURCE 700

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <unistd.h>

// The address limit (RLIMIT_AS) of a command, as util-linux's prlimit sets it: the ceiling of the
// memory its program gets, which its children inherit. In Dolly a threaded program's memory is
// shared and reserves that ceiling of the browser's room at once (cat /proc/memory shows it), so a
// program that needs more than the session's default asks for it here.
static void usage(FILE *stream) {
  fputs("usage: prlimit [--as[=SIZE]] [COMMAND [ARG ...]]\n"
        "Show the address limit, or run COMMAND with SIZE as its limit: bytes, with an optional\n"
        "K, M or G suffix (of 1024), or unlimited; SOFT:HARD takes SOFT, Dolly has no hard limit.\n"
        "example: prlimit --as=4G python3 train.py\n", stream);
}

static int parse_size(const char *text, rlim_t *bytes) {
  if (strcmp(text, "unlimited") == 0) {
    *bytes = RLIM_INFINITY;
    return 0;
  }
  errno = 0;
  char *end = NULL;
  const unsigned long long value = strtoull(text, &end, 10);
  if (end == text || errno == ERANGE) return -1;
  unsigned shift = 0;
  if (*end == 'K' || *end == 'k') shift = 10, end++;
  else if (*end == 'M' || *end == 'm') shift = 20, end++;
  else if (*end == 'G' || *end == 'g') shift = 30, end++;
  if ((*end != '\0' && *end != ':') || value == 0 || value > (UINT64_MAX >> shift)) return -1;
  *bytes = (rlim_t)value << shift;
  return 0;
}

static int show(void) {
  struct rlimit limit;
  if (getrlimit(RLIMIT_AS, &limit) != 0) {
    perror("prlimit");
    return 1;
  }
  if (limit.rlim_cur == RLIM_INFINITY) puts("AS address space limit unlimited");
  else printf("AS address space limit %llu bytes\n", (unsigned long long)limit.rlim_cur);
  return 0;
}

int main(int argc, char **argv) {
  int argument = 1;
  rlim_t bytes = 0;
  int setting = 0;
  if (argument < argc && strcmp(argv[argument], "--help") == 0) {
    usage(stdout);
    return 0;
  }
  if (argument < argc && strncmp(argv[argument], "--as", 4) == 0) {
    if (argv[argument][4] == '=') {
      if (parse_size(argv[argument] + 5, &bytes) != 0) {
        fprintf(stderr, "prlimit: invalid size: %s\n", argv[argument] + 5);
        return 1;
      }
      setting = 1;
    } else if (argv[argument][4] != '\0') {
      usage(stderr);
      return 1;
    }
    argument++;
  }
  if (argument < argc && strcmp(argv[argument], "--") == 0) argument++;
  else if (argument < argc && argv[argument][0] == '-') {
    // util-linux's --pid and the other resources: Dolly's limits are its own process's, and the
    // others are fixed.
    fprintf(stderr, "prlimit: unsupported option: %s\n", argv[argument]);
    return 1;
  }
  if (setting && setrlimit(RLIMIT_AS, &(struct rlimit){bytes, RLIM_INFINITY}) != 0) {
    perror("prlimit");
    return 1;
  }
  if (argument >= argc) return show();
  execvp(argv[argument], argv + argument);
  fprintf(stderr, "prlimit: %s: %s\n", argv[argument], strerror(errno));
  return errno == ENOENT ? 127 : 126;
}
