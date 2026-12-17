// clipboard@0 kernel side: the clipboard's text, which a program copies and
// the page writes a user's paste into, the lease its holder reads and writes
// it under, and /dev/clip, the same text as a file any process reads or writes.
#include "process-kernel.h"

#include <dolly/clipboard.h>
#include <errno.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(
    offsetof(dolly_clipboard_mailbox, copy) == 4 * DOLLY_CLIPBOARD_WORD_COPY &&
    offsetof(dolly_clipboard_mailbox, length) == 4 * DOLLY_CLIPBOARD_WORD_LENGTH &&
    offsetof(dolly_clipboard_mailbox, holder) == 4 * DOLLY_CLIPBOARD_WORD_HOLDER &&
    offsetof(dolly_clipboard_mailbox, enabled) == 4 * DOLLY_CLIPBOARD_WORD_ENABLED,
    "clipboard mailbox words differ from dolly-clipboard-0.wat");

_Alignas(64) static dolly_clipboard_mailbox clipboard_mailbox;

// The holders, the newest last: a descendant of the holder takes the
// clipboard over it, as a program it runs to show its own window.
typedef struct {
  uint64_t generation;
  int owner;
} clipboard_lease;
#define CLIPBOARD_LEASE_DEPTH 4
static clipboard_lease leases[CLIPBOARD_LEASE_DEPTH];
static unsigned lease_depth;
static uint64_t next_generation = 1;

uintptr_t dolly_clipboard_mailbox_address(void) {
  return (uintptr_t)&clipboard_mailbox;
}

static void publish_holder(void) {
  atomic_store_explicit(&clipboard_mailbox.holder, lease_depth != 0, memory_order_release);
}

// The newest holder's lease of this generation, or why the caller has none.
static int newest_holder(int pid, uint64_t generation) {
  for (unsigned i = 0; generation != 0 && i < lease_depth; ++i) {
    if (leases[i].generation != generation) continue;
    if (pid <= 0 || pid != leases[i].owner) return -EPERM;
    return i == lease_depth - 1 ? 0 : -EBUSY;
  }
  return -ESTALE;
}

static void release_lease(int pid) {
  unsigned i = 0;
  while (i < lease_depth && leases[i].owner != pid) ++i;
  if (i == lease_depth) return;
  memmove(&leases[i], &leases[i + 1], (lease_depth - i - 1) * sizeof(leases[0]));
  memset(&leases[--lease_depth], 0, sizeof(leases[0]));
  publish_holder();
}

static int64_t acquire_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size != 0 || response_capacity < sizeof(dolly_clipboard_generation)) return -EINVAL;
  if (!atomic_load_explicit(&clipboard_mailbox.enabled, memory_order_acquire)) return -ENOSYS;
  if (lease_depth == 0) {
    const int foreground = dolly_kernel_foreground();
    if (pid <= 0 || foreground <= 0 || !dolly_process_descends_from(pid, foreground)) return -EPERM;
  } else {
    const int holder = leases[lease_depth - 1].owner;
    if (pid == holder || !dolly_process_descends_from(pid, holder) ||
        lease_depth == CLIPBOARD_LEASE_DEPTH) return -EBUSY;
  }
  clipboard_lease *lease = &leases[lease_depth++];
  *lease = (clipboard_lease){next_generation++, pid};
  publish_holder();
  const dolly_clipboard_generation response = {lease->generation};
  return dolly_kernel_respond(mailbox, &response, sizeof(response));
}

static int64_t write_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                            uintptr_t response_capacity) {
  dolly_clipboard_write_request request;
  if (request_size < sizeof(request) || response_capacity != 0) return -EINVAL;
  memcpy(&request, mailbox, sizeof(request));
  if (request.reserved != 0 || request.length > DOLLY_CLIPBOARD_CAPACITY ||
      request_size != sizeof(request) + request.length) return -EINVAL;
  const int status = newest_holder(pid, request.generation);
  if (status != 0) return status;
  memcpy(clipboard_mailbox.text, mailbox + sizeof(request), request.length);
  atomic_store_explicit(&clipboard_mailbox.length, request.length, memory_order_relaxed);
  atomic_fetch_add_explicit(&clipboard_mailbox.copy, 1, memory_order_release);
  return 0;
}

static int64_t read_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                           uintptr_t response_capacity) {
  dolly_clipboard_generation request;
  const size_t header = sizeof(dolly_clipboard_read_response);
  if (request_size != sizeof(request) || response_capacity < header) return -EINVAL;
  memcpy(&request, mailbox, sizeof(request));
  const int status = newest_holder(pid, request.generation);
  if (status != 0) return status;
  const uint32_t length = atomic_load_explicit(&clipboard_mailbox.length, memory_order_acquire);
  if (length > DOLLY_CLIPBOARD_CAPACITY) return -EPROTO;
  const size_t copied = length < response_capacity - header ? length : response_capacity - header;
  const dolly_clipboard_read_response response = {length, 0};
  memcpy(mailbox, &response, header);
  memcpy(mailbox + header, clipboard_mailbox.text, copied);
  return (int64_t)(header + copied);
}

