// Several shaders on the graphics card, one after the other in a frame (gpu@0). Outside Dolly the same calls are written to
// a file, which test/tape.mjs plays on a card.
#pragma once
#include <cerrno>
#include <cstring>
#include <map>
#include "bench.hpp"
#ifdef __wasm__
#include <dolly/gpu.h>
#include <memory>
#endif
namespace globe {
using namespace bench;
class Card {
  std::map<uint64_t, size_t> sizes; bool failed = false;
#ifdef __wasm__
  std::map<uint64_t, uint64_t> real; uint64_t next = 1; // a name of ours and the card's, which only ever grows
  std::unique_ptr<dolly_gpu> gpu; // over a megabyte: its packet
  template <class T> static void put(void *record, size_t at, T value) { memcpy((char *)record + at, &value, sizeof value); }
  void send() { if (dolly_gpu_batch(gpu.get()) < 0 && !failed) failed = true, why = "a batch was refused: " + std::string(strerror(errno)); dolly_gpu_begin(gpu.get()); }
  void space(size_t bytes) { if (bytes + 4096 > sizeof gpu->packet - gpu->length || gpu->count > 200) send(); }
public:
  std::string why; // it does not work
  bool open() { gpu.reset(new dolly_gpu); if (dolly_gpu_open(gpu.get(), 0, 0) < 0) return why = "no graphics card for WebGPU", gpu.reset(), false; return dolly_gpu_begin(gpu.get()), true; }
  bool well() const { return gpu && !failed; }
  void pipeline(uint64_t id, const std::string &shader) { space(shader.size()); const uint64_t code = next++; dolly_gpu_shader(gpu.get(), code, shader.c_str()), dolly_gpu_compute_pipeline(gpu.get(), real[id] = next++, code, "main"); }
  bool ready() { send(); if (!failed && dolly_gpu_wait(gpu.get()) < 0) failed = true; if (failed) why = std::string((const char *)gpu->reply, strnlen((const char *)gpu->reply, 300)); dolly_gpu_begin(gpu.get()); return !failed; }
  void drop(uint64_t id) { if (real.count(id)) space(0), put(dolly_gpu_record(gpu.get(), DOLLY_GPU_RELEASE, 16), 8, real[id]), real.erase(id), sizes.erase(id); }
  void buffer(uint64_t id, size_t bytes) { drop(id), space(0), dolly_gpu_buffer(gpu.get(), real[id] = next++, sizes[id] = (bytes + 255) / 256 * 256, 128 | 8 | 4); }
  void write(uint64_t id, const void *data, size_t bytes, size_t from = 0) { for (size_t at = 0, n; at < bytes; at += n) { n = std::min<size_t>(bytes - at, 900000), space(n); void *record = dolly_gpu_record(gpu.get(), DOLLY_GPU_WRITE_BUFFER, 32 + (n + 3) / 4 * 4); put(record, 8, real[id]), put(record, 16, (uint64_t)(from + at)), put(record, 24, 32u), put(record, 28, (uint32_t)((n + 3) / 4 * 4)), memcpy((char *)record + 32, (const char *)data + at, n); } }
  void group(uint64_t id, uint64_t pipeline, const std::vector<uint64_t> &with) { drop(id); std::vector<uint64_t> which, big; for (uint64_t b : with) which.push_back(real[b]), big.push_back(sizes[b]); space(0), dolly_gpu_group(gpu.get(), real[id] = next++, real[pipeline], (unsigned)with.size(), which.data(), big.data()); }
  void run(uint64_t pipeline, uint64_t group, int x, int y) { void *record = dolly_gpu_record(gpu.get(), DOLLY_GPU_COMPUTE, 40); put(record, 8, real[pipeline]), put(record, 16, real[group]), put(record, 24, (uint32_t)x), put(record, 28, (uint32_t)y), put(record, 32, 1u); }
  // A buffer's first bytes back, after all that was asked for before: the program waits for the card.
  size_t mapped = 0; uint64_t reader = 0;
  bool read(uint64_t id, void *into, size_t bytes) {
    if (mapped < bytes) { if (reader) put(dolly_gpu_record(gpu.get(), DOLLY_GPU_RELEASE, 16), 8, reader); dolly_gpu_buffer(gpu.get(), reader = next++, mapped = (bytes + 255) / 256 * 256, 1 | 8); }
    dolly_gpu_copy(gpu.get(), real[id], reader, bytes), dolly_gpu_submit(gpu.get()), dolly_gpu_map(gpu.get(), reader, bytes), send();
    for (size_t at = 0, n; !failed && at < bytes; at += n) { n = std::min<size_t>(bytes - at, DOLLY_GPU_REPLY_BYTES); if (dolly_gpu_read(gpu.get(), reader, at, n) < 0) failed = true, why = "the film did not come back"; else memcpy((char *)into + at, gpu->reply, n); }
    dolly_gpu_begin(gpu.get()), put(dolly_gpu_record(gpu.get(), DOLLY_GPU_UNMAP, 16), 8, reader); return !failed;
  }
  bool done(uint64_t) { dolly_gpu_submit(gpu.get()), send(); return !failed; }
  uint64_t handle(uint64_t id) const { return gpu->scope << 32 | real.at(id); }
#else
  FILE *tape = nullptr;
  void say(uint32_t what, std::initializer_list<uint64_t> numbers, const void *data = nullptr, size_t bytes = 0) { const uint32_t head[4] = {what, (uint32_t)numbers.size(), (uint32_t)bytes, 0}; fwrite(head, 4, 4, tape); for (uint64_t n : numbers) { const uint32_t v = (uint32_t)n; fwrite(&v, 4, 1, tape); } if (bytes) { fwrite(data, 1, bytes, tape); fwrite("\0\0\0", 1, (4 - bytes % 4) % 4, tape); } }
public:
  std::string why;
  bool open() { const char *to = getenv("TAPE"); return to && (tape = fopen(to, "wb")); }
  bool well() const { return tape && !failed; }
  void pipeline(uint64_t id, const std::string &shader) { say(1, {id}, shader.data(), shader.size()); }
  bool ready() { return true; }
  void buffer(uint64_t id, size_t bytes) { sizes[id] = (bytes + 255) / 256 * 256, say(2, {id, sizes[id]}); }
  void drop(uint64_t id) { sizes.erase(id); }
  void write(uint64_t id, const void *data, size_t bytes, size_t from = 0) { say(3, {id, from}, data, bytes); }
  void group(uint64_t id, uint64_t pipeline, const std::vector<uint64_t> &with) { std::vector<uint32_t> list(with.begin(), with.end()); say(4, {id, pipeline}, list.data(), list.size() * 4); }
  void run(uint64_t pipeline, uint64_t group, int x, int y) { say(5, {pipeline, group, (uint64_t)x, (uint64_t)y}); }
  bool read(uint64_t, void *into, size_t bytes) { memset(into, 0, bytes); return true; }
  bool done(uint64_t shown) { say(6, {shown}); fflush(tape); return true; }
  void shot(const std::string &name, int w, int h) { if (tape) say(7, {(uint64_t)w, (uint64_t)h}, name.data(), name.size()); }
  uint64_t handle(uint64_t id) const { return id; }
#endif
  std::pair<double, double> held() const { double all = 0, most = 0; for (auto &[id, size] : sizes) all += (double)size / 1e6, most = std::max(most, (double)size / 1e6); return {all, most}; } // megabytes, and the largest buffer's
  bool has(uint64_t id) const { return sizes.count(id) > 0; }
};
} // namespace globe
