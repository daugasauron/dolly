/* picture [FILE ...]: each picture framed on a wall of shakira's room, in a window of its own. Without a FILE the browser asks for one
 * of the user's. The file is read once; q or its leader's q takes the picture down. */
#include <errno.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;
#include <tina.h>
#define STBI_ONLY_JPEG
#define STBI_ONLY_PNG
#define STB_IMAGE_IMPLEMENTATION
#include "stb_image.h"

#define ROOM "/tmp/shakira"
#define PICTURES "/workspace/pictures"

typedef struct { int width, height, turned; unsigned char *rgba; } image; /* TURNED: how the camera was held, EXIF's 1 to 8. */

static int held(const unsigned char *b, size_t size) {
  for (size_t at = 2; size > 4 && b[0] == 0xff && b[1] == 0xd8 && at + 4 < size && b[at] == 0xff;) {
    const size_t length = (size_t)b[at + 2] << 8 | b[at + 3], end = at + 2 + length;
    if (b[at + 1] == 0xda || end > size) break;
    if (b[at + 1] == 0xe1 && length > 24 && memcmp(b + at + 4, "Exif\0\0", 6) == 0) {
      const unsigned char *t = b + at + 10; const size_t room = length - 8; const int little = t[0] == 'I';
#define TWO(i) (little ? (unsigned)t[i] | (unsigned)t[(i) + 1] << 8 : (unsigned)t[i] << 8 | (unsigned)t[(i) + 1])
      const size_t list = little ? TWO(4) | (size_t)TWO(6) << 16 : (size_t)TWO(4) << 16 | TWO(6);
      if (list + 2 > room) break;
      for (size_t n = 0, many = TWO(list); n < many && list + 2 + n * 12 + 12 <= room; n++)
        if (TWO(list + 2 + n * 12) == 0x0112) { const unsigned is = TWO(list + 10 + n * 12); return is >= 1 && is <= 8 ? (int)is : 1; }
#undef TWO
    }
    at = end;
  }
  return 1;
}

static int load(const char *path, image *out) {
  FILE *file = fopen(path, "rb"); if (!file) return fprintf(stderr, "picture: %s: %s\n", path, strerror(errno)), -1;
  fseek(file, 0, SEEK_END); const long size = ftell(file); rewind(file);
  unsigned char *bytes = size > 0 ? malloc((size_t)size) : NULL; const size_t got = bytes ? fread(bytes, 1, (size_t)size, file) : 0; fclose(file);
  int parts; out->rgba = got ? stbi_load_from_memory(bytes, (int)got, &out->width, &out->height, &parts, 4) : NULL;
  out->turned = got ? held(bytes, got) : 1; free(bytes);
  return out->rgba ? 0 : (fprintf(stderr, "picture: %s is no JPEG or PNG\n", path), -1);
}

/* The mean of what the point X, Y of a W by H picture covers, upright. */
static uint32_t point(const image *p, int x, int y, int w, int h) {
  const int side = p->turned > 4, W = side ? p->height : p->width, H = side ? p->width : p->height;
  const int x0 = (int)((long)x * W / w), y0 = (int)((long)y * H / h); int x1 = (int)((long)(x + 1) * W / w), y1 = (int)((long)(y + 1) * H / h);
  if (x1 <= x0) x1 = x0 + 1;
  if (y1 <= y0) y1 = y0 + 1;
  unsigned long sum[3] = {0}, many = 0;
  for (int v = y0; v < y1; v++) for (int u = x0; u < x1; u++) {
    int a = u, b = v; const int right = W - 1 - u, low = H - 1 - v;
    switch (p->turned) { case 2: a = right; break; case 3: a = right, b = low; break; case 4: b = low; break; case 5: a = v, b = u; break;
      case 6: a = v, b = right; break; case 7: a = low, b = right; break; case 8: a = low, b = u; }
    const unsigned char *c = p->rgba + ((size_t)b * (size_t)p->width + (size_t)a) * 4;
    for (int k = 0; k < 3; k++) sum[k] += (c[k] * c[3] + 0xf0u * (255u - c[3])) / 255u; /* what is clear shows the mount */
    many++;
  }
  return 0xff000000u | (uint32_t)(sum[2] / many) << 16 | (uint32_t)(sum[1] / many) << 8 | (uint32_t)(sum[0] / many);
}

static uint32_t grey(double r, double g, double b, double by) {
  const int R = (int)fmin(r * by, 255), G = (int)fmin(g * by, 255), B = (int)fmin(b * by, 255);
  return 0xff000000u | (uint32_t)B << 16 | (uint32_t)G << 8 | (uint32_t)R;
}

/* A dark frame, a thin line of gold, a mount cut aslant, the picture. */
static void draw(const image *p, uint32_t *to, int w, int h, int wood, int mount) {
  const int line = wood / 7 + 1, bevel = wood / 9 + 1, inner = wood + mount;
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
    const int left = x, right = w - 1 - x, top = y, low = h - 1 - y;
    const int in = (int)fmin(fmin(left, right), fmin(top, low)); const int from = in == top ? 0 : in == left ? 1 : in == right ? 2 : 3; /* the light comes from above */
    static const double wooden[] = {1.5, 1.1, 0.85, 0.65}, cut[] = {0.72, 0.86, 1.0, 1.04};
    uint32_t c;
    if (in < wood - line) { const double round = sin(3.14159 * (in + 0.5) / (wood - line)); const double grain = 1 + 0.10 * sin((from == 0 || from == 3 ? y * 1.9 + sin(x * 0.013) * 3 : x * 1.9 + sin(y * 0.013) * 3)); c = grey(46, 38, 33, wooden[from] * (0.55 + 0.6 * round) * grain); }
    else if (in < wood) c = grey(214, 178, 82, wooden[from] * 0.72);
    else if (in < inner - bevel) c = grey(166, 160, 148, in < wood + bevel * 2 && from == 0 ? 0.86 : 1);
    else if (in < inner) c = grey(180, 174, 162, cut[from]);
    else c = point(p, x - inner, y - inner, w - 2 * inner, h - 2 * inner);
    to[(size_t)y * (size_t)w + (size_t)x] = c;
  }
}

