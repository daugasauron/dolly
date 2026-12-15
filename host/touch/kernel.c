// touch@0 kernel side: the record ring the page fills, the lease a
// foreground program reads it under and the buttons it shows.
#include "process-kernel.h"

#include <dolly/touch.h>
#include <emscripten/atomic.h>
#include <errno.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

_Static_assert(
    offsetof(dolly_touch_mailbox, read) == 4 * DOLLY_TOUCH_WORD_READ &&
    offsetof(dolly_touch_mailbox, write) == 4 * DOLLY_TOUCH_WORD_WRITE &&
    offsetof(dolly_touch_mailbox, lease) == 4 * DOLLY_TOUCH_WORD_LEASE &&
    offsetof(dolly_touch_mailbox, enabled) == 4 * DOLLY_TOUCH_WORD_ENABLED,
    "touch mailbox words differ from dolly-touch-0.wat");
_Static_assert((DOLLY_TOUCH_CAPACITY & (DOLLY_TOUCH_CAPACITY - 1)) == 0,
               "touch capacity must be a power of two");

_Alignas(64) static dolly_touch_mailbox touch_mailbox;

static uint64_t lease_generation;
static int lease_owner;
static uint64_t next_generation = 1;

uintptr_t dolly_touch_mailbox_address(void) {
  return (uintptr_t)&touch_mailbox;
}

static int listening(void) {
  return atomic_load_explicit(&touch_mailbox.enabled, memory_order_acquire) != 0;
}

// The page writes a record under the lease word it read; zero is no lease.
static uint32_t lease_word(uint64_t generation) {
  return (uint32_t)generation;
}

// What the ring holds was written for an earlier holder or none.
static void discard_records(void) {
  atomic_store_explicit(&touch_mailbox.read,
      atomic_load_explicit(&touch_mailbox.write, memory_order_acquire), memory_order_release);
}

// The labels word changes after the labels: the page reads them between two equal words.
static void publish_labels(const char labels[][DOLLY_TOUCH_LABEL_SIZE], uint32_t count) {
  memset(touch_mailbox.label_text, 0, sizeof(touch_mailbox.label_text));
  if (count != 0) memcpy(touch_mailbox.label_text, labels, count * sizeof(touch_mailbox.label_text[0]));
  touch_mailbox.label_count = count;
  atomic_fetch_add_explicit(&touch_mailbox.labels, 1, memory_order_release);
}

static void publish_lease(uint32_t lease) {
  atomic_store_explicit(&touch_mailbox.lease, lease, memory_order_release);
  emscripten_atomic_notify((void *)&touch_mailbox.lease, EMSCRIPTEN_NOTIFY_ALL_WAITERS);
}

static int validate_lease(int pid, uint64_t generation) {
  if (generation == 0 || generation != lease_generation) return -ESTALE;
  return pid > 0 && pid == lease_owner ? 0 : -EPERM;
}

static void release_lease(int pid) {
  if (lease_generation == 0 || lease_owner != pid) return;
  lease_generation = 0;
  lease_owner = 0;
  publish_lease(0);
  discard_records();
  if (touch_mailbox.label_count != 0) publish_labels(NULL, 0);
}

static int64_t acquire_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size != 0 || response_capacity < sizeof(dolly_touch_generation)) return -EINVAL;
  if (!listening()) return -ENOSYS;
  const int foreground = dolly_kernel_foreground();
  if (pid <= 0 || foreground <= 0 || !dolly_process_descends_from(pid, foreground)) return -EPERM;
  if (lease_generation != 0) return -EBUSY;
  if (lease_word(next_generation) == 0) ++next_generation;
  lease_generation = next_generation++;
  lease_owner = pid;
  discard_records();
  publish_lease(lease_word(lease_generation));
  const dolly_touch_generation response = {lease_generation};
  return dolly_kernel_respond(mailbox, &response, sizeof(response));
}

// At most CAPACITY of the lease's records, oldest first; how many, or a negative errno.
static int take_records(dolly_touch_record *records, uint32_t capacity) {
  uint32_t read = atomic_load_explicit(&touch_mailbox.read, memory_order_relaxed), count = 0;
  const uint32_t write = atomic_load_explicit(&touch_mailbox.write, memory_order_acquire);
  if (write - read > DOLLY_TOUCH_CAPACITY) return -EPROTO;
  for (; read != write && count < capacity; ++read) {
    const dolly_touch_record *record = &touch_mailbox.records[read & (DOLLY_TOUCH_CAPACITY - 1)];
    // A press of labels since replaced is a press of nothing shown.
    const int stale = record->phase == DOLLY_TOUCH_PRESS &&
        ((uint32_t)record->x != atomic_load_explicit(&touch_mailbox.labels, memory_order_relaxed) ||
         record->id >= touch_mailbox.label_count);
    if (record->lease == lease_word(lease_generation) && !stale) records[count++] = *record;
  }
  atomic_store_explicit(&touch_mailbox.read, read, memory_order_release);
  return (int)count;
}

