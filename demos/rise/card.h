/* The city's picture made on the graphics card (city.wgsl). A process has one lease on the card, and whitney draws the window
 * with this one's; so the picture is made in a second process, `rise -card`, which is asked through pipes. */
#include <dolly/gpu.h>
#include <spawn.h>

typedef struct { float at[4], up[4], how[4]; } shown_house;
typedef struct { float a[4], b[4], ink[4]; } shown_line;
typedef struct { float at[4], ink[4]; } shown_spark;
typedef struct {
  float view[16], mirrored[16], sun_view[16], eye[4], sun[4], light[4], size[4], chosen[4], right[4], up[4], forward[4], over[4], lands[8];
} shown_frame;
enum { MOST_HOUSES = 8192, MOST_LINES = 8192, MOST_SPARKS = 32768, SPARKS_AT_ONCE = 4096, SHADE = 2048, GROUND_LIGHT = 512, STEPS = 6 };
/* A picture is one packet, whatever is in it: gpu@0 takes no packet that ends between a pass and its submit. */
_Static_assert(FILES * sizeof(shown_house) + MOST_LINES * sizeof(shown_line) + SPARKS_AT_ONCE * sizeof(shown_spark) + ROADS * sizeof(road) + 65536 < DOLLY_GPU_PACKET_BYTES && (int)FILES <= (int)MOST_HOUSES, "the largest picture fits");
typedef struct { uint32_t width, height, wide, high, houses, lines, sparks, roads; shown_frame frame; } asked; /* the window's size, the size drawn at; the arrays follow */
typedef struct { int failed; uint64_t surface; float waited, milliseconds; } answered; /* by the clock, and by the card's own where it tells */

/* Objects that stay, then those of a size. */
enum { FRAME = 1, HOUSES, LINES, SPARKS, ROADS_, AFTER, SHADER, SMOOTH, COMPARES, SHADE_T, SHADE_V, POOL_T, POOL_V,
  L_SCENE, L_LIGHT, L_MIRROR, L_POST, L_END, PL_SCENE, PL_LIGHT, PL_MIRROR, PL_POST, PL_END,
  G_SCENE, G_LIGHT,
  P_SHADE, P_POOL, P_WALL_M, P_SKY_M, P_WALL, P_GROUND, P_ROAD, P_WATER, P_SKY, P_LINE, P_SPARK, P_HALVE, P_SPREAD, P_END,
  SIZED = 100, PIXELS = SIZED, SHOWN, MANY_T, MANY_V, DEPTH_T, DEPTH_V, WHOLE_T, WHOLE_V, MIRROR_T, MIRROR_V, MIRROR_D, MIRROR_DV, G_MIRROR, G_END,
  BLOOM_T = 130, BLOOM_V = 140, G_DOWN = 150, G_UP = 160, SIZED_END = 170 };
enum { RGBA16F = 39, DEPTH32 = 6 };

static dolly_gpu gpu;
/* An object's number on the card, by its name here: each new one's is higher than all before. */
static uint64_t made[SIZED_END], last_made;
static uint64_t makes(uint64_t name) { return made[name] = ++last_made; }

static void words(uint32_t *to, int count, const uint32_t *from) { memcpy(to, from, (size_t)count * 4); }
#define WORDS(to, ...) words(to, sizeof((uint32_t[]){__VA_ARGS__}) / 4, (uint32_t[]){__VA_ARGS__})
static void ids(uint32_t *to, uint64_t a, uint64_t b) { memcpy(to, &a, 8), memcpy(to + 2, &b, 8); }

