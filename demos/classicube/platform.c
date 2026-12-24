/* Upstream's POSIX platform; a program's own path is not known. SPDX-License-Identifier: MIT */
#include "Platform_Posix.c"
static cc_result Process_RawGetExePath(char* path, int* len) { return ERR_NOT_SUPPORTED; }
