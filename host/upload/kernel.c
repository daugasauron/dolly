#include <errno.h>
#include <limits.h>
#include <stddef.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "process-kernel.h"

#include <emscripten/atomic.h>
#include <dolly/process.h>
#include <dolly/upload.h>

_Static_assert(
    offsetof(dolly_upload_mailbox, request) == 4 * DOLLY_UPLOAD_WORD_REQUEST &&
    offsetof(dolly_upload_mailbox, cancelled) == 4 * DOLLY_UPLOAD_WORD_CANCELLED &&
    offsetof(dolly_upload_mailbox, completed) == 4 * DOLLY_UPLOAD_WORD_COMPLETED &&
    offsetof(dolly_upload_mailbox, chunk) == 4 * DOLLY_UPLOAD_WORD_CHUNK &&
    offsetof(dolly_upload_mailbox, consumed) == 4 * DOLLY_UPLOAD_WORD_CONSUMED &&
    offsetof(dolly_upload_mailbox, length) == 4 * DOLLY_UPLOAD_WORD_LENGTH &&
    offsetof(dolly_upload_mailbox, error) == 4 * DOLLY_UPLOAD_WORD_ERROR &&
    offsetof(dolly_upload_mailbox, eof) == 4 * DOLLY_UPLOAD_WORD_EOF &&
    offsetof(dolly_upload_mailbox, enabled) == 4 * DOLLY_UPLOAD_WORD_ENABLED &&
    offsetof(dolly_upload_mailbox, size) == 4 * DOLLY_UPLOAD_WORD_SIZE &&
    offsetof(dolly_upload_mailbox, size_high) == 4 * DOLLY_UPLOAD_WORD_SIZE_HIGH &&
    offsetof(dolly_upload_mailbox, name) == 4 * DOLLY_UPLOAD_WORD_NAME &&
    offsetof(dolly_upload_mailbox, data) == DOLLY_UPLOAD_HEADER_SIZE,
    "upload mailbox layout differs from dolly-upload-0.wat");
_Alignas(64) static dolly_upload_mailbox mailbox;
static int owner;
static int descriptor = -1;
static char *temporary;
// The path the process named, the file's (in a directory, once its name came) and that name.
static char *requested, *destination, *landed;
static int named;
static size_t received;

uintptr_t dolly_upload_mailbox_address(void) { return (uintptr_t)&mailbox; }

static void upload_cancel(int pid) {
  if (owner != pid || pid <= 0) return;
  atomic_store(&mailbox.cancelled, atomic_load(&mailbox.request));
  if (descriptor >= 0) close(descriptor);
  if (temporary != NULL) unlink(temporary);
  free(temporary);
  free(requested);
  free(destination);
  free(landed);
  temporary = requested = destination = landed = NULL;
  descriptor = -1;
  owner = 0;
  named = 0;
  received = 0;
}

// The transfer's first chunk, the file's name: in a directory, the file's own if that is one
// path component no file there has.
static int take_name(uint32_t length) {
  named = 1;
  if (destination != NULL) return 0;
  const char *name = (const char *)mailbox.data;
  if (length == 0 || length > sizeof(mailbox.data) || memchr(name, '/', length) || memchr(name, 0, length) ||
      (length <= 2 && memcmp(name, "..", length) == 0)) return -EINVAL;
  if (length > NAME_MAX) return -ENAMETOOLONG;
  landed = strndup(name, length);
  destination = malloc(strlen(requested) + length + 2);
  if (landed == NULL || destination == NULL) return -ENOMEM;
  sprintf(destination, "%s/%s", requested, landed);
  struct stat metadata;
  if (lstat(destination, &metadata) == 0) return -EEXIST;
  return errno == ENOENT ? 0 : -errno;
}

