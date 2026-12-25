/* What every C function of this city can use. The program that draws it all (rise)
 * gives `line`, `spark` and `city`; the rest is a little arithmetic.
 * A file NAME.c has a function NAME; it is called for each picture. */
#include <math.h>
#include <stdbool.h>

typedef struct { float x, y, z; } vec;
typedef struct { float red, green, blue; } ink;
typedef struct { vec foot; float half, deep, tall, number; } building;

/* Seconds since it began, 0 by day and 1 by night, half the island's side. */
extern struct { float time, night, side, storm; } city;
extern float knob; /* the number a hand is on */

/* A line in the air: how wide, how high it arches, where on it its bright end is (-1: all of it). */
void line(vec from, vec to, float wide, float arch, ink colour, float head);
/* A point of light; what hides more than 0 is smoke. */
void spark(vec at, float size, ink colour, float hides);

/* rise puts this behind the first brace of each function it compiles, so that its house shows its calls. */
int *enters(int *own, const char *name);
void leaves(int **own);
#define COUNTED static int own_; __attribute__((cleanup(leaves), unused)) int *here_ = enters(&own_, __func__);

#define TOOL static inline __attribute__((unused))
TOOL vec at(float x, float y, float z) { return (vec){x, y, z}; }
TOOL vec plus(vec a, vec b, float by) { return (vec){a.x + b.x * by, a.y + b.y * by, a.z + b.z * by}; }
TOOL ink light(float red, float green, float blue, float by) { return (ink){red * by, green * by, blue * by}; }
TOOL float chance(float n) { const float s = sinf(n * 127.1f + 11.7f) * 43758.547f; return s - floorf(s); }
TOOL float part(float x) { return x - floorf(x); }
TOOL float mixed(float a, float b, float by) { return a + (b - a) * by; }
TOOL float held(float low, float x, float high) { return x < low ? low : x > high ? high : x; }
