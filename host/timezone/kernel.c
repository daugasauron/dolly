// timezone@0 kernel side: the zone name the host hands over becomes TZ of the
// kernel's environment, which every root process starts from
// (dolly-timezone-0.wat).
#include "process-kernel.h"

#include <errno.h>
#include <stdint.h>
#include <stdlib.h>

/* As dolly-timezone-0.wat gives DOLLY_TIMEZONE_NAME_BYTES to the host. */
enum { TIMEZONE_NAME_BYTES = 64 };
static char name[TIMEZONE_NAME_BYTES + 1];

uintptr_t dolly_timezone_name_address(void) { return (uintptr_t)name; }

int dolly_timezone_set(uint64_t length) {
  if (length == 0 || length > TIMEZONE_NAME_BYTES) return -EINVAL;
  for (uint64_t index = 0; index < length; ++index) {
    const char byte = name[index];
    if (!((byte >= 'A' && byte <= 'Z') || (byte >= 'a' && byte <= 'z') || (byte >= '0' && byte <= '9') ||
          byte == '_' || byte == '+' || byte == '-' || byte == '/')) return -EINVAL;
  }
  name[length] = '\0';
  return setenv("TZ", name, 1) == 0 ? 0 : -errno;
}

const dolly_kernel_module dolly_timezone_kernel = {0};