static void texture(uint64_t id, uint32_t width, uint32_t height, uint32_t format, uint32_t usage, uint32_t samples) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_TEXTURE, 48);
  memcpy(to + 2, &(uint64_t){makes(id)}, 8), WORDS(to + 4, width, height, 1, 1, format, usage, 0, samples);
}
static void view(uint64_t id, uint64_t of) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_VIEW, 56);
  ids(to + 2, makes(id), made[of]), to[13] = 0x03020100;
}
static void sampler(uint64_t id, uint32_t compare) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_SAMPLER, 48);
  memcpy(to + 2, &(uint64_t){makes(id)}, 8), WORDS(to + 4, 1, 1, 0, 0, 0, 0, compare, 1);
}
static void writes_at(uint64_t id, uint64_t at, const void *data, uint32_t size) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_WRITE_BUFFER, 32 + size);
  ids(to + 2, id, at), WORDS(to + 6, 32, size), memcpy(to + 8, data, size);
}
/* A layout's entries: binding, who sees it, type, a, b, c. */
static void layout(uint64_t id, int count, const uint32_t (*entries)[6]) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_BIND_GROUP_LAYOUT, 24 + 32 * (size_t)count);
  memcpy(to + 2, &(uint64_t){makes(id)}, 8), to[4] = (uint32_t)count;
  for (int i = 0; i < count; ++i) memcpy(to + 6 + 8 * i, entries[i], 24);
}
static void layouts(uint64_t id, int count, const uint64_t *of) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_PIPELINE_LAYOUT, 24 + 8 * (size_t)count);
  memcpy(to + 2, &(uint64_t){makes(id)}, 8), to[4] = (uint32_t)count;
  for (int i = 0; i < count; ++i) memcpy(to + 6 + 2 * i, &made[of[i]], 8);
}
typedef struct { uint32_t binding, kind; uint64_t of, size; } bound;
static void bind_group(uint64_t id, uint64_t with, int count, const bound *entries) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_BIND_GROUP, 32 + 32 * (size_t)count);
  ids(to + 2, makes(id), made[with]), to[6] = (uint32_t)count;
  for (int i = 0; i < count; ++i) to[8 + 8 * i] = entries[i].binding, to[9 + 8 * i] = entries[i].kind, memcpy(to + 10 + 8 * i, &made[entries[i].of], 8), memcpy(to + 14 + 8 * i, &entries[i].size, 8);
}

enum { OVER = 1, ADDS = 2 };
/* The depth's compare is `greater`: the far has 0. The shadow's is `less`. */
static void pipeline(uint64_t id, uint64_t with, const char *vertex, const char *fragment, uint32_t color, uint32_t depth, uint32_t compare, bool writes, uint32_t samples, int blend) {
  const size_t a = strlen(vertex), b = fragment ? strlen(fragment) : 0, targets = color ? 1 : 0;
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_RENDER_PIPELINE, 160 + 40 * targets + a + b);
  ids(to + 2, makes(id), made[with]), ids(to + 6, made[SHADER], fragment ? made[SHADER] : 0);
  WORDS(to + 10, 0, 0, 0, compare == 2 ? 0 : 0, 0, depth, writes, depth ? compare : 0);
  WORDS(to + 18, 8, 0, 0, 0, 8, 0, 0, 0, 0, 0);
  if (compare == 2) to[28] = 2, ((float *)to)[29] = 1.5f;
  WORDS(to + 31, samples, 0xffffffff, 0, (uint32_t)targets, 0, 0, 0, (uint32_t)a, (uint32_t)b);
  if (targets) WORDS(to + 40, color, 15, blend != 0, 0, 1, blend == OVER ? 7 : 1, 0, 1, blend == OVER ? 7 : 1, 0);
  char *names = (char *)(to + 40 + 10 * targets);
  memcpy(names, vertex, a);
  if (b) memcpy(names + a, fragment, b);
}

static void pass(uint64_t color, uint64_t resolve, uint64_t depth, uint32_t load, float clear_depth, bool keeps_depth) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_BEGIN_VIEW_PASS, 64 + (color ? 40 : 0));
  memcpy(to + 2, &made[depth], 8), to[4] = color ? 1 : 0, to[7] = depth ? 1 : 0, to[8] = depth && !keeps_depth, ((float *)to)[10] = clear_depth;
  if (color) ids(to + 16, made[color], made[resolve]), to[20] = load, to[21] = resolve != 0;
}
static void ends(void) { dolly_gpu_record(&gpu, DOLLY_GPU_END_RENDER_PASS, 8); }
static void use(uint64_t name) { memcpy((char *)dolly_gpu_record(&gpu, DOLLY_GPU_SET_PIPELINE, 16) + 8, &made[name], 8); }
static void group(uint32_t at, uint64_t id) {
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_SET_BIND_GROUP, 24);
  memcpy(to + 2, &made[id], 8), to[4] = at;
}
static void draws(uint32_t vertices, uint32_t instances) {
  if (instances) WORDS((uint32_t *)dolly_gpu_record(&gpu, DOLLY_GPU_DRAW, 24) + 2, vertices, instances, 0, 0);
}
static void release(uint64_t id) { memcpy((char *)dolly_gpu_record(&gpu, DOLLY_GPU_RELEASE, 16) + 8, &made[id], 8); }
static int finish(void) {
  const int sent = dolly_gpu_batch(&gpu), waited = sent < 0 ? sent : dolly_gpu_wait(&gpu);
  const int failed = sent < 0 || waited < 0 ? errno ? errno : EIO : 0;
  dolly_gpu_begin(&gpu);
  return failed;
}

