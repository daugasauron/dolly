#define _GNU_SOURCE
#include <dolly/runtime.h>
#include <ctype.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* The arguments after expanding response files, as argv is laid out. */
static char **expanded;
static int expanded_count;
static size_t expanded_capacity;

static int append(char *arg) {
  if ((size_t)expanded_count + 1 >= expanded_capacity) {
    expanded_capacity = expanded_capacity ? 2 * expanded_capacity : 64;
    if (!(expanded = realloc(expanded, expanded_capacity * sizeof(*expanded)))) return -1;
  }
  expanded[expanded_count++] = arg;
  expanded[expanded_count] = NULL;
  return 0;
}

/* rustc writes its arguments to a file, named as @FILE, once they pass the
 * platform's limit (sysconf(_SC_ARG_MAX)): one a line, a backslash or a space
 * escaped by a backslash. */
static int append_response_file(const char *path) {
  FILE *file = fopen(path, "r");
  if (!file) { perror(path); return -1; }
  char *line = NULL;
  size_t size = 0;
  ssize_t length;
  while ((length = getline(&line, &size, file)) >= 0) {
    if (length && line[length - 1] == '\n') line[--length] = 0;
    char *arg = malloc((size_t)length + 1), *out = arg;
    if (!arg) return -1;
    for (const char *in = line; *in; in++) *out++ = in[0] == '\\' && in[1] ? *++in : *in;
    *out = 0;
    if (append(arg)) return -1;
  }
  if (ferror(file)) { perror(path); return -1; }
  free(line);
  fclose(file);
  return 0;
}

/* cc reads a response file as the GNU tools do: a backslash keeps the next
 * character, so every argument is one line with its separators escaped. */
static int write_response_file(const char *path, char **args, int count) {
  FILE *file = fopen(path, "w");
  if (!file) { perror(path); return -1; }
  for (int i = 0; i < count; i++) {
    if (!args[i][0]) fputs("\"\"", file);
    for (const char *c = args[i]; *c; c++) {
      if (strchr(" \t\n\\'\"", *c)) fputc('\\', file);
      fputc(*c, file);
    }
    fputc('\n', file);
  }
  if (ferror(file) | fclose(file)) { perror(path); return -1; }
  return 0;
}

/* Translate the experimental Rust Emscripten target's linker vocabulary to
 * Dolly cc. Executables link threaded, so std::thread works under threads@0.
 * Unsupported Emscripten modes remain errors. */