static int64_t read_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                           uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_touch_read_request)) return -EINVAL;
  dolly_touch_read_request request;
  memcpy(&request, mailbox, sizeof(request));
  if (request.capacity == 0 || request.capacity > DOLLY_TOUCH_READ_RECORDS || request.reserved != 0 ||
      response_capacity < offsetof(dolly_touch_read_response, records) +
          (uintptr_t)request.capacity * sizeof(dolly_touch_record)) return -EINVAL;
  const int status = validate_lease(pid, request.generation);
  if (status != 0) return status;
  if (!listening()) return -ENOSYS;
  dolly_touch_read_response response = {0};
  const int taken = take_records(response.records, request.capacity);
  if (taken < 0) return taken;
  response.count = (uint32_t)taken;
  if (response.count == 0 && dolly_kernel_deadline_pending(request.deadline_nanoseconds))
    return DOLLY_PROCESS_DISPATCH_DEFERRED;
  return dolly_kernel_respond(mailbox, &response, offsetof(dolly_touch_read_response, records) +
                                                      response.count * sizeof(dolly_touch_record));
}

static int64_t release_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_touch_generation) || response_capacity != 0) return -EINVAL;
  dolly_touch_generation request;
  memcpy(&request, mailbox, sizeof(request));
  const int status = validate_lease(pid, request.generation);
  if (status != 0) return status;
  release_lease(pid);
  return 0;
}

static int64_t buttons_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size != sizeof(dolly_touch_buttons_request) || response_capacity != 0) return -EINVAL;
  dolly_touch_buttons_request request;
  memcpy(&request, mailbox, sizeof(request));
  if (request.count > DOLLY_TOUCH_BUTTON_COUNT || request.reserved != 0) return -EINVAL;
  for (uint32_t index = 0; index < request.count; ++index) {
    const char *label = request.labels[index];
    if (label[0] == 0 || memchr(label, 0, DOLLY_TOUCH_LABEL_SIZE) == NULL) return -EINVAL;
  }
  const int status = validate_lease(pid, request.generation);
  if (status != 0) return status;
  publish_labels(request.labels, request.count);
  return 0;
}

static int64_t touch_call(int pid, int tid, uint32_t operation, unsigned char *mailbox,
                          uintptr_t request_size, uintptr_t response_capacity) {
  switch (operation) {
    case DOLLY_TOUCH_ACQUIRE:
      return acquire_packet(pid, mailbox, request_size, response_capacity);
    case DOLLY_TOUCH_READ:
      return read_packet(pid, mailbox, request_size, response_capacity);
    case DOLLY_TOUCH_RELEASE:
      return release_packet(pid, mailbox, request_size, response_capacity);
    case DOLLY_TOUCH_BUTTONS:
      return buttons_packet(pid, mailbox, request_size, response_capacity);
  }
  return -EINVAL;
}

static void touch_release(int pid, int tid) {
  if (tid == 0) release_lease(pid);
}

/* /dev/touch: the records of the lease its opener holds, as READ reads them, from a descriptor
 * poll waits on. Read: whole records, at least one; the end of the file once the lease ended. */
typedef struct {
  dolly_kernel_socket shared; /* First: the descriptor table names it. */
  uint64_t generation;
} touch_device;

static int device_lease_held(const dolly_kernel_socket *socket) {
  return lease_generation != 0 && ((const touch_device *)socket)->generation == lease_generation;
}

static int64_t device_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  if (!device_lease_held(socket)) return 0;
  if (size < sizeof(dolly_touch_record)) return -EINVAL;
  dolly_touch_record records[DOLLY_TOUCH_CAPACITY];
  const size_t capacity = size / sizeof(dolly_touch_record);
  const int taken = take_records(records, capacity < DOLLY_TOUCH_CAPACITY ? (uint32_t)capacity : DOLLY_TOUCH_CAPACITY);
  if (taken < 0) return taken;
  if (taken > 0) {
    memcpy(bytes, records, (size_t)taken * sizeof(*records));
    return (int64_t)taken * (int64_t)sizeof(*records);
  }
  return wait && !socket->nonblocking ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
}

static int64_t device_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  (void)socket, (void)bytes, (void)size, (void)wait;
  return -EBADF;
}

/* Readable when the ring holds a record; one of another lease is dropped at the read. */
static uint16_t device_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  if (!device_lease_held(socket)) return DOLLY_PROCESS_POLL_HANGUP;
  return atomic_load_explicit(&touch_mailbox.read, memory_order_relaxed) !=
                 atomic_load_explicit(&touch_mailbox.write, memory_order_acquire)
             ? requested & DOLLY_PROCESS_POLL_READ : 0;
}

static void device_close(dolly_kernel_socket *socket) { free(socket); }

static const dolly_kernel_socket_kind device_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ, device_close, device_receive, device_send, device_poll, NULL};

static int open_device(int pid, uint32_t flags, dolly_kernel_socket **stream) {
  if ((flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE)) != DOLLY_PROCESS_OPEN_READ) return -EINVAL;
  if (lease_generation == 0 || pid != lease_owner) return -EPERM;
  touch_device *device = calloc(1, sizeof(*device));
  if (device == NULL) return -ENOMEM;
  device->shared = (dolly_kernel_socket){&device_kind, 1, 0};
  device->generation = lease_generation;
  *stream = &device->shared;
  return 1;
}

const dolly_kernel_module dolly_touch_kernel = {
    DOLLY_TOUCH_ACQUIRE, DOLLY_TOUCH_BUTTONS, touch_call, touch_release,
    .device_file = "touch", .open_device = open_device};