static int card_opens(const char *code) {
  if (dolly_gpu_open(&gpu, 0, 0) < 0) return errno;
  dolly_gpu_begin(&gpu);
  enum { UNIFORM = 64 | 8, STORAGE = 128 | 8 };
  dolly_gpu_buffer(&gpu, makes(FRAME), sizeof(shown_frame), UNIFORM), dolly_gpu_buffer(&gpu, makes(AFTER), 256 * (2 * STEPS), UNIFORM);
  dolly_gpu_buffer(&gpu, makes(HOUSES), MOST_HOUSES * sizeof(shown_house), STORAGE), dolly_gpu_buffer(&gpu, makes(LINES), MOST_LINES * sizeof(shown_line), STORAGE);
  dolly_gpu_buffer(&gpu, makes(SPARKS), MOST_SPARKS * sizeof(shown_spark), STORAGE), dolly_gpu_buffer(&gpu, makes(ROADS_), ROADS * sizeof(road), STORAGE);
  dolly_gpu_shader(&gpu, makes(SHADER), code);
  sampler(SMOOTH, 0), sampler(COMPARES, 4);
  texture(SHADE_T, SHADE, SHADE, DEPTH32, 4 | 16, 0), view(SHADE_V, SHADE_T);
  texture(POOL_T, GROUND_LIGHT, GROUND_LIGHT, RGBA16F, 4 | 16, 0), view(POOL_V, POOL_T);
  enum { V = 1, F = 2, C = 4 };
  layout(L_SCENE, 5, (const uint32_t[][6]){{0, V | F, 1}, {1, V | F, 3}, {2, V, 3}, {3, V, 3}, {4, V | F, 3}});
  layout(L_LIGHT, 4, (const uint32_t[][6]){{0, F, 7, 3, 2}, {1, F, 6}, {2, F, 7, 1, 2}, {3, F, 4}});
  layout(L_MIRROR, 1, (const uint32_t[][6]){{0, F, 7, 1, 2}});
  layout(L_POST, 2, (const uint32_t[][6]){{0, F, 7, 1, 2}, {1, F, 4}});
  layout(L_END, 5, (const uint32_t[][6]){{0, C, 7, 1, 2}, {1, C, 4}, {2, C, 7, 1, 2}, {3, C, 1}, {4, C, 2}});
  layouts(PL_SCENE, 1, (uint64_t[]){L_SCENE}), layouts(PL_LIGHT, 2, (uint64_t[]){L_SCENE, L_LIGHT}), layouts(PL_MIRROR, 3, (uint64_t[]){L_SCENE, L_LIGHT, L_MIRROR});
  layouts(PL_POST, 1, (uint64_t[]){L_POST}), layouts(PL_END, 1, (uint64_t[]){L_END});
  bind_group(G_SCENE, L_SCENE, 5, (bound[]){{0, 0, FRAME, sizeof(shown_frame)}, {1, 0, HOUSES, MOST_HOUSES * sizeof(shown_house)}, {2, 0, LINES, MOST_LINES * sizeof(shown_line)}, {3, 0, SPARKS, MOST_SPARKS * sizeof(shown_spark)}, {4, 0, ROADS_, ROADS * sizeof(road)}});
  bind_group(G_LIGHT, L_LIGHT, 4, (bound[]){{0, 2, SHADE_V}, {1, 1, COMPARES}, {2, 2, POOL_V}, {3, 1, SMOOTH}});
  int failed = finish();
  if (failed) return fprintf(stderr, "rise: the card does not take the shaders: %s\n", strerror(failed)), failed;
  enum { LESS = 2, GREATER = 5, ANY = 7 };
  pipeline(P_SHADE, PL_SCENE, "wall_shades", NULL, 0, DEPTH32, LESS, true, 1, 0);
  pipeline(P_POOL, PL_SCENE, "pool_seen", "pool_lit", RGBA16F, 0, 0, false, 1, ADDS);
  pipeline(P_WALL_M, PL_LIGHT, "wall_mirrored", "wall_lit_mirrored", RGBA16F, DEPTH32, GREATER, true, 1, 0);
  pipeline(P_WALL, PL_LIGHT, "wall_seen", "wall_lit", RGBA16F, DEPTH32, GREATER, true, 4, 0);
  pipeline(P_GROUND, PL_LIGHT, "ground_seen", "ground_lit", RGBA16F, DEPTH32, GREATER, true, 4, 0);
  pipeline(P_ROAD, PL_LIGHT, "road_seen", "road_lit", RGBA16F, DEPTH32, GREATER, true, 4, 0);
  pipeline(P_WATER, PL_MIRROR, "water_seen", "water_lit", RGBA16F, DEPTH32, GREATER, true, 4, 0);
  pipeline(P_SKY, PL_LIGHT, "sky_seen", "sky_lit", RGBA16F, DEPTH32, ANY, false, 4, 0);
  pipeline(P_LINE, PL_SCENE, "line_seen", "line_lit", RGBA16F, DEPTH32, GREATER, false, 4, ADDS);
  pipeline(P_SPARK, PL_SCENE, "spark_seen", "spark_lit", RGBA16F, DEPTH32, GREATER, false, 4, OVER);
  pipeline(P_HALVE, PL_POST, "whole", "halve", RGBA16F, 0, 0, false, 1, 0);
  pipeline(P_SPREAD, PL_POST, "whole", "spread", RGBA16F, 0, 0, false, 1, ADDS);
  uint32_t *to = dolly_gpu_record(&gpu, DOLLY_GPU_CREATE_COMPUTE_PIPELINE, 40 + 6);
  ids(to + 2, makes(P_END), made[PL_END]), memcpy(to + 6, &made[SHADER], 8), to[9] = 6, memcpy(to + 10, "finish", 6);
  failed = finish();
  if (failed) fprintf(stderr, "rise: the card does not take a pipeline: %s\n", strerror(failed));
  return failed;
}

