// The graphics card for a bench's program: storage buffers, one WGSL shader, dispatches, and a buffer read back (gpu@0).
// Where the browser has no adapter open() is false and the program works on the processors instead.
#pragma once
#include "bench.hpp"
#ifdef __wasm__
#include <dolly/gpu.h>
#include <memory>
namespace bench {
class Compute {
  std::unique_ptr<dolly_gpu> gpu; // over a megabyte: its packet
  std::vector<uint64_t> buffers, sizes; // binding 0 on; ids 1 on
  uint64_t next = 100, group = 0;
  bool failed = false;
  template <class T> static void put(void *record, size_t at, T value) { memcpy((char *)record + at, &value, sizeof value); }
  void send() { if (dolly_gpu_batch(gpu.get()) < 0) failed = true; dolly_gpu_begin(gpu.get()); }
  void drop(uint64_t id) { if (id) put(dolly_gpu_record(gpu.get(), DOLLY_GPU_RELEASE, 16), 8, id); }
  void dispatch(uint32_t x, uint32_t y) {
    if (!group) dolly_gpu_group(gpu.get(), group = next++, 2, (unsigned)buffers.size(), buffers.data(), sizes.data());
    void *record = dolly_gpu_record(gpu.get(), DOLLY_GPU_COMPUTE, 40);
    put(record, 8, (uint64_t)2), put(record, 16, group), put(record, 24, x), put(record, 28, y), put(record, 32, 1u);
  }
public:
  bool well() const { return gpu && !failed; }
  bool open(const char *shader, int bindings) {
    gpu.reset(new dolly_gpu);
    if (dolly_gpu_open(gpu.get(), 0, 0) < 0) return gpu.reset(), false;
    buffers.assign((size_t)bindings, 0), sizes.assign((size_t)bindings, 0);
    dolly_gpu_begin(gpu.get()), dolly_gpu_shader(gpu.get(), 1, shader), dolly_gpu_compute_pipeline(gpu.get(), 2, 1, "main"), send();
    if (!failed && dolly_gpu_wait(gpu.get()) < 0) failed = true;
    if (failed) fprintf(stderr, "gpu: %.300s\n", (const char *)gpu->reply);
    return dolly_gpu_begin(gpu.get()), !failed;
  }
  void close() { if (gpu) dolly_gpu_close(gpu.get()), gpu.reset(); }
  // The binding's buffer at least that large; what it held is gone when it grows.
  void room(int binding, size_t bytes) {
    if (sizes[(size_t)binding] >= bytes) return;
    drop(group), group = 0, drop(buffers[(size_t)binding]);
    dolly_gpu_buffer(gpu.get(), buffers[(size_t)binding] = next++, sizes[(size_t)binding] = (bytes + 255) / 256 * 256, 128 | 8 | 4);
  }
  void write(int binding, const void *data, size_t bytes, size_t from = 0) {
    room(binding, from + bytes);
    for (size_t at = 0, n; at < bytes; at += n) {
      n = std::min<size_t>(bytes - at, 900000);
      if (n + 4096 > sizeof gpu->packet - gpu->length) send();
      void *record = dolly_gpu_record(gpu.get(), DOLLY_GPU_WRITE_BUFFER, 32 + (n + 3) / 4 * 4);
      put(record, 8, buffers[(size_t)binding]), put(record, 16, (uint64_t)(from + at)), put(record, 24, 32u), put(record, 28, (uint32_t)((n + 3) / 4 * 4)), memcpy((char *)record + 32, (const char *)data + at, n);
    }
  }
  // Another program's name for the binding's buffer: a window's surface.
  uint64_t handle(int binding) const { return gpu->scope << 32 | buffers[(size_t)binding]; }
  // Runs the shader over x by y groups, not waiting for it.
  bool start(uint32_t x, uint32_t y) { if (!well()) return false; dispatch(x, y), dolly_gpu_submit(gpu.get()), send(); return !failed; }
  // Runs the shader over x by y groups; the binding's first bytes come back.
  bool run(uint32_t x, uint32_t y, int binding, void *into, size_t bytes) {
    static size_t mapped = 0; static uint64_t reader = 0;
    if (!well()) return false;
    if (mapped < bytes) drop(reader), dolly_gpu_buffer(gpu.get(), reader = next++, mapped = (bytes + 255) / 256 * 256, 1 | 8);
    dispatch(x, y);
    dolly_gpu_copy(gpu.get(), buffers[(size_t)binding], reader, bytes), dolly_gpu_submit(gpu.get());
    dolly_gpu_map(gpu.get(), reader, bytes), send();
    for (size_t at = 0, n; !failed && at < bytes; at += n) {
      n = std::min<size_t>(bytes - at, DOLLY_GPU_REPLY_BYTES);
      if (dolly_gpu_read(gpu.get(), reader, at, n) < 0) failed = true; else memcpy((char *)into + at, gpu->reply, n);
    }
    dolly_gpu_begin(gpu.get()), put(dolly_gpu_record(gpu.get(), DOLLY_GPU_UNMAP, 16), 8, reader);
    return !failed;
  }
};
}
#else
namespace bench {
struct Compute {
  bool well() const { return false; }
  bool open(const char *, int) { return false; }
  void close() {}
  void room(int, size_t) {}
  void write(int, const void *, size_t, size_t = 0) {}
  uint64_t handle(int) const { return 0; }
  bool start(uint32_t, uint32_t) { return false; }
  bool run(uint32_t, uint32_t, int, void *, size_t) { return false; }
};
}
#endif
