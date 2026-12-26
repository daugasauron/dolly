/* gpu@0's records, as short words. Its user has die() and now(). */
#pragma once
enum { MAP_READ = 1, COPY_TARGET = 8, STORAGE = 128, SAMPLED = 4, TARGET = 16, RGBA8 = 1, DEPTH = 6, HDR = 39 };
/* The device's records (dolly-gpu-0.wat). */
static dolly_gpu g;
static uint64_t last;
static uint64_t fresh(void) { return ++last; }
static void check(int status, const char *what) { if (status < 0) die(what); }
static double handed; /* Seconds until the device had taken what was sent. */
static double sent; static unsigned batches; /* Bytes, and in how many calls. */
static void send(void) { const double t = now(); sent += g.length, batches++, check(dolly_gpu_batch(&g), "gpu"), handed += now() - t; dolly_gpu_begin(&g); }
static void u32(void *r, size_t at, uint32_t v) { memcpy((char *)r + at, &v, 4); }
static void u64(void *r, size_t at, uint64_t v) { memcpy((char *)r + at, &v, 8); }
static void *named(uint32_t opcode, size_t bytes, uint64_t object) { void *r = dolly_gpu_record(&g, opcode, bytes); u64(r, 8, object); return r; }
static uint64_t buffer(uint64_t size, uint32_t usage) { dolly_gpu_buffer(&g, fresh(), size, usage | COPY_TARGET); return last; }
static void upload(uint64_t to, uint64_t at, const void *bytes, size_t size) {
  for (size_t done = 0; done < size;) {
    const uint32_t part = size - done < (1 << 19) ? (uint32_t)(size - done) : 1 << 19;
    if (g.length + part + 4096 > sizeof g.packet) send();
    void *r = named(DOLLY_GPU_WRITE_BUFFER, 32 + part, to);
    u64(r, 16, at + done), u32(r, 24, 32), u32(r, 28, part), memcpy((char *)r + 32, (const char *)bytes + done, part);
    done += part;
  }
}
static uint64_t texture(unsigned w, unsigned h, uint32_t format, uint32_t usage, unsigned samples) {
  const uint64_t id = fresh();
  void *r = named(DOLLY_GPU_CREATE_TEXTURE, 48, id);
  u32(r, 16, w), u32(r, 20, h), u32(r, 24, 1), u32(r, 28, 1), u32(r, 32, format), u32(r, 36, usage), u32(r, 44, samples);
  void *v = named(DOLLY_GPU_CREATE_VIEW, 56, fresh());
  u64(v, 16, id), u32(v, 52, 0x03020100);
  return id; /* Its view is the next number. */
}
/* A layout's bindings: "BINDING KIND", kind r read-only words, w written, t a picture. */
typedef struct { unsigned count, binding[10]; char kind[10]; uint64_t id, pipeline; } layout;
static layout make_layout(const char *kinds, unsigned visible) {
  layout l = {0};
  for (; *kinds; kinds += 2) l.binding[l.count] = kinds[0] - '0', l.kind[l.count++] = kinds[1];
  void *r = named(DOLLY_GPU_CREATE_BIND_GROUP_LAYOUT, 24 + 32 * l.count, l.id = fresh());
  u32(r, 16, l.count);
  for (unsigned i = 0; i < l.count; i++) {
    const size_t e = 24 + 32 * i; const int picture = l.kind[i] == 't';
    u32(r, e, l.binding[i]), u32(r, e + 4, visible), u32(r, e + 8, picture ? 7 : l.kind[i] == 'w' ? 2 : 3);
    if (picture) u32(r, e + 12, 2), u32(r, e + 16, 2);
  }
  void *p = named(DOLLY_GPU_CREATE_PIPELINE_LAYOUT, 32, l.pipeline = fresh());
  u32(p, 16, 1), u64(p, 24, l.id);
  return l;
}
/* OBJECTS are buffers, or the textures whose views stand after them. */
static uint64_t bind(const layout *l, const uint64_t *objects, const uint64_t *sizes) {
  void *r = named(DOLLY_GPU_CREATE_BIND_GROUP, 32 + 32 * l->count, fresh());
  u64(r, 16, l->id), u32(r, 24, l->count);
  for (unsigned i = 0; i < l->count; i++) {
    const size_t e = 32 + 32 * i; const int picture = l->kind[i] == 't';
    u32(r, e, l->binding[i]), u32(r, e + 4, picture ? 2 : 0), u64(r, e + 8, objects[i] + picture), u64(r, e + 24, picture ? 0 : sizes[i]);
  }
  return last;
}
#ifndef WORLD
#define WORLD "world.wgsl"
#endif
static const char world_code[] = {
#embed WORLD
};
static uint64_t shader(const char *own, size_t size) {
  char *code = malloc(sizeof world_code + size + 1);
  memcpy(code, world_code, sizeof world_code), memcpy(code + sizeof world_code, own, size), code[sizeof world_code + size] = 0;
  dolly_gpu_shader(&g, fresh(), code), free(code);
  return last;
}
static size_t eight(size_t n) { return (n + 7) & ~(size_t)7; }
static uint64_t compute(const layout *l, uint64_t module, const char *entry) {
  const size_t name = strlen(entry);
  void *r = named(DOLLY_GPU_CREATE_COMPUTE_PIPELINE, 40 + eight(name), fresh());
  u64(r, 16, l->pipeline), u64(r, 24, module), u32(r, 36, (uint32_t)name), memcpy((char *)r + 40, entry, name);
  return last;
}
/* Without FRAGMENT only depth is drawn. COMPARE as the ABI's: 5 nearer (depth runs from 1 to 0), 8 always. */
static int see_through; /* The next pipelines add their light to what is behind, times their alpha, and leave its depth. */
static uint64_t render(const layout *l, uint64_t module, const char *vertex, const char *fragment, uint32_t format, int compare, int cull, unsigned samples) {
  const size_t v = strlen(vertex), f = fragment ? strlen(fragment) : 0, targets = f ? 40 : 0;
  void *p = named(DOLLY_GPU_CREATE_RENDER_PIPELINE, 160 + targets + eight(v + f), fresh());
  u64(p, 16, l->pipeline), u64(p, 24, module), u64(p, 32, f ? module : 0), u32(p, 52, cull ? 2 : 0);
  if (compare) u32(p, 60, DEPTH), u32(p, 64, compare == 5 && !see_through), u32(p, 68, compare);
  for (int face = 0; face < 2; face++) u32(p, 72 + face * 16, 8);
  u32(p, 124, samples), u32(p, 128, ~0u), u32(p, 136, !!f), u32(p, 152, (uint32_t)v), u32(p, 156, (uint32_t)f);
  if (f) u32(p, 160, format), u32(p, 164, 15);
  if (f && see_through) u32(p, 164, 7), u32(p, 168, 1), u32(p, 176, 1), u32(p, 180, 6), u32(p, 188, 1), u32(p, 192, 0);
  memcpy((char *)p + 160 + targets, vertex, v);
  if (f) memcpy((char *)p + 160 + targets + v, fragment, f);
  return last;
}
static void dispatch(uint64_t pipeline, uint64_t group, unsigned x, unsigned y, unsigned z) {
  named(DOLLY_GPU_SET_PIPELINE, 16, pipeline), named(DOLLY_GPU_SET_BIND_GROUP, 24, group);
  void *r = dolly_gpu_record(&g, DOLLY_GPU_DISPATCH, 24);
  u32(r, 8, x), u32(r, 12, y), u32(r, 16, z);
}
static void draw(uint64_t pipeline, uint64_t group, unsigned vertices, unsigned count) {
  if (!count) return;
  named(DOLLY_GPU_SET_PIPELINE, 16, pipeline), named(DOLLY_GPU_SET_BIND_GROUP, 24, group);
  /* One draw holds four million corners at most (host/gpu/worker.mjs). */
  for (unsigned first = 0, most = (4u << 20) / vertices; first < count; first += most) {
    void *r = dolly_gpu_record(&g, DOLLY_GPU_DRAW, 24);
    u32(r, 8, vertices), u32(r, 12, count - first < most ? count - first : most), u32(r, 20, first);
  }
}
static int depth_known; /* Set: the pass goes on from the depth of the one before. */
static void begin_pass(uint64_t depth, uint64_t colour, uint64_t resolved, int surface, unsigned width, unsigned height) {
  const int coloured = colour || surface;
  void *r = dolly_gpu_record(&g, DOLLY_GPU_BEGIN_VIEW_PASS, 64 + 40 * coloured);
  u64(r, 8, depth ? depth + 1 : 0), u32(r, 16, coloured), u32(r, 28, !depth_known), u32(r, 32, colour && depth ? 1 : 0);
  if (surface) u32(r, 20, width), u32(r, 24, height);
  if (coloured) u64(r, 64, colour ? colour + 1 : 0), u64(r, 72, resolved ? resolved + 1 : 0), u32(r, 80, 1), u32(r, 84, resolved ? 1 : 0);
}
static void end_pass(void) { dolly_gpu_record(&g, DOLLY_GPU_END_RENDER_PASS, 8); }

