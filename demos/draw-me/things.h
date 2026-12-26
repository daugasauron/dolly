// The things a picture is put together from. The model writes a function of these calls; things.cpp draws them.
#pragma once
#include <math.h>
#include <stdlib.h>
// A small model mixes them up at times: a word where a number belongs counts as 0.6, and a number is no colour.
struct Number { float is; Number(double v) : is((float)v) {} Number(float v) : is(v) {} Number(int v) : is((float)v) {} Number(const char *) : is(0.6f) {} };
struct Word { const char *is; Word(const char *v) : is(v) {} Word(double) : is("") {} Word(int) : is("") {} };
// What the person asked for is called next: it stands clear of the rest, in front, and is not small.
void asked(const char *name);
void from(Word place = "", ...);
void sky(Word time = "", ...);
void stars(Number amount = 0.5, ...);
void moon(Number x = 0.4, Number y = 0.6, Number size = 0.4, ...);
void sun(Number x = 0.4, Number y = 0.3, Number size = 0.4, ...);
void clouds(Number amount = 0.5, ...);
void aurora(Number amount = 0.7, Word colour = "green", ...);
void galaxy(Number x = 0, Number y = 0.5, Number size = 0.7, ...);
void hills(Number height = 0.5, ...);
void trees(Number amount = 0.5, ...);
void sea(Number waves = 0.4, Word colour = "blue", ...);
void fire(Number x = 0, Number size = 0.5, ...);
void house(Number x = 0.4, Number size = 0.4, ...);
void castle(Number x = 0, Number size = 0.6, ...);
void lighthouse(Number x = 0.4, Number size = 0.6, ...);
void bridge(Number x = 0, Number size = 0.7, ...);
void train(Number x = 0, Number size = 0.5, ...);
void balloon(Number x = 0, Number y = 0.5, Number size = 0.5, ...);
void whale(Number x = 0, Number size = 0.6, ...);
// An animal by what makes it easy to know, in words: "green, four legs, long neck, wings, long tail".
void animal(Word like = "", Number x = 0, Number size = 0.5, ...);
// The same with what a program says of it: where, how high (with wings it flies there), how large, or first a colour.
void animalAs(const char *looks, Number x, Number y, Number size, ...);
void animalAs(const char *looks, Number x = 0, Number size = 0.5, ...);
void animalAs(const char *looks, const char *colour, Number x = 0, Number size = 0.5, ...);
void desert(Number dunes = 0.5, ...);
void boat(Number x = 0, Number size = 0.4, ...);
void flowers(Number amount = 0.5, Word colour = "pink", ...);
void mist(Number amount = 0.4, ...);
void rain(Number amount = 0.5, ...);
void snow(Number amount = 0.5, ...);
void drops(Number amount = 0.6, ...);
#ifndef THINGS_OWN // what a small model calls them too
#define waves sea
#define water sea
#define ocean sea
#define lake sea
#define river sea
#define ship boat
#define palace castle
#define fortress castle
#define balloons balloon
#define dunes desert
#define sand desert
#define storm rain
#define star stars
#define cloud clouds
#define flower flowers
#define window drops
#define campfire fire
#define flames fire
#define tree trees
#define forest trees
#define village house
#define town house
#define city house
#define cabin house
#define cottage house
#define hut house
#define boats boat
#define sailboat boat
#define houses house
#define glass drops
#define hill hills
#define mountains hills
#define mountain hills
#define fog mist
#define lights aurora
#endif
