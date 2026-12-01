/* Files have no extended attributes: each call fails as on a Linux file system
 * that keeps none (Godot's Unix file access links them). */
#include <errno.h>
#include "dolly.h"

long __dolly_sys_getxattr(long path, long name, long value, long size) { return -ENOTSUP; }
long __dolly_sys_lgetxattr(long path, long name, long value, long size) { return -ENOTSUP; }
long __dolly_sys_fgetxattr(long descriptor, long name, long value, long size) { return -ENOTSUP; }
long __dolly_sys_listxattr(long path, long list, long size) { return -ENOTSUP; }
long __dolly_sys_llistxattr(long path, long list, long size) { return -ENOTSUP; }
long __dolly_sys_flistxattr(long descriptor, long list, long size) { return -ENOTSUP; }
long __dolly_sys_setxattr(long path, long name, long value, long size, long flags) { return -ENOTSUP; }
long __dolly_sys_lsetxattr(long path, long name, long value, long size, long flags) { return -ENOTSUP; }
long __dolly_sys_fsetxattr(long descriptor, long name, long value, long size, long flags) { return -ENOTSUP; }
long __dolly_sys_removexattr(long path, long name) { return -ENOTSUP; }
long __dolly_sys_lremovexattr(long path, long name) { return -ENOTSUP; }
long __dolly_sys_fremovexattr(long descriptor, long name) { return -ENOTSUP; }
