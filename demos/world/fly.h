/* fly.h: what the program's halves share: fly.c has the land made and flies over it, words.c the code in the sky and the hands, world.mojo the picture. */
#pragma once
#include "land.h"
#include <stdint.h>

enum { HEAD = 128 };
int land_open(const char *folder);                          /* The folder of land.c, fields.c and build.sh. */
void land_compile(const char *text);
void land_tick(double now, double dt);
void land_head(float *head, int width, int height, float horizon);   /* The numbers of world.mojo's head. */
int land_level(const float **heights);                      /* Where a level of 2 * LEVELS changed since: which, and its POINTS; or -1. */
void land_steer(float ahead, float turn, float rise);       /* Each -1 to 1, until it is said anew. */

void land_alone(int on);                                    /* It flies by itself. */
void land_eye(float *x, float *z, float *yaw);
void land_height(float over);
enum { QUIET, DRAWN_ANEW, COMPILING, STANDS, NOT_C, TORN, FELL };
extern int land_said, error_line;                           /* What became of the last change; its line from 0. */
extern float land_took, land_filled;                        /* Seconds: from the change to its land; to compute that. */
extern char error_words[160];

int words_open(int width, int height, float scale, const char *path);
void words_resize(int width, int height, float scale);
void words_layout(float *head);
void words_pointer(int id, int phase, float x, float y);    /* 0 down, 1 moves, 2 up. */
void words_key(const char *name, int released);
void words_type(const char *text);
void words_tick(double now, double dt);
int words_paint(void);
void words_again(void);
const uint32_t *words_pixels(void);
