/* ui.h: what gravity.c and ui.c, which writes over the picture and takes the hands, know of each other. */
#pragma once
#include <stdint.h>

extern const float inks[8][3], changed_ink[3];
extern int awake, state;
extern float wave;
extern char failed[];
extern double ui_now, compiled_in, compile_began;

void ui_hears(const float *at, float *pan, float *far); /* Where a sound is to the eye: -1 left to 1 right, and how far. */
void turn_gravity(void);
int gravity_is_up(void);
const char *gravity_line(void);          /* The line of the engine it stands in. */
void gravity_place(float *at, float *out); /* Where that line's brick is, and which way it looks. */
float city_middle(float *at);
float gravity_meets(const float *o, const float *d);
