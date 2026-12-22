// touch@0 kernel side: the record ring the page fills, the lease a
// foreground program reads it under and the buttons it shows.
#include "process-kernel.h"

#include <dolly/touch.h>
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

// The leases held, the records the last one's: a descendant of the holder takes the fingers over it,
// as a program it runs to show its own window, and the holder reads again when the descendant's
// lease ends, starting with a cancel of each finger it had down. Each keeps its own buttons.
#define TOUCH_LEASE_DEPTH 4
typedef struct {
  uint64_t generation;
  int owner;
  int resumed;
  uint32_t fingers[DOLLY_TOUCH_FINGERS];
  uint32_t finger_count;
  uint32_t label_count;
  char labels[DOLLY_TOUCH_BUTTON_COUNT][DOLLY_TOUCH_LABEL_SIZE];
} touch_lease;
static touch_lease leases[TOUCH_LEASE_DEPTH];
static unsigned lease_depth;
static uint64_t next_generation = 1;

static touch_lease *reading_lease(void) {
  return lease_depth ? &leases[lease_depth - 1] : NULL;
}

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
  dolly_kernel_notify(&touch_mailbox.lease);
}

// The page writes records under the reading lease's word and shows its buttons.
static void publish_reader(void) {
  const touch_lease *reader = reading_lease();
  publish_lease(reader == NULL ? 0 : lease_word(reader->generation));
  if (reader != NULL) publish_labels((const char (*)[DOLLY_TOUCH_LABEL_SIZE])reader->labels, reader->label_count);
  else if (touch_mailbox.label_count != 0) publish_labels(NULL, 0);
}

// The caller's lease of this generation, reading or covered, or NULL and why.
static touch_lease *held_lease(int pid, uint64_t generation, int *status) {
  for (unsigned index = 0; generation != 0 && index < lease_depth; ++index) {
    if (leases[index].generation != generation) continue;
    if (pid > 0 && pid == leases[index].owner) return &leases[index];
    *status = -EPERM;
    return NULL;
  }
  *status = -ESTALE;
  return NULL;
}

static void release_lease(int pid) {
  unsigned index = 0;
  while (index < lease_depth && leases[index].owner != pid) ++index;
  if (index == lease_depth) return;
  const int reading = index == lease_depth - 1;
  memmove(&leases[index], &leases[index + 1], (lease_depth - index - 1) * sizeof(leases[0]));
  memset(&leases[--lease_depth], 0, sizeof(leases[0]));
  if (!reading) return;
  // Records written during the lease were its owner's.
  discard_records();
  touch_lease *reader = reading_lease();
  if (reader != NULL) reader->resumed = 1;
  publish_reader();
}

static int64_t acquire_packet(int pid, unsigned char *mailbox, uintptr_t request_size,
                              uintptr_t response_capacity) {
  if (request_size != 0 || response_capacity < sizeof(dolly_touch_generation)) return -EINVAL;
  if (!listening()) return -ENOSYS;
  const touch_lease *reader = reading_lease();
  if (reader == NULL) {
    const int foreground = dolly_kernel_foreground();
    if (pid <= 0 || foreground <= 0 || !dolly_process_descends_from(pid, foreground)) return -EPERM;
  } else if (pid == reader->owner || !dolly_process_descends_from(pid, reader->owner) ||
             lease_depth == TOUCH_LEASE_DEPTH) {
    return -EBUSY;
  }
  if (lease_word(next_generation) == 0) ++next_generation;
  touch_lease *lease = &leases[lease_depth++];
  *lease = (touch_lease){.generation = next_generation++, .owner = pid};
  discard_records();
  publish_reader();
  const dolly_touch_generation response = {lease->generation};
  return dolly_kernel_respond(mailbox, &response, sizeof(response));
}

static uint32_t finger_index(const touch_lease *lease, uint32_t id) {
  uint32_t at = 0;
  while (at < lease->finger_count && lease->fingers[at] != id) ++at;
  return at;
}

// Whether a lease reads a record of the ring: its own, a press of a button shown, and a finger's move,
// lift or cancel only after its down. So a finger it read a cancel of, which the page went on writing
// under its lease (a lease over it that ended before the page saw it), ends there.
static int deliverable(const touch_lease *lease, const dolly_touch_record *record) {
  if (record->lease != lease_word(lease->generation)) return 0;
  if (record->phase == DOLLY_TOUCH_PRESS) {
    // A press of labels since replaced is a press of nothing shown.
    return (uint32_t)record->x == atomic_load_explicit(&touch_mailbox.labels, memory_order_relaxed) &&
        record->id < touch_mailbox.label_count;
  }
  const uint32_t at = finger_index(lease, record->id);
  switch (record->phase) {
    case DOLLY_TOUCH_DOWN: return at < lease->finger_count || lease->finger_count < DOLLY_TOUCH_FINGERS;
    case DOLLY_TOUCH_MOVE: case DOLLY_TOUCH_UP: case DOLLY_TOUCH_CANCEL: return at < lease->finger_count;
  }
  return 1;
}

// The fingers a lease has down, after it took a deliverable record.
static void follow_finger(touch_lease *lease, const dolly_touch_record *record) {
  const uint32_t at = finger_index(lease, record->id);
  if (record->phase == DOLLY_TOUCH_DOWN && at == lease->finger_count) lease->fingers[lease->finger_count++] = record->id;
  if ((record->phase == DOLLY_TOUCH_UP || record->phase == DOLLY_TOUCH_CANCEL) && at < lease->finger_count)
    lease->fingers[at] = lease->fingers[--lease->finger_count];
}