static void card_sizes(uint32_t out_width, uint32_t out_height, uint32_t width, uint32_t height, bool again) {
  static const int all[] = {MANY_T, MANY_V, DEPTH_T, DEPTH_V, WHOLE_T, WHOLE_V, MIRROR_T, MIRROR_V, MIRROR_D, MIRROR_DV, G_MIRROR, G_END};
  if (again) {
    /* The window may still show the last picture: it stays until the size after this. */
    if (made[SHOWN]) release(SHOWN);
    made[SHOWN] = made[PIXELS];
    for (int i = 0; i < 12; ++i) release((uint64_t)all[i]);
    for (int i = 0; i < STEPS; ++i) release((uint64_t)(BLOOM_T + i)), release((uint64_t)(BLOOM_V + i)), release((uint64_t)(G_DOWN + i));
    for (int i = 1; i < STEPS; ++i) release((uint64_t)(G_UP + i));
  }
  dolly_gpu_buffer(&gpu, makes(PIXELS), (uint64_t)out_width * out_height * 4, 128 | 4 | 8);
  texture(MANY_T, width, height, RGBA16F, 16, 4), view(MANY_V, MANY_T), texture(DEPTH_T, width, height, DEPTH32, 16, 4), view(DEPTH_V, DEPTH_T);
  texture(WHOLE_T, width, height, RGBA16F, 4 | 16, 0), view(WHOLE_V, WHOLE_T);
  const uint32_t half = (width + 1) / 2, halfway = (height + 1) / 2;
  texture(MIRROR_T, half, halfway, RGBA16F, 4 | 16, 0), view(MIRROR_V, MIRROR_T), texture(MIRROR_D, half, halfway, DEPTH32, 16, 0), view(MIRROR_DV, MIRROR_D);
  for (uint32_t i = 0; i < STEPS; ++i) {
    const uint32_t w = width >> (i + 1), h = height >> (i + 1);
    texture(BLOOM_T + i, w ? w : 1, h ? h : 1, RGBA16F, 4 | 16, 0), view(BLOOM_V + i, BLOOM_T + i);
  }
  bind_group(G_MIRROR, L_MIRROR, 1, (bound[]){{0, 2, MIRROR_V}});
  for (int i = 0; i < STEPS; ++i) bind_group((uint64_t)(G_DOWN + i), L_POST, 2, (bound[]){{0, 2, i ? (uint64_t)(BLOOM_V + i - 1) : WHOLE_V}, {1, 1, SMOOTH}});
  for (int i = 1; i < STEPS; ++i) bind_group((uint64_t)(G_UP + i), L_POST, 2, (bound[]){{0, 2, (uint64_t)(BLOOM_V + i)}, {1, 1, SMOOTH}});
  bind_group(G_END, L_END, 5, (bound[]){{0, 2, WHOLE_V}, {1, 1, SMOOTH}, {2, 2, BLOOM_V}, {3, 0, AFTER, 16}, {4, 0, PIXELS, (uint64_t)out_width * out_height * 4}});
}

