#include <dolly/upload.h>
#include <dolly/host.h>
#include <dolly/runtime.h>
#include <errno.h>
#include <limits.h>

DOLLY_HOST_REQUIRE(upload, 0, DOLLY_UPLOAD_ABI_DIGEST);

int dolly_upload_file_named(const char *path, char *name, size_t capacity) {
  if (capacity <= NAME_MAX) return -EINVAL;
  const int64_t result = dolly_path_call(DOLLY_UPLOAD_FILE, path, name, NAME_MAX);
  if (result < 0) return (int)result;
  if (result > NAME_MAX) return -EIO;
  name[result] = 0;
  return 0;
}

int dolly_upload_file(const char *path) {
  char name[NAME_MAX + 1];
  return dolly_upload_file_named(path, name, sizeof name);
}