// Passes over the records at the ring's head the reading lease would not read, freeing their room;
// whether one it reads remains, or -EPROTO for a ring written past its capacity.
static int next_deliverable(const touch_lease *lease) {
  uint32_t read = atomic_load_explicit(&touch_mailbox.read, memory_order_relaxed);
  const uint32_t write = atomic_load_explicit(&touch_mailbox.write, memory_order_acquire);
  if (write - read > DOLLY_TOUCH_CAPACITY) return -EPROTO;
  while (read != write && !deliverable(lease, &touch_mailbox.records[read & (DOLLY_TOUCH_CAPACITY - 1)])) ++read;
  atomic_store_explicit(&touch_mailbox.read, read, memory_order_release);
  return read != write;
}

// At most CAPACITY of the reading lease's records, oldest first, after a cancel of each finger it had
// down when a lease over it ended; how many, or a negative errno.
static int take_records(touch_lease *lease, dolly_touch_record *records, uint32_t capacity) {
  uint32_t count = 0;
  while (lease->resumed && lease->finger_count != 0 && count < capacity) {
    records[count++] = (dolly_touch_record){.id = lease->fingers[--lease->finger_count],
        .phase = DOLLY_TOUCH_CANCEL, .lease = lease_word(lease->generation)};
  }
  if (lease->finger_count == 0) lease->resumed = 0;
  uint32_t read = atomic_load_explicit(&touch_mailbox.read, memory_order_relaxed);
  const uint32_t write = atomic_load_explicit(&touch_mailbox.write, memory_order_acquire);
  if (write - read > DOLLY_TOUCH_CAPACITY) return -EPROTO;
  for (; !lease->resumed && read != write && count < capacity; ++read) {
    const dolly_touch_record *record = &touch_mailbox.records[read & (DOLLY_TOUCH_CAPACITY - 1)];
    if (!deliverable(lease, record)) continue;
    follow_finger(lease, record);
    records[count++] = *record;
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
  int status = 0;
  touch_lease *lease = held_lease(pid, request.generation, &status);
  if (lease == NULL) return status;
  if (!listening()) return -ENOSYS;
  dolly_touch_read_response response = {0};
  // A covered lease reads nothing until the lease over it ends.
  if (lease == reading_lease()) {
    const int taken = take_records(lease, response.records, request.capacity);
    if (taken < 0) return taken;
    response.count = (uint32_t)taken;
  }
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
  int status = 0;
  if (held_lease(pid, request.generation, &status) == NULL) return status;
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
  int status = 0;
  touch_lease *lease = held_lease(pid, request.generation, &status);
  if (lease == NULL) return status;
  memset(lease->labels, 0, sizeof(lease->labels));
  if (request.count != 0) memcpy(lease->labels, request.labels, request.count * sizeof(lease->labels[0]));
  lease->label_count = request.count;
  if (lease == reading_lease()) publish_labels(request.labels, request.count);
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

// The lease a descriptor was opened under, while it lasts.
static touch_lease *device_lease(const dolly_kernel_socket *socket) {
  const uint64_t generation = ((const touch_device *)socket)->generation;
  for (unsigned index = 0; index < lease_depth; ++index) {
    if (leases[index].generation == generation) return &leases[index];
  }
  return NULL;
}

static int64_t device_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  touch_lease *lease = device_lease(socket);
  if (lease == NULL) return 0;
  if (size < sizeof(dolly_touch_record)) return -EINVAL;
  dolly_touch_record records[DOLLY_TOUCH_CAPACITY];
  const size_t capacity = size / sizeof(dolly_touch_record);
  const int taken = lease != reading_lease() ? 0
      : take_records(lease, records, capacity < DOLLY_TOUCH_CAPACITY ? (uint32_t)capacity : DOLLY_TOUCH_CAPACITY);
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

/* Readable when the reading lease has a cancel to read or the ring a record it reads, which a read
 * then returns; a covered lease is not readable, an ended one hangs up. */
static uint16_t device_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  const touch_lease *lease = device_lease(socket);
  if (lease == NULL) return DOLLY_PROCESS_POLL_HANGUP;
  if (lease != reading_lease()) return 0;
  if (lease->resumed && lease->finger_count != 0) return requested & DOLLY_PROCESS_POLL_READ;
  return next_deliverable(lease) != 0 ? requested & DOLLY_PROCESS_POLL_READ : 0;
}

static void device_close(dolly_kernel_socket *socket) { free(socket); }

static const dolly_kernel_socket_kind device_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ, device_close, device_receive, device_send, device_poll, NULL};

static int open_device(int pid, uint32_t flags, dolly_kernel_socket **stream) {
  if ((flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE)) != DOLLY_PROCESS_OPEN_READ) return -EINVAL;
  const touch_lease *lease = NULL;
  for (unsigned index = 0; index < lease_depth && lease == NULL; ++index) {
    if (leases[index].owner == pid) lease = &leases[index];
  }
  if (lease == NULL) return -EPERM;
  touch_device *device = calloc(1, sizeof(*device));
  if (device == NULL) return -ENOMEM;
  device->shared = (dolly_kernel_socket){&device_kind, 1, 0};
  device->generation = lease->generation;
  *stream = &device->shared;
  return 1;
}

const dolly_kernel_module dolly_touch_kernel = {
    DOLLY_TOUCH_ACQUIRE, DOLLY_TOUCH_BUTTONS, touch_call, touch_release,
    .device_file = "touch", .open_device = open_device};
