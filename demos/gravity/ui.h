/* ui.h: what gravity.c and ui.c, which writes over the picture and takes the keys, know of each other. */
#pragma once
#include <stdint.h>

enum { PLAIN, COMMENT, KEYWORD, NUMBER, STRING, DIRECTIVE, TYPE, CALL };

struct file {
  char path[320], name[64];
  char **lines, **first_lines;             /* As they are, and as they were before the first change (else NULL). */
  int count, first_count;
  int bricks, brick, base;                 /* How many, the first of them, how wide its tower is. */
  float x, z, works;                       /* WORKS: when the compiler began with it, 0 where it is not at it. */
  int unsaved, tone;                       /* TONE: 2 its test passed, 3 it failed, 0 not known. */
};

extern const float inks[8][3], changed_ink[3];
extern struct file files[];
extern int file_count, body_count, awake, focus_brick, focus_line, state, log_count, compiled_files, tests_passed, tests_failed, tests_run;
extern float step_ms, wave;
extern int error_file, error_line;
extern char error_words[];
extern char log_lines[][160], tests_red[], crash[], root[], build[];
extern double ui_now, compiled_in, compile_began;

void ui_hears(const float *at, float *pan, float *far); /* Where a sound is to the eye: -1 left to 1 right, and how far. */
void kinds_of(const char *line, uint8_t *kinds, int most, int *comment);
void compile(void);
void rewind_city(void);
void throw_ball(const float *at, const float *speed, float radius);
void set_line(int which, int line, const char *letters);
void insert_line(int which, int line, const char *letters);
void remove_line(int which, int line);
int restore_all(void);
int find_line(int which, const char *letters);
int file_named(const char *name);
int file_of_brick(int brick);
int brick_of_line(int which, int line);
void brick_place(int brick, int side, float *at, float *out);
float city_middle(float *at);
