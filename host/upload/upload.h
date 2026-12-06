#pragma once
#include <stddef.h>
#include <stdint.h>
// The mailboxes' _Atomic needs nothing in C++ (Clang), where before C++23
// <stdatomic.h> would cover std::atomic's functions with C's macros.
#ifndef __cplusplus
#include <stdatomic.h>
#endif
#include <dolly/upload-abi.h>

/* Host mailbox layout; dolly-upload-0.wat owns its version and semantics. */
typedef struct {
  _Atomic uint32_t request, cancelled, completed, chunk, consumed;
  _Atomic uint32_t length, error, eof, enabled, size, size_high, name;
  unsigned char reserved[16];
  unsigned char data[DOLLY_UPLOAD_CHUNK_CAPACITY];
} dolly_upload_mailbox;

#ifdef __cplusplus
extern "C" {
#endif
/* Request a user-selected file. The destination remains inside Dolly: a new
   file, or a directory where the file keeps its own name. 0 or a negative errno. */
int dolly_upload_file(const char *path);
/* dolly_upload_file, writing to name the name the file took in a directory
   (capacity at least NAME_MAX + 1; empty for a file). */
int dolly_upload_file_named(const char *path, char *name, size_t capacity);
#ifdef __cplusplus
}
#endif
