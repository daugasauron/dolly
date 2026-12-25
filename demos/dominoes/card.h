// card.h: gpu@0's records as short words: buffers, textures, passes. An object is a number.
#pragma once
#include <dolly/gpu.h>

#include <cerrno>
#include <cstring>
#include <fstream>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>

enum : uint32_t { MapRead = 1, CopyTo = 8, Storage = 128, CopyFrom = 1, Sampled = 4, Target = 16 };
enum : uint32_t { Surface = 0, Rgba8 = 1, Depth = 6, Half1 = 15, Hdr = 39 };
struct Layout { std::string kinds; uint64_t id = 0, pipeline = 0; };   // a letter a binding: r words, w written words, t picture, d depth, s sampler
struct Drawing { const Layout *layout; const char *vertex, *fragment; uint32_t format = Hdr; int compare = 5; uint32_t samples = 1; bool adds = false; int cull = 0; };

class Card {
 public:
  dolly_gpu client;
  void open(uint32_t width, uint32_t height, const std::string &shaders) {
    if (dolly_gpu_open(&client, width, height) < 0) failed("WebGPU");
    dolly_gpu_begin(&client);
    std::ifstream in(shaders);
    if (!in) failed(shaders);
    std::string line, name;
    while (std::getline(in, line)) if (line.starts_with("//# ")) name = line.substr(4); else parts[name] += line + "\n";
  }
  // A full packet goes out wherever it fills. With passes recorded and not yet submitted, the next one goes on with them.
  void send(bool wait = false) {
    if ((passes ? dolly_gpu_continue(&client) : dolly_gpu_batch(&client)) < 0) failed("the graphics card");
    if (wait && dolly_gpu_wait(&client) < 0) failed("the graphics card");
    dolly_gpu_begin(&client);
  }
  void submit() { room(8), dolly_gpu_submit(&client), passes = false; }
  uint64_t buffer(uint64_t size, uint32_t usage = Storage) { room(32), dolly_gpu_buffer(&client, ++ids, size, usage | CopyTo); return ids; }
  void write(uint64_t to, const void *data, size_t size, uint64_t offset = 0) {
    for (size_t done = 0; done < size;) {
      const size_t part = std::min<size_t>(size - done, 1 << 19);
      char *r = named(DOLLY_GPU_WRITE_BUFFER, 32 + part, to);
      put(r, 16, offset + done), put32(r, 24, 32), put32(r, 28, part), memcpy(r + 32, static_cast<const char *>(data) + done, part), done += part;
    }
  }
  uint64_t texture(uint32_t w, uint32_t h, uint32_t format, uint32_t usage, uint32_t samples = 1) {   // its view is the next number
    const uint64_t id = ++ids;
    char *r = named(DOLLY_GPU_CREATE_TEXTURE, 48, id);
    put32(r, 16, w), put32(r, 20, h), put32(r, 24, 1), put32(r, 28, 1), put32(r, 32, format), put32(r, 36, usage), put32(r, 44, samples);
    char *v = named(DOLLY_GPU_CREATE_VIEW, 56, ++ids);
    put(v, 16, id), put32(v, 52, 0x03020100);
    return id;
  }
  void drop(uint64_t &texture) { if (texture) named(DOLLY_GPU_RELEASE, 16, texture + 1), named(DOLLY_GPU_RELEASE, 16, texture); texture = 0; }
  void drop_group(uint64_t &group) { if (group) named(DOLLY_GPU_RELEASE, 16, group); group = 0; }
  uint64_t sampler() {
    char *r = named(DOLLY_GPU_CREATE_SAMPLER, 48, ++ids);
    put32(r, 16, 1), put32(r, 20, 1), put32(r, 44, 1);
    return ids;
  }
  Layout layout(const std::string &kinds) {
    Layout l{kinds};
    char *r = named(DOLLY_GPU_CREATE_BIND_GROUP_LAYOUT, 24 + 32 * kinds.size(), l.id = ++ids);
    put32(r, 16, kinds.size());
    for (size_t i = 0; i < kinds.size(); i++) {
      const size_t e = 24 + 32 * i;
      const char k = kinds[i];
      put32(r, e, i), put32(r, e + 4, 3), put32(r, e + 8, k == 'r' ? 3 : k == 's' ? 4 : 7);
      if (k == 't' || k == 'd') put32(r, e + 12, k == 't' ? 1 : 2), put32(r, e + 16, 2);
    }
    char *p = named(DOLLY_GPU_CREATE_PIPELINE_LAYOUT, 32, l.pipeline = ++ids);
    put32(p, 16, 1), put(p, 24, l.id);
    return l;
  }
  uint64_t group(const Layout &l, const std::vector<std::pair<uint64_t, uint64_t>> &objects) {   // with a buffer's size
    char *r = named(DOLLY_GPU_CREATE_BIND_GROUP, 32 + 32 * objects.size(), ++ids);
    put(r, 16, l.id), put32(r, 24, objects.size());
    for (size_t i = 0; i < objects.size(); i++) {
      const size_t e = 32 + 32 * i;
      const char k = l.kinds[i];
      const bool picture = k == 't' || k == 'd';
      put32(r, e, i), put32(r, e + 4, picture ? 2 : k == 's' ? 1 : 0), put(r, e + 8, objects[i].first + picture), put(r, e + 24, k == 'r' ? objects[i].second : 0);
    }
    return ids;
  }
  uint64_t shader(const std::string &names) {
    std::string code;
    for (size_t at = 0; at < names.size();) { const size_t to = std::min(names.find(' ', at), names.size()); code += parts.at(names.substr(at, to - at)), at = to + 1; }
    room(32 + code.size()), dolly_gpu_shader(&client, ++ids, code.c_str());
    const uint64_t made = ids;
    if (getenv("CAREFUL")) try { send(true); } catch (const std::exception &) { failed("shader " + names); }
    return made;
  }
  // Depth runs from 1 at the eye to 0. Compare as the ABI's: 5 nearer, 8 always, 0 no depth. One that adds leaves the depth as it is.
  uint64_t pipeline(uint64_t module, const Drawing &d) {
    const size_t v = strlen(d.vertex), f = d.fragment ? strlen(d.fragment) : 0, targets = f ? 40 : 0, names = (v + f + 7) & ~size_t(7);
    char *p = named(DOLLY_GPU_CREATE_RENDER_PIPELINE, 160 + targets + names, ++ids);
    put(p, 16, d.layout->pipeline), put(p, 24, module), put(p, 32, f ? module : 0), put32(p, 52, d.cull);
    if (d.compare) put32(p, 60, Depth), put32(p, 64, d.compare == 5 && !d.adds), put32(p, 68, d.compare);
    for (int face = 0; face < 2; face++) put32(p, 72 + face * 16, 8);
    put32(p, 124, d.samples), put32(p, 128, ~0u), put32(p, 136, f != 0), put32(p, 152, v), put32(p, 156, f);
    if (f) put32(p, 160, d.format), put32(p, 164, 15);
    if (d.adds) put32(p, 168, 1), put32(p, 176, 1), put32(p, 180, 1), put32(p, 188, 0), put32(p, 192, 1);
    memcpy(p + 160 + targets, d.vertex, v);
    if (f) memcpy(p + 160 + targets + v, d.fragment, f);
    const uint64_t made = ids;
    if (getenv("CAREFUL")) try { send(true); } catch (const std::exception &) { failed(std::string("pipeline ") + d.vertex); }
    return made;
  }
  // Textures, not views; RESOLVED takes what four samples come to.
  void begin(uint64_t depth, uint64_t colour, uint64_t resolved = 0, bool surface = false, uint32_t width = 0, uint32_t height = 0) {
    const bool coloured = colour || surface;
    passes = true;
    char *r = record(DOLLY_GPU_BEGIN_VIEW_PASS, 64 + 40 * coloured);
    put(r, 8, depth ? depth + 1 : 0), put32(r, 16, coloured), put32(r, 28, 1), put32(r, 32, colour && depth ? 1 : 0);
    if (surface) put32(r, 20, width), put32(r, 24, height);
    if (coloured) put(r, 64, colour ? colour + 1 : 0), put(r, 72, resolved ? resolved + 1 : 0), put32(r, 80, 1), put32(r, 84, resolved ? 1 : 0);
  }
  void draw(uint64_t pipeline, uint64_t group, uint32_t vertices, uint32_t count = 1, uint32_t first = 0) {
    if (!count || !pipeline) return;                       // none yet: it comes with a later picture
    named(DOLLY_GPU_SET_PIPELINE, 16, pipeline), named(DOLLY_GPU_SET_BIND_GROUP, 24, group);
    char *r = record(DOLLY_GPU_DRAW, 24);
    put32(r, 8, vertices), put32(r, 12, count), put32(r, 20, first);
  }
  void end() { record(DOLLY_GPU_END_RENDER_PASS, 8); }
  void room(size_t bytes, uint32_t records = 1) { if (client.count + records > 250 || client.length + bytes + 64 > sizeof client.packet) send(); }
  [[noreturn]] static void failed(const std::string &what) { throw std::runtime_error(what + ": " + strerror(errno)); }
  uint64_t ids = 0;
  static void put(char *r, size_t at, uint64_t v) { memcpy(r + at, &v, 8); }
  static void put32(char *r, size_t at, uint64_t v) { const uint32_t n = uint32_t(v); memcpy(r + at, &n, 4); }
  char *record(uint32_t opcode, size_t bytes) { room(bytes); return static_cast<char *>(dolly_gpu_record(&client, opcode, bytes)); }
  char *named(uint32_t opcode, size_t bytes, uint64_t object) { char *r = record(opcode, bytes); put(r, 8, object); return r; }

 private:
  bool passes = false;
  std::map<std::string, std::string> parts;                // the shader file's
};
