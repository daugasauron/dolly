// Threads started and ended in turn: ROUNDS times WIDTH threads (two unless given), each joined.
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>

static void *run(void *argument) { return argument; }

int main(int argc, char **argv) {
  int rounds = argc > 1 ? atoi(argv[1]) : 100, width = argc > 2 ? atoi(argv[2]) : 2;
  pthread_t threads[16];
  if (width < 1 || width > 16) return 2;
  for (int round = 0; round < rounds; round++) {
    for (int i = 0; i < width; i++)
      if (pthread_create(&threads[i], NULL, run, NULL)) { perror("pthread_create"); return 1; }
    for (int i = 0; i < width; i++) pthread_join(threads[i], NULL);
  }
  printf("%d threads started and ended\n", width * rounds);
  return 0;
}
