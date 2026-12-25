/* gravity.h: what the program's two halves share: gravity.c keeps the files, the bricks, the engine and the compiler, gravity.mojo
   the picture and the hands. */
#pragma once
#include "city.h"
#include <stdint.h>

enum {
  WIDE = 100, ROWS = 24,                  /* A side of a brick: so many letters, so many lines. */
  LINES = 2 * ROWS,                       /* A brick's lines: its front's and its back's. */
  TEXT_WORDS = LINES * WIDE / 2,          /* Two letters a word: 7 bits a letter's, 3 its kind, 1 that its line was changed. */
  FAR_WORDS = 520,                        /* The same from afar: 10 letters a word, then 20 letters by 8 lines, a side, its name. */
  NODE = 8, ITEM = 24,                    /* Words of a node of the tree about the bodies, and of a body. */
};
enum { STANDS, COMPILES, FAILED, CRASHED, REWINDS };

enum { SOUND_TAKES_OVER, SOUND_ENDS, SOUND_PASSED, SOUND_FAILED };
void sound_knock(float size, float jump, float pan, float far);
void sound_rubble(float much);
void sound_said(int what);
const char *compiled_now(int *lines);
void sound_open(char *program);

int gravity_open(const char *root, const char *build);
int gravity_bricks(void);
const uint32_t *gravity_text(void);       /* TEXT_WORDS a brick. */
const uint32_t *gravity_far(void);        /* FAR_WORDS a brick. */
int gravity_fresh(int *first, int *count); /* The bricks whose text changed since it was last asked. */
int gravity_tick(double now, double dt);  /* A moment on: 1 where something moved. */
void gravity_dust(uint32_t *clouds);      /* CLOUDS of five numbers: where, how wide, how thick. */
int gravity_tree(uint32_t *nodes); /* The bodies for the picture; returns the nodes' count. */
