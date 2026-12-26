/* city.h: what city.c and the program that shows it say to each other. */
#pragma once

#define MOST 2048
#define FUNCTIONS 4096
#define MAGIC 0x59544943

struct body
{
	float half[3]; /* Half its length, height and depth; a ball's radius, 0, 0. */
	float at[3], turn[4], speed[3], spin[3];
};

/* What the engine is told: this body is now at place AT. One without a length is none. */
struct order
{
	int at;
	struct body body;
};

struct frame
{
	int magic, count, awake, functions, heard; /* HEARD: how many orders. */
}; /* COUNT bodies follow, then a byte for each of the FUNCTIONS: whether it ran. */
