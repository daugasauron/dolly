/* ui.h: what gravity.c and ui.c, which writes over the picture and takes the hands, know of each other. */
#pragma once
#include <stdint.h>

extern const float inks[8][3];
extern int state;
extern double ui_now;

void ui_hears(const float *at, float *pan, float *far); /* Where a sound is to the eye: -1 left to 1 right, and how far. */
void gravity_place(float *at);            /* The brick the eye comes from. */
void city_middle(float *at);
void gravity_hold(const float *at, float radius);
void gravity_shoot(const float *from, const float *way, float radius);
int gravity_moves(void);
float gravity_meets(const float *o, const float *d);
int gravity_line_at(const float *o, const float *d, int *line);
const char *gravity_name(int which, int *count);
const char *gravity_line(int which, int line, uint8_t *kinds, int most, int *comment);
