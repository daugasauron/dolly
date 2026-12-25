// cable-check: boxes joined, late, again and in vain, through cable.c. Prints what fails; ends with 0 where nothing does.
#include "../apps/cable.h"

#include <stdio.h>
#include <string.h>
#include <unistd.h>

static int failures;

static void turn(box **boxes, int count, int wanted_ended) {
  for (int n = 0; n < 1000; n++) {
    int runs = 0;
    for (int i = 0; i < count; i++) {
      const int changed = box_turn(boxes[i]);
      box_state s;
      box_look(boxes[i], &s);
      runs += changed || s.runs;
    }
    if (!runs && wanted_ended) return;
    usleep(5000);
  }
}

static void expect(const char *what, box *b, const char *text) {
  char got[256] = "";
  FILE *file = fopen(box_out(b), "r");
  if (file) {
    got[fread(got, 1, sizeof got - 1, file)] = 0;
    fclose(file);
  }
  box_state s;
  box_look(b, &s);
  const int same = strcmp(got, text) == 0;
  printf("%s %s: run %ld, code %d, in %ld, out %ld, %ld ms\n", same ? "ok  " : "FAIL", what, s.run, s.code, s.in, s.out, s.took);
  if (!same) printf("     wanted <%s>, got <%s>\n", text, got), failures++;
}

int main(void) {
  box *a = box_make(901), *b = box_make(902), *c = box_make(903);
  box *all[] = {a, b, c};
  box_set(a, "printf '3\\n1\\n2\\n'", 0);
  turn(all, 1, 1);
  expect("a line's output", a, "3\n1\n2\n");
  box_set(b, "sort", 901);  // Plugged in after its source has ended.
  box_set(c, "wc -l", 902);
  turn(all, 3, 1);
  expect("plugged in late", b, "1\n2\n3\n");
  expect("the third", c, "3\n");
  box_set(a, "seq 1 200000", 0);
  turn(all, 3, 1);
  expect("everything behind a changed line follows", c, "200000\n");
  box_set(b, "head -n 1", 901);
  turn(all, 3, 1);
  expect("a reader that has enough", c, "1\n");
  box_set(b, "no-such-command", 901);
  turn(all, 3, 1);
  expect("one that cannot run", c, "0\n");
  box_state s;
  box_look(b, &s);
  if (s.code != 127) printf("FAIL its code is %d\n", s.code), failures++;
  box_set(b, "sleep 60", 901);
  turn(all, 3, 0) /* 5 s */;
  box_set(b, "cat | head -n 2", 901);
  turn(all, 3, 1);
  expect("after one that would not end", c, "2\n");
  for (int i = 0; i < 3; i++) box_end(all[i]);
  return failures != 0;
}