static void card_draws(const asked *ask) {
  enum { WALLS = 6 * 36 };
  pass(0, 0, SHADE_V, 1, 1, true);
  use(P_SHADE), group(0, G_SCENE), draws(WALLS, ask->houses), ends();
  pass(POOL_V, 0, 0, 1, 0, false);
  use(P_POOL), group(0, G_SCENE), draws(6, ask->houses), ends();
  pass(MIRROR_V, 0, MIRROR_DV, 1, 0, false);
  use(P_WALL_M), group(0, G_SCENE), group(1, G_LIGHT), draws(WALLS, ask->houses), ends();
  pass(MANY_V, WHOLE_V, DEPTH_V, 1, 0, false);
  use(P_WALL), group(0, G_SCENE), group(1, G_LIGHT), draws(WALLS, ask->houses);
  use(P_ROAD), draws(6, ask->roads);
  use(P_GROUND), draws(30, ask->frame.lands[6] > 0 ? 2 : 1);
  use(P_WATER), group(2, G_MIRROR), draws(6, 1);
  use(P_SKY), draws(6, 1);
  use(P_LINE), draws(16 * 6, ask->lines);
  use(P_SPARK), draws(6, ask->sparks), ends();
  for (int i = 0; i < STEPS; ++i) pass((uint64_t)(BLOOM_V + i), 0, 0, 1, 0, false), use(P_HALVE), group(0, (uint64_t)(G_DOWN + i)), draws(3 * 2, 1), ends();
  for (int i = STEPS - 1; i > 0; --i) pass((uint64_t)(BLOOM_V + i - 1), 0, 0, 0, 0, false), use(P_SPREAD), group(0, (uint64_t)(G_UP + i)), draws(6, 1), ends();
  dolly_gpu_record(&gpu, DOLLY_GPU_BEGIN_COMPUTE_PASS, 8);
  use(P_END), group(0, G_END);
  WORDS((uint32_t *)dolly_gpu_record(&gpu, DOLLY_GPU_DISPATCH, 24) + 2, (ask->width + 7) / 8, (ask->height + 7) / 8, 1);
  dolly_gpu_record(&gpu, DOLLY_GPU_END_COMPUTE_PASS, 8);
  dolly_gpu_submit(&gpu);
}

static bool all_of(int file, void *bytes, size_t size, bool in) {
  for (size_t done = 0; done < size;) {
    const ssize_t got = in ? read(file, (char *)bytes + done, size - done) : write(file, (char *)bytes + done, size - done);
    if (got <= 0) return false;
    done += (size_t)got;
  }
  return true;
}

