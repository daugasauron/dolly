/* What a thing sounds like when something hits it, from what it is made of, its size, where and how hard it is struck. Metres,
 * seconds, kilograms. Hundreds of things ring at once; a thing that is hit again while it rings goes on ringing from there.
 *
 *   static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER; static atomic_int ended;
 *   static void step(float *stereo, int first) { (void)first; struck_mix(stereo, SPEAKER_TICK); }
 *   static speaker_world world = {step, &lock, &ended, 2048};
 *   const struck_thing pane = {STRUCK_GLASS, STRUCK_HELD, {1.2f, 1.0f, 0.004f}}, ball = {STRUCK_STEEL, STRUCK_LOOSE, {0.05f, 0.05f, 0.05f}};
 *   struck_room((float[3]){8, 3, 6}, 0.5f);                          an office that rings for half a second
 *   struck_ear(eye, right);                                          each frame
 *   pthread_create(&thread, NULL, speaker_run, &world);              speaker.c, or call struck_mix from a mixer of your own
 *   struck_hit(7, &pane, (float[2]){0.3f, -0.2f}, 0, &ball, NULL, 6, at, 0);   thing 7 hit by the ball at 6 m/s: both sound
 *   struck_break(&pane, 40, at, 0);                                  it breaks into 40; their falls are hits of their own
 */
#pragma once
typedef enum {
  STRUCK_GLASS, STRUCK_PORCELAIN, STRUCK_STEEL, STRUCK_ALUMINIUM, STRUCK_WOOD, STRUCK_CHIPBOARD, STRUCK_PLASTERBOARD,
  STRUCK_PLASTIC, STRUCK_DOMINO, STRUCK_CONCRETE, STRUCK_STONE, STRUCK_RUBBER, STRUCK_CARPET, STRUCK_BOOK, STRUCK_STUFFS
} struck_stuff;
typedef enum {
  STRUCK_LOOSE,  /* Flies, falls or stands free. */
  STRUCK_LYING,  /* Rests on something, which takes its ringing away sooner. */
  STRUCK_HELD,   /* A plate held along its edges: a pane in its frame, a wall between its studs, a table's top, a floor. */
  STRUCK_VESSEL  /* A cup, glass, bottle or vase: {width, height, width}, its wall in `wall`. */
} struck_hold;
/* `wall` above zero makes it hollow with walls so thick: a cabinet, a bin, a screen. Zero is solid. */
typedef struct { struck_stuff stuff; struck_hold hold; float size[3], wall; } struck_thing;

void struck_ear(const float at[3], const float right[3]);
void struck_room(const float size[3], float seconds); /* seconds: until a sound is a millionth. Zero: outdoors. Allocates; call it before the sound runs. */
void struck_loudness(float full);                      /* The pressure in pascals that fills the speakers; 6 unless set. */

/* A thing is hit by another. `id` is the thing's own number, by which it goes on ringing; 0 for one that is hit only once.
 * `where` and `there`: the places on each, -1 to 1 along its two longest sides, NULL for a corner. `speed`: along the line between
 * them, m/s. `at`: the place in the world. `when`: seconds from now, so that the hits of one step of the physics need not all
 * sound at its start. From any thread; never waits for the sound. */
void struck_hit(unsigned id, const struck_thing *thing, const float *where, unsigned by_id, const struck_thing *by, const float *there,
                float speed, const float at[3], float when);
/* The crack itself, as so many pieces come apart: glass at once, wood fibre by fibre. */
void struck_break(const struck_thing *thing, int pieces, const float at[3], float when);
void struck_mix(float *stereo, int frames); /* 48 kHz, left and right; frames a multiple of 8, at most 1024. One thread only. */
/* How much is at work: things that ring, their notes, and hits thrown away since the start because too much was asked. */
typedef struct { int things, notes, lost; } struck_report;
struck_report struck_said(void);
/* The notes of a thing in Hz, rising; how many. For a test or a picture. */
int struck_notes(const struck_thing *thing, float *hertz, int most);
