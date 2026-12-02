#define _POSIX_C_SOURCE 200809L

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static const char compiler_path[] =
    "/usr/libexec/dolly/process-bin/compiler";
// The C runtime's source, which the seed carries (libc/prepare.sh), and the
// compiler runs that build it, one a line, run in that directory.
static const char runtime_source[] = "/usr/src/libc";
static const char runtime_list[] = "build.list";

static int run_child(const char *path, char **argv) {
  pid_t pid;
  const int error = posix_spawn(&pid, path, NULL, NULL, argv, environ);
  if (error != 0) {
    fprintf(stderr, "dolly-bootstrap: %s: spawn failed: %s\n", path, strerror(error));
    return 126;
  }
  int status;
  if (waitpid(pid, &status, 0) != pid) {
    fprintf(stderr, "dolly-bootstrap: %s: wait failed: %s\n", path, strerror(errno));
    return 126;
  }
  return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}

// As cc does (programs/commands/toolchain.c): a compiler that could not start,
// 126, is tried again twice.
static int run_compiler(char **argv) {
  int status = 126;
  for (int attempt = 0; attempt < 3 && status == 126; ++attempt) {
    status = run_child(compiler_path, argv);
  }
  return status;
}

// The directories above PATH, as musl's Makefile makes them for its objects.
static int make_parents(char *path) {
  for (char *slash = strchr(path + 1, '/'); slash != NULL; slash = strchr(slash + 1, '/')) {
    *slash = 0;
    const int made = mkdir(path, 0777);
    *slash = '/';
    if (made != 0 && errno != EEXIST) return -1;
  }
  return 0;
}

// One line of the list: the compiler's arguments, its mode first.
static int run_list_line(char *line) {
  char *argv[4096] = {(char *)compiler_path};
  int argc = 1;
  for (char *word = strtok(line, " \t\n"); word != NULL; word = strtok(NULL, " \t\n")) {
    if (argc == (int)(sizeof(argv) / sizeof(*argv)) - 1) return 64;
    argv[argc++] = word;
  }
  argv[argc] = NULL;
  for (int index = 1; index + 1 < argc; ++index) {
    if (strcmp(argv[index], "-o") == 0 && make_parents(argv[index + 1]) != 0) {
      fprintf(stderr, "dolly-bootstrap: %s: %s\n", argv[index + 1], strerror(errno));
      return 1;
    }
  }
  return argc == 1 ? 0 : run_compiler(argv);
}

// Dolly's libc, the compiler's builtins and the seed's host clients, compiled
// by the seed's compiler into /usr/lib/dolly/process before any program links.
static int build_runtime(void) {
  char previous[PATH_MAX];
  if (getcwd(previous, sizeof(previous)) == NULL || chdir(runtime_source) != 0) {
    // A seed whose C runtime is prebuilt, as until arch-06's round 1, holds
    // no source: this bootstrap is built and pinned in such a world first.
    if (errno == ENOENT) return 0;
    fprintf(stderr, "dolly-bootstrap: %s: %s\n", runtime_source, strerror(errno));
    return 1;
  }
  FILE *list = fopen(runtime_list, "r");
  if (list == NULL) {
    fprintf(stderr, "dolly-bootstrap: %s/%s: %s\n", runtime_source, runtime_list, strerror(errno));
    return 1;
  }
  printf("dolly: building the C runtime from %s/%s\n", runtime_source, runtime_list);
  fflush(stdout);
  char *line = NULL;
  size_t capacity = 0;
  int status = 0;
  unsigned runs = 0;
  while (status == 0 && getline(&line, &capacity, list) > 0) {
    if (line[0] == '#') continue;
    char *text = strdup(line);
    status = text == NULL ? 1 : run_list_line(text);
    free(text);
    if (status != 0) fprintf(stderr, "dolly-bootstrap: status %d: %s", status, line);
    ++runs;
  }
  free(line);
  fclose(list);
  if (status == 0) printf("dolly: the C runtime: %u compiler runs\n", runs);
  if (chdir(previous) != 0) return 1;
  return status;
}

// The engine is the only program compiled before the root recipe runs; the
// recipe builds everything else, with RUN until Slop exists.
static int compile_engine(void) {
  static const char source[] = "/usr/src/dolly/dollyfile.c";
  static const char output[] = "/bin/dollyfile";
  printf("dolly: compiling %s to %s as a private process\n", source, output);
  fflush(stdout);
  char *arguments[] = {
      (char *)compiler_path, "--dolly-toolchain-mode=c", "-O1", (char *)source, "-o", (char *)output, NULL,
  };
  const int status = run_compiler(arguments);
  if (status != 0) {
    fprintf(stderr, "dolly-bootstrap: compiler failed for %s with status %d\n",
            output, status);
  }
  return status;
}

static char *read_boot_text(const char *path) {
  int descriptor = open(path, O_RDONLY);
  if (descriptor < 0) return NULL;
  struct stat metadata;
  if (fstat(descriptor, &metadata) != 0 || metadata.st_size <= 0 ||
      metadata.st_size > 8192) {
    close(descriptor);
    errno = EINVAL;
    return NULL;
  }
  char *text = malloc((size_t)metadata.st_size + 1);
  if (text == NULL) {
    close(descriptor);
    return NULL;
  }
  size_t offset = 0;
  while (offset < (size_t)metadata.st_size) {
    const ssize_t count = read(
        descriptor, text + offset, (size_t)metadata.st_size - offset);
    if (count < 0 && errno == EINTR) continue;
    if (count <= 0) {
      free(text);
      close(descriptor);
      errno = count == 0 ? EIO : errno;
      return NULL;
    }
    offset += (size_t)count;
  }
  if (close(descriptor) != 0) {
    free(text);
    return NULL;
  }
  while (offset != 0 && (text[offset - 1] == '\n' || text[offset - 1] == '\r')) {
    --offset;
  }
  text[offset] = 0;
  if (offset == 0) {
    free(text);
    errno = EINVAL;
    return NULL;
  }
  return text;
}

static int run_recipe(void) {
  char *recipe = read_boot_text("/etc/dolly/recipe.locator");
  if (recipe == NULL) {
    fprintf(stderr, "dolly-bootstrap: invalid boot configuration: %s\n",
            strerror(errno));
    return 1;
  }
  char *arguments[] = {"/bin/dollyfile", recipe, NULL};
  const int status = run_child("/bin/dollyfile", arguments);
  free(recipe);
  return status;
}

int main(int argc, char **argv) {
  (void)argv;
  if (argc != 1) return 64;
  int status = build_runtime();
  if (status == 0) status = compile_engine();
  return status == 0 ? run_recipe() : status;
}
