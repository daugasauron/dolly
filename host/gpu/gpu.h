#pragma once
#include <dolly/gpu-abi.h>
#include <stddef.h>
#include <stdint.h>

/* Experimental client of dolly-gpu-0.wat; not the WebGPU C API.
 * Test FEATURE_LARGE_BATCH before recording more than 256 commands. */
typedef struct {
  uint64_t scope;
  uint64_t sequence;
  uint32_t count;
  size_t length;
  unsigned char packet[DOLLY_GPU_PACKET_BYTES];
  unsigned char reply[DOLLY_GPU_REPLY_BYTES];
} dolly_gpu;

#ifdef __cplusplus
extern "C" {
#endif

int dolly_gpu_open(dolly_gpu *g, uint32_t width, uint32_t height);
int dolly_gpu_close(dolly_gpu *g);
int dolly_gpu_wait(dolly_gpu *g);
int dolly_gpu_info(dolly_gpu *g);
int dolly_gpu_capabilities(dolly_gpu *g);
int dolly_gpu_limits(dolly_gpu *g);
/* SHOW: an offscreen surface's frames shown on the page (1; DOLLY_GPU_SHOW_NEWEST, its presents done
 * together at each page frame: the newest shown), over the display, or kept for READ again (0). */
int dolly_gpu_show(dolly_gpu *g, int shown);
int dolly_gpu_read(dolly_gpu *g, uint64_t buffer, uint64_t offset, uint64_t length);
void dolly_gpu_begin(dolly_gpu *g);
void *dolly_gpu_record(dolly_gpu *g, uint32_t opcode, size_t bytes);
int dolly_gpu_batch(dolly_gpu *g);
/* Sends the batch with BATCH_CONTINUE: its encoder and open pass go on in the next one. */
int dolly_gpu_continue(dolly_gpu *g);
void dolly_gpu_buffer(dolly_gpu *g, uint64_t id, uint64_t size, uint32_t usage);
void dolly_gpu_write(dolly_gpu *g, uint64_t id, const void *data, uint32_t size);
void dolly_gpu_shader(dolly_gpu *g, uint64_t id, const char *code);
void dolly_gpu_pipeline(dolly_gpu *g, uint64_t id, uint64_t shader,
                        const char *vertex, const char *fragment, uint32_t blend);
void dolly_gpu_compute_pipeline(dolly_gpu *g, uint64_t id, uint64_t shader, const char *entry);
void dolly_gpu_group(dolly_gpu *g, uint64_t id, uint64_t pipeline,
                     unsigned count, const uint64_t *buffers, const uint64_t *sizes);
void dolly_gpu_draw(dolly_gpu *g, uint64_t pipeline, uint64_t group,
                    unsigned vertices, unsigned instances, unsigned width, unsigned height, int clear);
void dolly_gpu_dispatch(dolly_gpu *g, uint64_t pipeline, uint64_t group, unsigned x);
void dolly_gpu_copy(dolly_gpu *g, uint64_t src, uint64_t dst, uint64_t size);
void dolly_gpu_map(dolly_gpu *g, uint64_t id, uint64_t size);
void dolly_gpu_submit(dolly_gpu *g);

/* A program that shows gpu@0's frames in a window of its own defines this (SDL's x11 driver
 * does, for an X window). Asked with no pixels when a surface opens: nonzero, and the surface
 * opens offscreen (OPEN_OFFSCREEN), so the page does not show it. Then after each batch that
 * presents a frame, the frame comes here read back: width by height, rows of stride bytes, BGRA
 * where bgra is set, else RGBA. A program without it draws on the page as before. */
int dolly_gpu_window_frame(const void *pixels, uint32_t width, uint32_t height, size_t stride, int bgra)
    __attribute__((weak));
/* Defined beside it by a program whose window may cover the whole screen with nothing over it (a
 * fullscreen window on an X server): nonzero then. Asked before each frame is read back; while
 * nonzero, the page shows the surface itself (SHOW) and the window gets no frames. */
int dolly_gpu_window_covers(void) __attribute__((weak));

#ifdef __cplusplus
}
#endif