static int put(const char *path, const char *text) {
  char part[300]; snprintf(part, sizeof part, "%s.%d", path, (int)getpid());
  FILE *file = fopen(part, "w"); if (!file) return -1;
  fputs(text, file); return fclose(file) == 0 && rename(part, path) == 0 ? 0 : -1;
}

/* The room's height in pixels, once it hangs there as a picture; 0 where there is no room. */
static int room(uint64_t id) {
  char path[300]; if (access(ROOM "/pid", F_OK) != 0) return 0;
  mkdir(ROOM "/window", 0777); snprintf(path, sizeof path, ROOM "/window/%llu", (unsigned long long)id); mkdir(path, 0777);
  snprintf(path, sizeof path, ROOM "/window/%llu/kind", (unsigned long long)id); put(path, "picture\n");
  snprintf(path, sizeof path, ROOM "/window/%llu/eye", (unsigned long long)id);
  for (int n = 0; n < 100; n++, usleep(50000)) {
    float eye[32]; FILE *file = fopen(path, "rb"); const size_t got = file ? fread(eye, 4, 32, file) : 0; if (file) fclose(file);
    if (got == 32 && eye[23] > 100 && eye[23] < 20000) return (int)eye[23];
  }
  return 0;
}

static void tell(const char *line) {
  int pid = 0; FILE *file = fopen(ROOM "/pid", "r"); if (file) { if (fscanf(file, "%d", &pid) != 1) pid = 0; fclose(file); }
  if (pid <= 0) return;
  if (put(ROOM "/command", line) == 0) kill(pid, SIGUSR1);
}

/* The browser's file, in a folder of its own: upload never replaces one. PATH is where it lies; the room is told, to hang it again when the
 * house is opened the next time. */
static int asked(char *path, size_t size) {
  char folder[64], command[96], line[400]; mkdir("/workspace", 0777), mkdir(PICTURES, 0777);
  int n = 1; do snprintf(folder, sizeof folder, PICTURES "/%d", n); while (mkdir(folder, 0777) != 0 && errno == EEXIST && ++n < 1000);
  snprintf(command, sizeof command, "upload %s/", folder); *path = 0;
  FILE *said = popen(command, "r"); if (!said) return perror("picture: upload"), -1;
  while (fgets(line, sizeof line, said)) if (strncmp(line, "upload: saved ", 14) == 0) line[strcspn(line, "\n")] = 0, snprintf(path, size, "%s", line + 14);
  pclose(said); if (!*path) rmdir(folder);
  if (*path) snprintf(line, sizeof line, "expect picture %.380s\n", path), tell(line);
  return *path ? 0 : -1;
}

static int hang(const char *path) {
  image p; if (load(path, &p) != 0) return 1;
  const char *name = strrchr(path, '/') ? strrchr(path, '/') + 1 : path; tina_window window;
  if (tina_window_open(&window, name, 64, 64) != 0) return perror("picture: window"), 1;
  const int high = room(window.id), side = p.turned > 4, W = side ? p.height : p.width, H = side ? p.width : p.height;
  const double most = (high ? high : 900) * 0.62, by = fmin(most * 1.35 / W, most / H); int w = (int)(W * by), h = (int)(H * by);
  const int wood = (int)(most * 0.030) + 4, mount = (int)(most * 0.075); if (w < 40) w = 40; if (h < 40) h = 40;
  w += 2 * (wood + mount), h += 2 * (wood + mount);
  uint32_t *pixels = malloc((size_t)w * (size_t)h * 4); if (!pixels) return perror("picture"), 1;
  draw(&p, pixels, w, h, wood, mount), stbi_image_free(p.rgba);
  if (tina_window_resize(&window, (uint32_t)w, (uint32_t)h) != 0 || tina_window_rows(&window, 0, (uint32_t)h, pixels) != 0) return perror("picture: frame"), 1;
  tina_window_damage(&window, 0, 0, (uint32_t)w, (uint32_t)h); free(pixels);
  char line[64]; snprintf(line, sizeof line, "wall %llu\n", (unsigned long long)window.id);
  if (high) usleep(300000), tell(line);
  for (;;) {
    struct pollfd ready = {window.events, POLLIN, 0}; if (poll(&ready, 1, -1) < 0 && errno != EINTR) return perror("picture"), 1;
    tina_record records[16]; const int got = tina_window_read(&window, records, 16); if (got < 0) return 1;
    for (int i = 0; i < got; i++)
      if (records[i].type == DOLLY_ARETHA_CLOSE || (records[i].type == DOLLY_ARETHA_KEY && records[i].key_length == 1 && records[i].data[0] == 'q')) return tina_window_close(&window), 0;
  }
}

int main(int count, char **files) {
  char path[400];
  if (count == 2 && strcmp(files[1], "--help") == 0) return puts("usage: picture [FILE ...]\nA JPEG or PNG framed on a wall of the room; without a FILE the browser asks for one."), 0;
  if (count < 2) return asked(path, sizeof path) == 0 ? hang(path) : 1;
  for (int i = 1; i < count - 1; i++) {
    pid_t child; char *one[] = {files[0], files[i], NULL}; const int failed = posix_spawnp(&child, files[0], NULL, NULL, one, environ);
    if (failed) fprintf(stderr, "picture: %s: %s\n", files[i], strerror(failed));
  }
  return hang(files[count - 1]);
}
