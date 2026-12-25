/* functions FILE NAME: the C file again, in which each function it defines at its margin says that it ran, and after it the
   table of them. Every line stays where it was. */
#include <ctype.h>
#include <stdio.h>
#include <string.h>

enum { MOST = 512 };
static struct { int from, to; } found[MOST];

int main(int argc, char **argv) {
  static char line[4096];
  FILE *file = argc == 3 ? fopen(argv[1], "r") : NULL;
  if (!file) return fprintf(stderr, "usage: functions FILE NAME\n"), 1;
  int at = 0, from = 0, count = 0, open = 0, inside = 0;
  printf("#include \"ran.h\"\nstatic unsigned char ran_flag[%d];\n#line 1 \"%s\"\n", MOST, argv[1]);
  while (fgets(line, sizeof line, file)) {
    at++;
    if (*line == '{' && line[1 + strspn(line + 1, " \t\r")] == '\n' && !open && from && count < MOST) {
      printf("{ ran_flag[%d] = 1; RAN_IN( \"%s\", %d );\n", count, argv[2], from);
      found[count++].from = from;
      inside = open = 1;
      continue;
    }
    fputs(line, stdout);
    if (*line == '{') open = 1;
    else if (*line == '}') {
      if (inside) found[count - 1].to = at;
      open = inside = from = 0;
    } else if (!open && (isalpha((unsigned char)*line) || *line == '_'))
      from = strchr(line, '(') && !strchr(line, ';') && !strchr(line, '=') ? at : 0;
    else if (!open && (*line == '\n' || strchr(line, ';'))) from = 0;
  }
  printf("\nstatic const struct function ran_table[] = {\n");
  for (int i = 0; i < count; i++) printf("{ %d, %d },\n", found[i].from, found[i].to);
  printf("{ 0, 0 } };\n__attribute__((constructor)) static void ran_tell(void) { ran_add(\"%s\", ran_table, ran_flag); }\n", argv[2]);
  return fclose(file) != 0;
}
