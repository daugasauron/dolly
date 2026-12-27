/* land.h: what is asked of a land and what it answers, over its standard input and output. */
#pragma once
enum { LEVELS = 8, ACROSS = 512, POINTS = ACROSS * ACROSS, SNAP = 8, SIDE = ACROSS / SNAP };
#define FINEST 0.0015f                                       /* Km from a point to the next in level 0; twice as far in each level after it. */
#define CHASM (-9.0f)                                       /* The height where the law gives no number. */
enum { NUMBERS = 96 };                                       /* As live.h's. */
/* Each level's first point: a point stands at I * step, J * step; whether all are to be made anew (2: a sketch), with these numbers in the text. */
struct ask { int from[LEVELS][2], anew, upright; float k[NUMBERS]; };
/* The levels that changed, the coarsest first, each with its POINTS heights, a point at (J & 255) * 256 + (I & 255); last one with LEVEL -1. */
struct answer { int level, from[2], torn, drawn; float sun, mist, snow, green, clouds, took; };