static int64_t release_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  dolly_clipboard_generation request;
  if (request_size != sizeof(request) || response_capacity != 0) return -EINVAL;
  memcpy(&request, mailbox, sizeof(request));
  const int status = newest_holder(pid, request.generation);
  if (status != 0 && status != -EBUSY) return status;
  release_lease(pid);
  return 0;
}

static int64_t clipboard_call(int pid, int tid, uint32_t operation, unsigned char *mailbox,
                              uintptr_t request_size, uintptr_t response_capacity) {
  switch (operation) {
    case DOLLY_CLIPBOARD_ACQUIRE:
      return acquire_packet(pid, mailbox, request_size, response_capacity);
    case DOLLY_CLIPBOARD_WRITE:
      return write_packet(pid, mailbox, request_size, response_capacity);
    case DOLLY_CLIPBOARD_READ:
      return read_packet(pid, mailbox, request_size, response_capacity);
    case DOLLY_CLIPBOARD_RELEASE:
      return release_packet(pid, mailbox, request_size, response_capacity);
  }
  return -EINVAL;
}

static void clipboard_release(int pid, int tid) {
  if (tid == 0) release_lease(pid);
}

/* /dev/clip: read, the text as it was at the open; written, the bytes written until the close
 * replace it, as a holder's write does (EFBIG past the capacity). No lease: any process. */
typedef struct {
  dolly_kernel_socket shared; /* First: the descriptor table names it. */
  uint32_t length, offset;
  unsigned char text[DOLLY_CLIPBOARD_CAPACITY];
} clip_file;

static int64_t clip_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  clip_file *clip = (clip_file *)socket;
  (void)wait;
  const size_t count = clip->length - clip->offset < size ? clip->length - clip->offset : size;
  memcpy(bytes, clip->text + clip->offset, count);
  clip->offset += (uint32_t)count;
  return (int64_t)count;
}

static int64_t clip_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  clip_file *clip = (clip_file *)socket;
  (void)wait;
  if (size > DOLLY_CLIPBOARD_CAPACITY - clip->length) return -EFBIG;
  memcpy(clip->text + clip->length, bytes, size);
  clip->length += (uint32_t)size;
  return (int64_t)size;
}

static uint16_t clip_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  (void)socket;
  return requested & (DOLLY_PROCESS_POLL_READ | DOLLY_PROCESS_POLL_WRITE);
}

static void clip_close(dolly_kernel_socket *socket) { free(socket); }

static void clip_written(dolly_kernel_socket *socket) {
  const clip_file *clip = (const clip_file *)socket;
  memcpy(clipboard_mailbox.text, clip->text, clip->length);
  atomic_store_explicit(&clipboard_mailbox.length, clip->length, memory_order_relaxed);
  atomic_fetch_add_explicit(&clipboard_mailbox.copy, 1, memory_order_release);
  free(socket);
}

static const dolly_kernel_socket_kind clip_reader_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ, clip_close, clip_receive, clip_send, clip_poll, NULL};
static const dolly_kernel_socket_kind clip_writer_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_WRITE, clip_written, clip_receive, clip_send, clip_poll, NULL};

static int open_clip(int pid, uint32_t flags, dolly_kernel_socket **stream) {
  (void)pid;
  const uint32_t access = flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE);
  if (access != DOLLY_PROCESS_OPEN_READ && access != DOLLY_PROCESS_OPEN_WRITE) return -EINVAL;
  clip_file *clip = calloc(1, sizeof(*clip));
  if (clip == NULL) return -ENOMEM;
  const int reading = access == DOLLY_PROCESS_OPEN_READ;
  clip->shared = (dolly_kernel_socket){reading ? &clip_reader_kind : &clip_writer_kind, 1, 0};
  if (reading) {
    const uint32_t length = atomic_load_explicit(&clipboard_mailbox.length, memory_order_acquire);
    clip->length = length < DOLLY_CLIPBOARD_CAPACITY ? length : DOLLY_CLIPBOARD_CAPACITY;
    memcpy(clip->text, clipboard_mailbox.text, clip->length);
  }
  *stream = &clip->shared;
  return 1;
}

const dolly_kernel_module dolly_clipboard_kernel = {
    .first_operation = DOLLY_CLIPBOARD_ACQUIRE, .last_operation = DOLLY_CLIPBOARD_RELEASE,
    .call = clipboard_call, .release = clipboard_release, .device_file = "clip", .open_device = open_clip};
