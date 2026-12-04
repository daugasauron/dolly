/* rustc hands its linker the arguments in a response file (@FILE) once they exceed the libc's
 * ARG_MAX, 128 KiB, as WordCraft's do: winit's and webbrowser's web-sys and js-sys bindings
 * export 3078 symbols, 252 KB of arguments. dolly-rust-link reads arguments alone, so this
 * reads the file (an argument a line, rustc escaping a backslash or space with a backslash)
 * and runs dolly-rust-link with its arguments, which a spawn takes up to 1 MiB. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char linker[] = "/opt/rust-sdk/bin/dolly-rust-link";
static char **args;
static size_t count, capacity;

static void push(char *argument) {
  if (count + 1 >= capacity) {
    capacity = capacity ? capacity * 2 : 64;
    if (!(args = realloc(args, capacity * sizeof(*args)))) exit(1);
  }
  args[count++] = argument;
}

static void expand(const char *path) {
  FILE *file = fopen(path, "r");
  if (!file) { perror(path); exit(1); }
  char *line = NULL;
  size_t size = 0;
  ssize_t length;
  while ((length = getline(&line, &size, file)) >= 0) {
    if (length && line[length - 1] == '\n') line[--length] = '\0';
    char *argument = malloc((size_t)length + 1), *out = argument;
    if (!argument) exit(1);
    for (const char *in = line; *in; in++) *out++ = *in == '\\' && in[1] ? *++in : *in;
    *out = '\0';
    push(argument);
  }
  fclose(file);
}

int main(int argc, char **argv) {
  push((char *)linker);
  for (int i = 1; i < argc; i++) {
    if (argv[i][0] == '@') expand(argv[i] + 1);
    else push(argv[i]);
  }
  args[count] = NULL;
  execv(linker, args);
  perror(linker);
  return 1;
}
