/* A world that is its own sound: its steps are made as the speakers ask for them, on a thread of their own. */
#pragma once
#include <pthread.h>
#include <stdatomic.h>
#define SPEAKER_TICK 64 /* Frames of 48 kHz in a step: 750 a second. */
typedef struct {
  void (*step)(float *stereo, int first); /* One step of the world, called with the lock held; first in a row of them. */
  pthread_mutex_t *lock;
  atomic_int *ended;
  atomic_int least; /* Frames that wait for the speakers at least; more where the page answers late. */
} speaker_world;
void *speaker_run(void *world);
/* What held the sound up since the last call, in ms: the page's answers, a step with its lock, a sleep. How often it ran dry, and what waits. */
typedef struct { float asked, sent, stepped, slept; int dry, ahead; } speaker_report;
speaker_report speaker_said(void);
