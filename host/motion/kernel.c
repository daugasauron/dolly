// motion@0 kernel side: the newest turn the page wrote, as lines of /dev/motion.
#include "process-kernel.h"

#include <errno.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

_Alignas(64) static struct {
  _Atomic uint32_t lease, enabled, count, unused;
  _Atomic int32_t turn[4];
} motion_mailbox;

uintptr_t dolly_motion_mailbox_address(void) { return (uintptr_t)&motion_mailbox; }

typedef struct {
  dolly_kernel_socket shared; /* First: the descriptor table names it. */
  uint32_t read;              /* The turn it gave last. */
} motion_device;

static uint32_t opened, generation;

static int enabled(void) { return atomic_load_explicit(&motion_mailbox.enabled, memory_order_acquire) != 0; }

static int fresh(const motion_device *device) {
  return atomic_load_explicit(&motion_mailbox.count, memory_order_acquire) != device->read;
}

// One line, "x y z w" in thousandths: the newest turn, those between passed over. After the user's
// no, or once the module is disabled, the file is at its end.
static int64_t device_receive(dolly_kernel_socket *socket, unsigned char *bytes, size_t size, int wait) {
  motion_device *device = (motion_device *)socket;
  if (!enabled()) return 0;
  if (!fresh(device)) return wait && !socket->nonblocking ? DOLLY_PROCESS_DISPATCH_DEFERRED : -EAGAIN;
  device->read = atomic_load_explicit(&motion_mailbox.count, memory_order_acquire);
  int turn[4];
  for (int axis = 0; axis < 4; ++axis) {
    // The page's words are bounded here as its own rounding bounds them there.
    const int value = atomic_load_explicit(&motion_mailbox.turn[axis], memory_order_relaxed);
    turn[axis] = value < -1000 ? -1000 : value > 1000 ? 1000 : value;
  }
  char line[32];
  const int length = snprintf(line, sizeof(line), "%d %d %d %d\n", turn[0], turn[1], turn[2], turn[3]);
  if (size < (size_t)length) return -EINVAL;
  memcpy(bytes, line, (size_t)length);
  return length;
}

static int64_t device_send(dolly_kernel_socket *socket, const unsigned char *bytes, size_t size, int wait) {
  (void)socket, (void)bytes, (void)size, (void)wait;
  return -EBADF;
}

static uint16_t device_poll(const dolly_kernel_socket *socket, uint16_t requested) {
  return !enabled() || fresh((const motion_device *)socket) ? requested & DOLLY_PROCESS_POLL_READ : 0;
}

static void publish_lease(uint32_t lease) {
  atomic_store_explicit(&motion_mailbox.lease, lease, memory_order_release);
  dolly_kernel_notify(&motion_mailbox.lease);
}

static void device_close(dolly_kernel_socket *socket) {
  free(socket);
  if (--opened == 0) publish_lease(0);
}

static const dolly_kernel_socket_kind device_kind = {
    DOLLY_PROCESS_FILE_CHARACTER_DEVICE, DOLLY_PROCESS_FD_STATUS_READ, device_close, device_receive, device_send, device_poll, NULL};

static int open_device(int pid, uint32_t flags, dolly_kernel_socket **stream) {
  if ((flags & (DOLLY_PROCESS_OPEN_READ | DOLLY_PROCESS_OPEN_WRITE)) != DOLLY_PROCESS_OPEN_READ) return -EINVAL;
  if (!enabled()) return -ENODEV;
  const int foreground = dolly_kernel_foreground();
  if (pid <= 0 || foreground <= 0 || !dolly_process_descends_from(pid, foreground)) return -EPERM;
  motion_device *device = calloc(1, sizeof(*device));
  if (device == NULL) return -ENOMEM;
  device->shared = (dolly_kernel_socket){&device_kind, 1, 0};
  device->read = atomic_load_explicit(&motion_mailbox.count, memory_order_acquire);
  if (opened++ == 0) {
    if (++generation == 0) ++generation;
    publish_lease(generation);
  }
  *stream = &device->shared;
  return 1;
}

const dolly_kernel_module dolly_motion_kernel = {.first_operation = 0, .device_file = "motion", .open_device = open_device};