/* `rise -card SHADERS`: asked at 0, answers at 1, until the other end closes. */
static int card(const char *shaders) {
  FILE *open = fopen(shaders, "r");
  static char code[1 << 17];
  if (!open) return perror(shaders), 1;
  code[fread(code, 1, sizeof(code) - 1, open)] = 0;
  fclose(open);
  int failed = card_opens(code);
  if (!all_of(1, &failed, sizeof(failed), false)) return 1; /* first, whether it takes the shaders */
  static shown_house houses[MOST_HOUSES];
  static shown_line lines[MOST_LINES];
  static shown_spark sparks[MOST_SPARKS];
  static road roads[ROADS];
  uint32_t width = 0, height = 0, wide = 0;
  for (asked ask; all_of(0, &ask, sizeof(ask), true);) {
    if (!all_of(0, houses, ask.houses * sizeof(*houses), true) || !all_of(0, lines, ask.lines * sizeof(*lines), true) || !all_of(0, sparks, ask.sparks * sizeof(*sparks), true) || !all_of(0, roads, ask.roads * sizeof(*roads), true)) break;
    errno = 0;
    const double began = clock_now();
    if (!failed) {
      if (ask.width != width || ask.height != height || ask.wide != wide) card_sizes(ask.width, ask.height, ask.wide, ask.high, width > 0), width = ask.width, height = ask.height, wide = ask.wide;
      dolly_gpu_write(&gpu, made[FRAME], &ask.frame, sizeof(ask.frame));
      dolly_gpu_write(&gpu, made[AFTER], (float[]){(float)width, (float)height, ask.frame.eye[3], ask.frame.chosen[3]}, 16);
      dolly_gpu_write(&gpu, made[HOUSES], houses, ask.houses * sizeof(*houses));
      if (ask.lines) dolly_gpu_write(&gpu, made[LINES], lines, ask.lines * sizeof(*lines));
      for (uint32_t i = 0; i < ask.sparks; i += SPARKS_AT_ONCE) { /* a packet for each, when they are many */
        const uint32_t many = ask.sparks - i < SPARKS_AT_ONCE ? ask.sparks - i : SPARKS_AT_ONCE;
        if (i) dolly_gpu_batch(&gpu), dolly_gpu_begin(&gpu);
        writes_at(made[SPARKS], i * sizeof(*sparks), sparks + i, many * sizeof(*sparks));
      }
      if (ask.roads) dolly_gpu_write(&gpu, made[ROADS_], roads, ask.roads * sizeof(*roads));
      card_draws(&ask);
      /* The window's own draws follow in the same queue, so nothing waits for these; now and then for what went wrong. */
      static int frames;
      if (frames++ % 64 < 2) failed = finish();
      else failed = dolly_gpu_batch(&gpu) < 0 ? errno : 0, dolly_gpu_begin(&gpu);
      if (failed) fprintf(stderr, "rise: the card does not draw: %s\n", strerror(failed));
    }
    answered answer = {failed, gpu.scope << 32 | made[PIXELS], (float)((clock_now() - began) * 1000), 0};
    double taken = 0;
    if (!failed && dolly_gpu_info(&gpu) >= 0) memcpy(&taken, gpu.reply + 24, 8);
    dolly_gpu_begin(&gpu);
    answer.milliseconds = taken > 0 ? (float)taken : answer.waited;
    if (!all_of(1, &answer, sizeof(answer), false)) break;
  }
  return dolly_gpu_close(&gpu), 0;
}

/* The process that draws. ready: it has taken the shaders; asked: an answer is still to come; of which size the last picture was. */
static struct { int in, out; bool ready, asked; uint32_t size[3]; } the_card = {.in = -1, .out = -1};
static const char *own_name;

static bool card_starts(const char *shaders) {
  int to[2], from[2];
  if (pipe2(to, O_CLOEXEC) < 0 || pipe2(from, O_CLOEXEC) < 0) return false;
  posix_spawn_file_actions_t actions;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_adddup2(&actions, to[0], 0), posix_spawn_file_actions_adddup2(&actions, from[1], 1);
  pid_t child;
  const int failed = posix_spawnp(&child, own_name, &actions, NULL, (char *[]){(char *)own_name, "-card", (char *)shaders, NULL}, environ);
  posix_spawn_file_actions_destroy(&actions);
  close(to[0]), close(from[1]), the_card.out = to[1], the_card.in = from[0], the_card.ready = the_card.asked = false;
  return !failed;
}