static int64_t upload_file(int pid, const char *path, unsigned char *packet, uintptr_t response_capacity) {
  if (atomic_load(&mailbox.enabled) != 1) {
    upload_cancel(pid);
    return -ENOSYS;
  }
  if (owner != 0 && owner != pid) return -EBUSY;
  if (owner == 0) {
    const uint32_t previous = atomic_load(&mailbox.request);
    if (previous != atomic_load(&mailbox.completed)) return -EBUSY;
    struct stat metadata;
    const int exists = lstat(path, &metadata) == 0;
    if (!exists && errno != ENOENT) return -errno;
    if (exists && !S_ISDIR(metadata.st_mode)) return -EEXIST;
    // A directory: the file keeps its own name, which the response returns.
    if (exists && response_capacity < NAME_MAX) return -EINVAL;
    owner = pid;
    requested = strdup(path);
    destination = exists ? NULL : strdup(path);
    temporary = strdup("/tmp/dolly-upload-XXXXXX");
    if (requested == NULL || (!exists && destination == NULL) || temporary == NULL) {
      upload_cancel(pid);
      return -ENOMEM;
    }
    descriptor = mkstemp(temporary);
    if (descriptor < 0) {
      const int status = -errno;
      upload_cancel(pid);
      return status;
    }
    atomic_store(&mailbox.consumed, atomic_load(&mailbox.chunk));
    atomic_store(&mailbox.cancelled, previous);
    atomic_store(&mailbox.request, previous + 1);
    return DOLLY_PROCESS_DISPATCH_DEFERRED;
  }
  if (strcmp(requested, path) != 0) return -EBUSY;
  const uint32_t chunk = atomic_load(&mailbox.chunk);
  if (chunk == atomic_load(&mailbox.consumed)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  // A session's save lists the temporary file: its bytes and its rename wait.
  if (dolly_kernel_change_waits(descriptor)) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  const uint32_t length = atomic_load(&mailbox.length);
  const uint32_t eof = atomic_load(&mailbox.eof);
  const uint32_t name = atomic_load(&mailbox.name);
  const uint64_t size = atomic_load(&mailbox.size) | (uint64_t)atomic_load(&mailbox.size_high) << 32;
  int status = -(int)atomic_load(&mailbox.error);
  // The name comes first, once, unless an error ends the transfer before it.
  if (status == 0 && (name > 1 || (name == 1) == named || (name == 1 && eof))) status = -EIO;
  else if (status == 0 && name == 1) status = take_name(length);
  else if (length > sizeof(mailbox.data) || received > size || length > size - received ||
      eof > 1 || (!eof && length == 0) || (eof && status == 0 && received + length != size)) status = -EIO;
  // One allocation of the final size instead of repeated growth.
  if (status == 0 && !name && received == 0 && ftruncate(descriptor, size) != 0) status = -errno;
  size_t offset = 0;
  while (status == 0 && !name && offset < length) {
    const ssize_t written = write(descriptor, mailbox.data + offset, length - offset);
    if (written < 0 && errno == EINTR) continue;
    if (written <= 0) { status = written == 0 ? -EIO : -errno; break; }
    offset += (size_t)written;
  }
  received += offset;
  // The page awaits this word before it sends the next chunk.
  atomic_store(&mailbox.consumed, chunk);
  emscripten_atomic_notify((void *)&mailbox.consumed, EMSCRIPTEN_NOTIFY_ALL_WAITERS);
  if (!eof && status == 0) return DOLLY_PROCESS_DISPATCH_DEFERRED;
  if (status == 0) {
    if (close(descriptor) != 0) status = -errno;
    descriptor = -1;
    // Kernel filesystem calls are serialized: no yield between check and rename.
    // Recheck because another process may have created the path during selection.
    if (status == 0) {
      struct stat metadata;
      if (lstat(destination, &metadata) == 0) status = -EEXIST;
      else if (errno != ENOENT) status = -errno;
      else if (rename(temporary, destination) != 0) status = -errno;
    }
  }
  const int64_t result = status == 0 && landed != NULL ? dolly_kernel_respond(packet, landed, strlen(landed)) : status;
  upload_cancel(pid);
  return result;
}

static int64_t upload_call(int pid, int tid, uint32_t operation, unsigned char *packet,
                           uintptr_t request_size, uintptr_t response_capacity) {
  char path[PATH_MAX + 1];
  const int64_t result = dolly_kernel_request_path(pid, request_size, path, sizeof(path));
  return result != 0 ? result : upload_file(pid, path, packet, response_capacity);
}

static void upload_release(int pid, int tid) {
  if (tid == 0) upload_cancel(pid);
}

const dolly_kernel_module dolly_upload_kernel = {
    DOLLY_UPLOAD_FILE, DOLLY_UPLOAD_FILE, upload_call, upload_release};
