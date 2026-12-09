#define _POSIX_C_SOURCE 200809L
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

static const char sections[] = "123456789";

// The first line of a page that is text, not a roff request: a cat page's
// summary, a man page's NAME line.
static int summary(const char *path, char *line, size_t capacity) {
  FILE *page = fopen(path, "r");
  if (page == NULL) return 0;
  int found = 0;
  while (!found && fgets(line, (int)capacity, page) != NULL) {
    line[strcspn(line, "\n")] = '\0';
    found = line[0] != '\0' && line[0] != '.' && line[0] != '\'';
  }
  fclose(page);
  return found;
}

static int contains(const char *text, const char *word) {
  for (const char *start = text; *start != '\0'; start++) {
    size_t index = 0;
    while (word[index] != '\0' && tolower((unsigned char)start[index]) == tolower((unsigned char)word[index])) index++;
    if (word[index] == '\0') return 1;
  }
  return 0;
}

// man -k WORD: each page whose name or summary has WORD, in any case.
static int search(const char *word) {
  int found = 0;
  for (const char *section = sections; *section != '\0'; section++) {
    for (const char *kind = "cm"; *kind != '\0'; kind++) {
      char directory[64];
      snprintf(directory, sizeof(directory), "/usr/share/man/%s%c", *kind == 'c' ? "cat" : "man", *section);
      DIR *pages = opendir(directory);
      if (pages == NULL) continue;
      for (struct dirent *entry; (entry = readdir(pages)) != NULL;) {
        const size_t length = strlen(entry->d_name);
        if (length < 3 || entry->d_name[length - 2] != '.' || entry->d_name[length - 1] != *section) continue;
        char path[4096], line[512] = "";
        snprintf(path, sizeof(path), "%s/%s", directory, entry->d_name);
        summary(path, line, sizeof(line));
        if (!contains(entry->d_name, word) && !contains(line, word)) continue;
        printf("%.*s (%c) %s\n", (int)(length - 2), entry->d_name, *section, line);
        found = 1;
      }
      closedir(pages);
    }
  }
  if (!found) fprintf(stderr, "man: nothing appropriate for %s\n", word);
  return found ? 0 : 1;
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "--help") == 0) {
    fputs("usage: man [SECTION] NAME, or man -k WORD\n"
          "Print the manual page NAME: /usr/share/man/catN/NAME.N, a page as plain text, or\n"
          "else /usr/share/man/manN/NAME.N, a page as upstream ships it (mdoc or man source,\n"
          "printed unformatted), from section 1 on, or SECTION alone.\n"
          "man -k WORD lists the pages whose name or first line has WORD.\n"
          "A terminal gets the page through $PAGER, a shell command, or else through\n"
          "less when it is installed (amy install less). Output that is not a terminal\n"
          "is never paged, so nothing waits for a key.\n"
          "example: man grep\n", stdout);
    return 0;
  }
  if (argc == 3 && strcmp(argv[1], "-k") == 0 && argv[2][0] != '\0') return search(argv[2]);
  // man 7 NAME: the section alone.
  const char *only = argc == 3 && strlen(argv[1]) == 1 && strchr(sections, argv[1][0]) != NULL ? argv[1] : NULL;
  const char *name = argv[argc - 1];
  if ((argc != 2 && only == NULL) || name[0] == '-' || strchr(name, '/') != NULL) {
    fputs("usage: man [SECTION] NAME, or man -k WORD\n", stderr);
    return 2;
  }
  for (const char *section = only != NULL ? only : sections; *section != '\0'; section++) {
    for (const char *kind = "cm"; *kind != '\0'; kind++) {
      char path[4096];
      if (snprintf(path, sizeof(path), "/usr/share/man/%s%c/%s.%c", *kind == 'c' ? "cat" : "man", *section, name,
                   *section) >= (int)sizeof(path)) continue;
      FILE *page = fopen(path, "r");
      if (page == NULL) continue;
      // Paged as Git pages: by $PAGER, else by less when it is installed, and
      // with Git's LESS, which prints a page that fits the screen and returns.
      const char *pager = getenv("PAGER");
      if (isatty(STDOUT_FILENO) && dup2(fileno(page), STDIN_FILENO) == STDIN_FILENO) {
        setenv("LESS", "FRX", 0);
        return WEXITSTATUS(system(pager != NULL && *pager != '\0' ? pager : "$(command -v less || command -v cat)"));
      }
      char buffer[4096];
      size_t count;
      while ((count = fread(buffer, 1, sizeof(buffer), page)) > 0) fwrite(buffer, 1, count, stdout);
      fclose(page);
      // Output that could not be written fails the command, as any other error does.
      if (fflush(stdout) != 0) {
        fprintf(stderr, "man: write error: %s\n", strerror(errno));
        return 1;
      }
      return 0;
    }
    if (only != NULL) break;
  }
  fprintf(stderr, "man: no manual entry for %s\n", name);
  return 1;
}
