#include <stdio.h>
#include <string.h>
#include <unistd.h>

// How many jobs to run at once, for `make -j$(nproc)`: the browser's processors.
int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "--help") == 0) {
    puts("usage: nproc\nPrint how many jobs to run at once.\nexample: make -j$(nproc)");
    return 0;
  }
  return printf("%ld\n", sysconf(_SC_NPROCESSORS_ONLN)) < 0;
}
