#include "speaker.h"
#include <dolly/audio.h>
#include <math.h>
#include <stdio.h>
#include <time.h>
#define MOST 16384  /* Frames that ever wait. */
#define PACKET 1024 /* Frames sent at once. */
static dolly_audio audio;
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static speaker_report said;
static double now_ms(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return t.tv_sec * 1e3 + t.tv_nsec / 1e6;
}
static double took(float *longest, double since) {
  double t = now_ms();
  pthread_mutex_lock(&lock);
  *longest = fmaxf(*longest, t - since);
  pthread_mutex_unlock(&lock);
  return t;
}
speaker_report speaker_said(void) {
  pthread_mutex_lock(&lock);
  speaker_report r = said;
  said = (speaker_report){.dry = r.dry, .ahead = r.ahead};
  pthread_mutex_unlock(&lock);
  return r;
}
void *speaker_run(void *with) {
  speaker_world *world = with;
  int sounds = dolly_audio_open(&audio) == 0, lead = world->least, playing = 0;
  if (!sounds) perror("audio");
  double clock = now_ms(), written = 0, counts[8], lowest = 1e9, since = clock;
  long slot = clock / 25;
  for (int i = 0; i < 8; i++) counts[i] = 1e300;
  while (!*world->ended) {
    int live = 0, queued = 0;
    lead = fmax(lead, world->least);
    dolly_audio_status status;
    double t = now_ms();
    if (sounds && dolly_audio_get_status(&audio, &status) == 0) live = status.state == 1, queued = status.queued_frames;
    t = took(&said.asked, t);
    if (!live || !queued) {
      if (live && playing) said.dry++, lead = fmin(MOST, lead + 1024), lowest = 1e9, since = t;
      written = queued, playing = 0;
      for (int i = 0; i < 8; i++) counts[i] = 1e300;
    }
    /* The browser's count of what was played moves 10.7 ms at a time and is right just as it moves: when the sound began, by the
     * earliest of these counts, says how much waits between them. */
    double begun = 1e300;
    for (; slot < (long)(t / 25); slot++) counts[(slot + 1) % 8] = 1e300;
    counts[slot % 8] = fmin(counts[slot % 8], t - (written - queued) / 48.0);
    for (int i = 0; i < 8; i++) begun = fmin(begun, counts[i]);
    double waits = written - (t - begun) * 48, missing = live ? lead - waits : (t - clock) * 48;
    /* The more the least that waited nears nothing, the more is kept waiting; after quiet seconds, less again. */
    if (playing) lowest = fmin(lowest, waits);
    if (playing && lowest < 640) lead = fmin(MOST, lead + 768 - lowest / 2), lowest = 1e9, since = t;
    else if (t - since > 3000) lead = lowest < 1e9 && lowest > 1400 ? fmax(world->least, lead - 256) : lead, lowest = 1e9, since = t;
    said.ahead = lead;
    if (missing < 2 * SPEAKER_TICK) {
      nanosleep(&(struct timespec){0, 1500000}, NULL);
      took(&said.slept, t);
      continue;
    }
    if (!live && missing > 50 * 48) clock = t, missing = 2 * SPEAKER_TICK;
    static float block[2 * PACKET];
    int steps = fmin(missing, PACKET) / SPEAKER_TICK;
    steps -= steps % 2;
    clock += steps * SPEAKER_TICK / 48.0;
    for (int i = 0; i < steps; i++) {
      t = now_ms();
      pthread_mutex_lock(world->lock);
      world->step(block + i * 2 * SPEAKER_TICK, i == 0);
      pthread_mutex_unlock(world->lock);
      t = took(&said.stepped, t);
    }
    if (sounds && dolly_audio_write(&audio, block, steps * SPEAKER_TICK) > 0) written += steps * SPEAKER_TICK, playing = live;
    took(&said.sent, t);
  }
  return NULL;
}
