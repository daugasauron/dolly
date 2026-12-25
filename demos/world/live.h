/* live.h: a land's text with its plain numbers taken out, so that a number that is drawn needs no compiler: the program that stands takes
   its value. Where a number must stay what it is (a whole one beside / % [ ] << & |), it stays in the shape. */
#pragma once
#include <ctype.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { LIVE = 96, SHAPE = 12000 };
struct live { char shape[SHAPE]; float value[LIVE]; int count, light[LIVE]; };   /* LIGHT: 1 to 5 (less than 0: it is taken away from none) where a number only says what lights and covers the land. */

/* Which of the five NAME is, 0 where it is none or the text says it more than once: the land may then hang on it. */
static int live_light(const char *text, const char *name) {
  static const char *const names[] = {"sun", "mist", "snow", "green", "clouds"};
  const size_t n = strlen(name);
  int which = 0, times = 0;
  for (int i = 0; i < 5; i++) if (!strcmp(name, names[i])) which = i + 1;
  for (const char *at = text; which && (at = strstr(at, name)); at += n)
    times += (at == text || !(isalnum((unsigned char)at[-1]) || at[-1] == '_')) && !(isalnum((unsigned char)at[n]) || at[n] == '_');
  return times == 1 ? which : 0;
}

/* What TEXT is without its numbers, and them; to OUT, if any, the C that takes them from K. */
static void live_read(const char *text, struct live *to, FILE *out) {
  static char globals[LIVE * 80];
  char name[64] = "", before = 0, before_that = 0;
  int depth = 0;
  size_t shape = 0, more = 0;
  *to = (struct live){0}, globals[0] = 0;
  for (const char *at = text; *at;) {
    const char *end = at + 1;
    if (at[0] == '/' && at[1] == '*') { end = strstr(at + 2, "*/"), end = end ? end + 2 : at + strlen(at); if (out) for (; at < end; at++) if (*at == '\n') fputc('\n', out); at = end; continue; }
    if (at[0] == '/' && at[1] == '/') { at += strcspn(at, "\n"); continue; }
    if (isalpha((unsigned char)*at) || *at == '_') {
      while (isalnum((unsigned char)*end) || *end == '_') end++;
      snprintf(name, sizeof name, "%.*s", (int)(end - at), at);
    } else if (isdigit((unsigned char)*at) || (*at == '.' && isdigit((unsigned char)at[1]))) {
      while (isalnum((unsigned char)*end) || *end == '.' || ((*end == '-' || *end == '+') && (end[-1] == 'e' || end[-1] == 'E'))) end++;
      char *read;
      const float value = strtof(at, &read);
      if (read < end && *read == 'f') read++;
      const char *next = end + strspn(end, " \t\n");
      const int whole = !memchr(at, '.', (size_t)(end - at)) && !memchr(at, 'e', (size_t)(end - at));
      const int stays = whole && ((before && strchr("/%[&|^", before)) || (before == '<' && before_that == '<') || (*next && strchr("/%]&|^:", *next)) || (next[0] == '<' && next[1] == '<'));
      const int global = depth == 0 && *next == ';' && (before == '=' || (before == '-' && before_that == '='));
      if (read == end && !stays && (depth > 0 || global) && to->count < LIVE && shape < SHAPE - 2) {
        to->light[to->count] = global ? live_light(text, name) * (before == '-' ? -1 : 1) : 0;
        to->value[to->count] = value, to->shape[shape++] = '#';
        if (global && more < sizeof globals - 100) more += (size_t)snprintf(globals + more, sizeof globals - more, " %s = %sK[%d];", name, before == '-' ? "-" : "", to->count);
        if (out) { if (global) fprintf(out, "%.*s", (int)(end - at), at); else fprintf(out, "K[%d]", to->count); }
        to->count++, before_that = before, before = '0', at = end;
        continue;
      }
    }
    if (*at == '{') depth++;
    if (*at == '}') depth--;
    if (out) fprintf(out, "%.*s", (int)(end - at), at);
    if (!isspace((unsigned char)*at)) {
      for (const char *c = at; c < end && shape < SHAPE - 2; c++) to->shape[shape++] = *c;
      before_that = before, before = end[-1];
    } else if (shape && to->shape[shape - 1] != ' ' && shape < SHAPE - 2) to->shape[shape++] = ' ';
    at = end;
  }
  if (out) fprintf(out, "\nstatic void globals(void) {%s }\n", globals);
}

/* The name of the program that TEXT is made into: another text of the same shape has the same. */
static inline void live_name(const struct live *text, char name[9]) {
  unsigned sum = 2166136261u;
  for (const char *c = text->shape; *c; c++) sum = (sum ^ (unsigned char)*c) * 16777619u;
  snprintf(name, 9, "%08x", sum);
}
