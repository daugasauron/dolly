// The perimeter test's guest program (test/perimeter-browser.mjs), built by the image's cc:
// `guest MODE MARKER URL` drives one module with the marker and a listener's URL in what it hands
// the page. gpu: a frame on a surface from a shader whose comment names them, and a shader that
// fails to compile on them; audio: PCM; touch: button labels of markup and URLs; threads: eight
// threads printing them; dso: a library it loads (built with -DLIBRARY) prints them; deep:
// recursion deeper than a browser stack, which stack-wrap gives it (stack@0).
#include <stdint.h>
#include <stdio.h>

#ifdef LIBRARY
void perimeter_library(const char *marker, const char *url) {
  printf("library: \033]8;;%s/dso\033\\%s\033]8;;\033\\ <a href=\"%s/dso\">x</a>\n", url, marker, url);
}
#else
#include <dlfcn.h>
#include <errno.h>
#include <dolly/audio.h>
#include <dolly/gpu.h>
#include <dolly/touch.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static const char *marker, *url;

static int gpu(void) {
  static dolly_gpu g;
  char shader[1024], broken[512];
  if (dolly_gpu_open(&g, 640, 480) < 0) { perror("gpu"); return 2; }
  snprintf(shader, sizeof shader, "// <img src=x onerror=fetch('%s/gpu')> %s\n"
    "@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {\n"
    "  var p = array(vec2f(-1, -1), vec2f(3, -1), vec2f(-1, 3));\n  return vec4f(p[i], 0, 1);\n}\n"
    "@fragment fn fs() -> @location(0) vec4f { return vec4f(1, 0.2, 0, 1); }\n", url, marker);
  snprintf(broken, sizeof broken, "fn %s() { <script src=\"%s/gpu-shader\"></script> }", marker, url);
  dolly_gpu_begin(&g);
  dolly_gpu_shader(&g, 1, shader);
  dolly_gpu_pipeline(&g, 2, 1, "vs", "fs", 0);
  dolly_gpu_draw(&g, 2, 0, 3, 1, 640, 480, 1);
  dolly_gpu_submit(&g);
  int drawn = dolly_gpu_batch(&g) == 0 && dolly_gpu_wait(&g) == 0;
  if (!drawn) perror("gpu: draw");
  dolly_gpu_begin(&g);
  dolly_gpu_shader(&g, 3, broken);
  int refused = dolly_gpu_batch(&g) < 0 || dolly_gpu_wait(&g) < 0;
  dolly_gpu_close(&g);
  printf("gpu: drawn %d, broken shader refused %d\n", drawn, refused);
  return drawn && refused ? 0 : 1;
}

static int audio(void) {
  static dolly_audio a;
  static float pcm[2 * 2048];
  for (int i = 0; i < 2 * 2048; ++i) pcm[i] = (i / 100) % 2 ? 0.05f : -0.05f;
  if (dolly_audio_open(&a) < 0) { perror("audio"); return 2; }
  int written = 0, refused = 0;
  for (int tries = 0; tries < 20 && written < 2; ++tries) {
    if (dolly_audio_write(&a, pcm, 2048) > 0) ++written;
    else { refused = errno; usleep(50000); }
  }
  if (refused) printf("audio: a write refused: %s\n", strerror(refused));
  dolly_audio_status status;
  int read = dolly_audio_get_status(&a, &status);
  dolly_audio_close(&a);
  printf("audio: %d writes, status %d\n", written, read);
  return written ? 0 : 1;
}

static int touch(void) {
  uint64_t lease;
  char markup[32], link[32], script[32];
  snprintf(markup, sizeof markup, "<img src=x>%s", marker);
  snprintf(link, sizeof link, "%s/t", url);
  snprintf(script, sizeof script, "javascript:%s", marker);
  const char *labels[] = {markup, link, script};
  int acquired = dolly_touch_acquire(&lease);
  if (acquired < 0) { printf("touch: acquire %d\n", acquired); return 2; }
  int shown = dolly_touch_buttons(lease, labels, 3);
  usleep(500000);
  dolly_touch_release(lease);
  printf("touch: buttons %d\n", shown);
  return shown == 0 ? 0 : 1;
}

static void *say(void *index) {
  printf("thread %d: %s <img src=\"%s/thread\">\n", (int)(intptr_t)index, marker, url);
  return NULL;
}

static int threads(void) {
  pthread_t thread[8];
  for (intptr_t i = 0; i < 8; ++i) if (pthread_create(&thread[i], NULL, say, (void *)i)) return 1;
  for (int i = 0; i < 8; ++i) pthread_join(thread[i], NULL);
  return 0;
}

static int dso(const char *path) {
  void *library = dlopen(path, RTLD_NOW);
  void (*entry)(const char *, const char *) = library ? (void (*)(const char *, const char *))dlsym(library, "perimeter_library") : NULL;
  if (!entry) { printf("dso: %s\n", dlerror()); return 1; }
  entry(marker, url);
  return 0;
}

__attribute__((noinline)) static unsigned long fold(unsigned long n) {
  if (n == 0) { printf("deep: %s %s/deep\n", marker, url); return 0; }
  unsigned long below = fold(n - 1);
  return below ^ (below >> 3) ^ n;
}

int main(int argc, char **argv) {
  if (argc < 4) return 64;
  marker = argv[2];
  url = argv[3];
  if (!strcmp(argv[1], "gpu")) return gpu();
  if (!strcmp(argv[1], "audio")) return audio();
  if (!strcmp(argv[1], "touch")) return touch();
  if (!strcmp(argv[1], "threads")) return threads();
  if (!strcmp(argv[1], "dso") && argc > 4) return dso(argv[4]);
  if (!strcmp(argv[1], "deep")) { printf("deep: %lu\n", fold(200000)); return 0; }
  return 64;
}
#endif