int main(int argc, char **argv) {
  int responded = 0;
  for (int i = 0; i < argc; i++) {
    if (i && argv[i][0] == '@' ? (responded = 1, append_response_file(argv[i] + 1)) : append(argv[i])) return 1;
  }
  argc = expanded_count;
  argv = expanded;
  char directory[] = "/tmp/dolly-rust-link.XXXXXX", response[sizeof directory + sizeof "/args"];
  if (!mkdtemp(directory)) { perror("mkdtemp"); return 1; }
  snprintf(response, sizeof response, "%s/args", directory);
  size_t capacity = (size_t)argc + 4;
  for (int i = 1; i < argc; i++) capacity += strlen(argv[i]);
  char **args = calloc(capacity, sizeof(*args));
  char **links = calloc((size_t)argc, sizeof(*links));
  if (!args || !links) return 1;
  int count = 0, files = 0, status = 1;
  args[count++] = "/bin/cc";
  int shared = 0, host = 0;
  for (int i = 1; i < argc; i++) {
    if (!strcmp(argv[i], "-sSIDE_MODULE=2")) shared = 1;
    if (!strcmp(argv[i], "-rdynamic")) host = 1;
  }
  if (shared) args[count++] = "-Wl,--no-export-dynamic";
  else args[count++] = "-pthread";
  if (host && !shared) {
    /* A program that loads Rust libraries, as rustc loads procedural macros:
     * std inside a loaded library imports these from its host (dlopen is the
     * libc's, over dso@0's client). A library imports nothing else of the
     * program's own (a procedural macro talks to rustc through its bridge's
     * pointers), so of those the program exports none: cc -rdynamic still
     * exports the runtime it shares, libc and the allocator. rustc's 254,215
     * functions exceeded wasmtime's limit on a module's exports. Of what
     * --export-dynamic would give, the loader also needs its record for the
     * other threads (__dolly_dso_threads): without it a threaded host loads
     * nothing. */
    args[count++] = "-Wl,--no-export-dynamic";
    args[count++] = "-Wl,--export=posix_spawnp,--export=fork,--export=_exit,--export=setgroups,--export=chroot,"
                    "--export=__dolly_dso_threads";
  }
  for (int i = 1; i < argc; i++) {
    char *arg = argv[i];
    if (!strcmp(arg, "-s")) {
      if (++i >= argc) goto invalid;
      arg = argv[i];
      const char *prefix = "EXPORTED_FUNCTIONS=[";
      if (strncmp(arg, prefix, strlen(prefix))) goto invalid;
      char *cursor = arg + strlen(prefix);
      while (*cursor != ']') {
        if (cursor[0] != '"' || cursor[1] != '_') goto invalid;
        cursor += 2; /* Emscripten adds one underscore to Wasm symbol names. */
        char *begin = cursor;
        while (isalnum((unsigned char)*cursor) || *cursor == '_' || *cursor == '.' || *cursor == '$') cursor++;
        if (*cursor != '"' || cursor == begin) goto invalid;
        char *option;
        if (asprintf(&option, "-Wl,--export=%.*s", (int)(cursor - begin), begin) < 0) goto done;
        args[count++] = option;
        cursor++;
        if (*cursor == ',') cursor++;
        else if (*cursor != ']') goto invalid;
      }
      if (cursor[1]) goto invalid;
      continue;
    }
    /* Dolly malloc already returns NULL on failure. Wasm i64 crosses its
     * typed process ABI directly; there is no Emscripten JavaScript wrapper. */
    if (!strcmp(arg, "-sABORTING_MALLOC=0") || !strcmp(arg, "-sWASM_BIGINT")) continue;
    if (!strcmp(arg, "-sSIDE_MODULE=2")) arg = "-shared";
    if (!strcmp(arg, "-fwasm-exceptions")) arg = "-fexceptions";
    /* What rustc passes for limited debug info (Cargo's `debug = 1`), in emcc's spelling. */
    if (!strcmp(arg, "--profiling-funcs")) arg = "-g1";
    size_t length = strlen(arg);
    if (length > 5 && !strcmp(arg + length - 5, ".rlib")) {
      char *path;
      if (asprintf(&path, "%s/%d.a", directory, files) < 0) goto done;
      char absolute[PATH_MAX];
      if (!realpath(arg, absolute) || symlink(absolute, path)) { perror(arg); goto done; }
      links[files++] = path;
      arg = path;
    }
    args[count++] = arg;
    continue;
invalid:
    fprintf(stderr, "dolly-rust-link: unsupported linker setting: %s\n", arg);
    status = 64;
    goto done;
  }
  /* Arguments rustc found too long to pass go to cc in a file as well. */
  char option[sizeof response + 1];
  if (responded) {
    if (write_response_file(response, args + 1, count - 1)) goto done;
    snprintf(option, sizeof option, "@%s", response);
    args[1] = option;
    count = 2;
  }
  int pid = dolly_spawn(args[0], count, args, 0, 1, 2);
  if (pid < 0) { errno = -pid; perror("dolly-rust-link: spawn cc"); goto done; }
  int error = dolly_wait(pid, &status);
  if (error) { errno = -error; perror("dolly-rust-link: wait cc"); status = 1; }
done:
  for (int i = 0; i < files; i++) unlink(links[i]);
  if (responded) unlink(response);
  rmdir(directory);
  return status;
}
