/* Dolly's filesystem: one tree in kernel memory, its operations the file system calls of musl's
 * port (libc/musl/arch/dolly/syscalls.def) with Linux's semantics and errors. The kernel's own
 * POSIX code (process-kernel.c, the snapshots) reaches it through the kernel's libc.
 *
 * A file's bytes are in blocks of 1 MiB, the last growing by doubling: growth allocates only the
 * new blocks, and growth memory cannot hold fails with ENOSPC, keeping 128 MiB for the kernel. Each
 * version of a file's bytes has a number of its own, renewed by every write and size change: the
 * kernel names an executable by it without reading it (dolly_fs_version). A directory keeps its
 * entries in the order they were made, with an index by name, so that listings, and the images and
 * sessions made from them, keep that order, and a lookup costs the same among 40,000 entries as
 * among ten. No hard links (EPERM): an image's records have no link kind. */
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/uio.h>
#include <time.h>
#include <unistd.h>

#include "process-kernel.h"
#include "fs.h"

/* The kstat the port's newfstatat fills (libc/musl/arch/dolly/kstat.h). */
struct kstat {
  dev_t st_dev;
  ino_t st_ino;
  mode_t st_mode;
  nlink_t st_nlink;
  uid_t st_uid;
  gid_t st_gid;
  dev_t st_rdev;
  unsigned long __pad;
  off_t st_size;
  blksize_t st_blksize;
  int __pad2;
  blkcnt_t st_blocks;
  long st_atime_sec;
  long st_atime_nsec;
  long st_mtime_sec;
  long st_mtime_nsec;
  long st_ctime_sec;
  long st_ctime_nsec;
  unsigned __unused[2];
};

/* Copies `length` bytes at `offset` of the build's input image `input` to `bytes`: 0 or a
 * negative errno (abi/dolly-browser-0.wat). */
DOLLY_BROWSER_IMPORT(dolly_build_input_read)
int dolly_build_input_read(uint32_t input, uint64_t offset, uint8_t *bytes, uintptr_t length);

enum { BLOCK = 1 << 20, WINDOW = 8 << 20, LINKS = 40 };
/* File bytes never take the kernel's last memory: once files fill it, the kernel's own
 * allocations (a process's arguments, its pipes, a file's block table, a capture's staging)
 * still succeed, and a full filesystem fails a write with ENOSPC instead. */
static const size_t reserve_bytes = (size_t)128 << 20;

enum kind { FILE_NODE, DIRECTORY, LINK, DEVICE, INPUT };
/* Devices: /dev/null, /dev/zero, /dev/random and urandom, the kernel's own standard streams
 * (boot text), and the terminal's (dolly-stdout, dolly-stderr, tty), which have no position. */
enum device { NULL_DEVICE, ZERO, RANDOM, STANDARD_INPUT, BOOT_TEXT, TERMINAL };

typedef struct node node;
typedef struct entry {
  node *node;
  struct entry *chain; /* the next of its bucket */
  size_t slot;         /* its place in the directory's order */
  uint32_t hash;
  uint32_t length;
  char name[];
} entry;

struct node {
  uint8_t kind, device;
  mode_t mode;
  ino_t inode;
  uint32_t opens;   /* open descriptions, and the kernel's working directory */
  uint32_t children; /* the directories whose parent it is, those without a name too */
  node *parent;     /* a directory's; the root's is itself */
  entry *named;     /* its name, or NULL once it has none (and the root) */
  struct timespec access, modification, change;
  union {
    struct { uint8_t **blocks; size_t count, last, size; uint64_t version; } file;
    struct { entry **order; size_t used, capacity, live; entry **buckets; size_t bucket_count; } directory;
    struct { char *target; size_t length; } link;
    struct { uint32_t image; size_t size, start, length; uint8_t *window; } input;
  };
};

typedef struct {
  node *node;
  uint64_t offset;
  int flags;
  uint32_t references;
} description;

typedef struct {
  description *open;
  int close_on_exec;
} descriptor;

static node *root, *working, *devices;
static descriptor *table;
static size_t table_size;
static ino_t last_inode;
/* The last version number given, of any file; none is given twice. */
static uint64_t last_version;
/* The bytes every file's blocks take (/proc/memory's files). */
static uint64_t file_bytes;

static struct timespec now(void) {
  struct timespec time;
  clock_gettime(CLOCK_REALTIME, &time);
  return time;
}

static void modified(node *changed) { changed->modification = changed->change = now(); }

static uint32_t hash(const char *name, size_t length) {
  uint32_t value = 2166136261u;
  for (size_t index = 0; index < length; ++index) value = (value ^ (uint8_t)name[index]) * 16777619u;
  return value;
}

/* The mode a program's file or directory is made with: the one asked less group's and others' write,
 * WasmFS's umask (022), under which every image was built. Programs check it: zsh's compinit refuses
 * a directory others may write. Nothing changes it afterwards (no permission bits). */
static mode_t made_mode(long mode) { return (mode_t)mode & 07777 & ~(mode_t)022; }

static node *make(enum kind kind, mode_t mode) {
  node *made = calloc(1, sizeof(*made));
  if (made == NULL) return NULL;
  made->kind = kind;
  made->mode = mode;
  made->inode = ++last_inode;
  made->access = made->modification = made->change = now();
  if (kind == FILE_NODE) made->file.version = ++last_version;
  return made;
}

/* Frees the blocks past the first `kept` bytes, including any a failed reserve added. */
static void release_blocks(node *file, size_t kept) {
  const size_t kept_blocks = (kept + BLOCK - 1) / BLOCK;
  while (file->file.count > kept_blocks) {
    file_bytes -= file->file.last;
    free(file->file.blocks[--file->file.count]);
    /* The blocks before the last are whole. */
    file->file.last = BLOCK;
  }
  if (file->file.count == 0) {
    free(file->file.blocks);
    file->file.blocks = NULL;
    file->file.last = 0;
  }
}

static void destroy(node *gone) {
  if (gone->kind == FILE_NODE) release_blocks(gone, 0);
  else if (gone->kind == DIRECTORY) {
    free(gone->directory.order);
    free(gone->directory.buckets);
  } else if (gone->kind == LINK) free(gone->link.target);
  else if (gone->kind == INPUT) free(gone->input.window);
  free(gone);
}

/* A node goes when it has no name, no open description and no directory whose ".." it is; its
 * own parent may go with it. */
static void unreferenced(node *gone) {
  while (gone != NULL && gone != root && gone->named == NULL && gone->opens == 0 && gone->children == 0) {
    node *parent = gone->parent;
    destroy(gone);
    if (parent != NULL) parent->children--;
    gone = parent;
  }
}

/* The names in /dev are the kernel's, which opens the directory's mode while it makes one
 * (dolly_kernel_make_device): a program that writes its output beside /dev/null and renames it
 * over the device would take it from every other. */
static int fixed_names(const node *directory) { return directory == devices && (directory->mode & S_IWUSR) == 0; }

/* ---- Directories ---- */

static entry *lookup(const node *directory, const char *name, size_t length) {
  if (directory->directory.bucket_count == 0) return NULL;
  const uint32_t wanted = hash(name, length);
  for (entry *found = directory->directory.buckets[wanted & (directory->directory.bucket_count - 1)];
       found != NULL; found = found->chain) {
    if (found->hash == wanted && found->length == length && memcmp(found->name, name, length) == 0) return found;
  }
  return NULL;
}

static int rehash(node *directory, size_t count) {
  entry **buckets = calloc(count, sizeof(*buckets));
  if (buckets == NULL) return -ENOMEM;
  for (size_t slot = 0; slot < directory->directory.used; ++slot) {
    entry *each = directory->directory.order[slot];
    if (each == NULL) continue;
    each->chain = buckets[each->hash & (count - 1)];
    buckets[each->hash & (count - 1)] = each;
  }
  free(directory->directory.buckets);
  directory->directory.buckets = buckets;
  directory->directory.bucket_count = count;
  return 0;
}

/* Closes the gaps removals left in the order, while no description reads it by position. */
static void compact(node *directory) {
  size_t kept = 0;
  for (size_t slot = 0; slot < directory->directory.used; ++slot) {
    entry *each = directory->directory.order[slot];
    if (each == NULL) continue;
    each->slot = kept;
    directory->directory.order[kept++] = each;
  }
  directory->directory.used = kept;
}

static int insert(node *directory, const char *name, size_t length, node *child) {
  if (directory != root && directory->named == NULL) return -ENOENT;
  if (fixed_names(directory)) return -EACCES;
  if (directory->directory.used - directory->directory.live > directory->directory.live + 64 &&
      directory->opens == 0) compact(directory);
  if (directory->directory.used == directory->directory.capacity) {
    const size_t capacity = directory->directory.capacity ? 2 * directory->directory.capacity : 8;
    entry **order = realloc(directory->directory.order, capacity * sizeof(*order));
    if (order == NULL) return -ENOMEM;
    directory->directory.order = order;
    directory->directory.capacity = capacity;
  }
  if (directory->directory.live + 1 > directory->directory.bucket_count &&
      rehash(directory, directory->directory.bucket_count ? 2 * directory->directory.bucket_count : 8) != 0)
    return -ENOMEM;
  entry *made = malloc(sizeof(*made) + length + 1);
  if (made == NULL) return -ENOMEM;
  made->node = child;
  made->hash = hash(name, length);
  made->length = (uint32_t)length;
  memcpy(made->name, name, length);
  made->name[length] = 0;
  made->slot = directory->directory.used;
  made->chain = directory->directory.buckets[made->hash & (directory->directory.bucket_count - 1)];
  directory->directory.buckets[made->hash & (directory->directory.bucket_count - 1)] = made;
  directory->directory.order[directory->directory.used++] = made;
  directory->directory.live++;
  child->named = made;
  if (child->kind == DIRECTORY && child->parent != directory) {
    node *previous = child->parent;
    child->parent = directory;
    directory->children++;
    if (previous != NULL) previous->children--;
  }
  modified(directory);
  return 0;
}

/* Takes an entry out of its directory; its node keeps living while open. */
static void take(node *directory, entry *gone) {
  entry **link = &directory->directory.buckets[gone->hash & (directory->directory.bucket_count - 1)];
  while (*link != gone) link = &(*link)->chain;
  *link = gone->chain;
  directory->directory.order[gone->slot] = NULL;
  directory->directory.live--;
  gone->node->named = NULL;
  modified(directory);
  free(gone);
}

/* ---- Paths ---- */

typedef struct {
  node *parent;     /* the directory the last name is in */
  node *node;       /* what the path names, NULL when its last name is missing */
  const char *name; /* the last name (not terminated), in buffer */
  size_t length;
  int dot;          /* the last name is "." or "..", or the path is "/" */
  int slash;        /* the path ends in a slash */
  char buffer[2][PATH_MAX];
} walk;

/* How a walk treats a symbolic link its path ends in: as the link, unless a slash follows it; as
 * what it names; or as the link even then (the calls that remove or move a name). */
enum { LAST_LINK, FOLLOW_LAST, NAME_ONLY };

/* Walks PATH from START, following symbolic links on the way, and the last one as FOLLOW says
 * (at most 40 in all). */
static int walk_path(node *start, const char *path, int follow, walk *walked) {
  const size_t size = strnlen(path, PATH_MAX);
  if (size == 0) return -ENOENT;
  if (size == PATH_MAX) return -ENAMETOOLONG;
  int current = 0, links = 0;
  memcpy(walked->buffer[0], path, size + 1);
  const char *at = walked->buffer[0];
  node *directory = *at == '/' ? root : start;
  for (;;) {
    while (*at == '/') ++at;
    if (*at == 0) {
      walked->parent = directory->parent;
      walked->node = directory;
      walked->name = ".";
      walked->length = 1;
      walked->dot = walked->slash = 1;
      return 0;
    }
    const char *name = at;
    while (*at != 0 && *at != '/') ++at;
    const size_t length = (size_t)(at - name);
    const char *rest = at;
    while (*rest == '/') ++rest;
    const int last = *rest == 0, slash = last && *at == '/';
    if (length > NAME_MAX) return -ENAMETOOLONG;
    if (directory->kind != DIRECTORY) return -ENOTDIR;
    node *child;
    int dot = 0;
    if (length == 1 && name[0] == '.') child = directory, dot = 1;
    else if (length == 2 && name[0] == '.' && name[1] == '.') child = directory->parent, dot = 1;
    else {
      entry *found = lookup(directory, name, length);
      child = found ? found->node : NULL;
    }
    if (child != NULL && child->kind == LINK && (!last || follow == FOLLOW_LAST || (slash && follow != NAME_ONLY))) {
      if (++links > LINKS) return -ELOOP;
      char *next = walked->buffer[current ^ 1];
      const size_t rest_length = strlen(rest);
      if (child->link.length + 1 + rest_length + (size_t)slash >= PATH_MAX) return -ENAMETOOLONG;
      memcpy(next, child->link.target, child->link.length);
      size_t end = child->link.length;
      if (rest_length != 0 || slash) next[end++] = '/';
      memcpy(next + end, rest, rest_length + 1);
      current ^= 1;
      at = next;
      if (*at == '/') directory = root;
      continue;
    }
    if (!last) {
      if (child == NULL) return -ENOENT;
      if (child->kind != DIRECTORY) return -ENOTDIR;
      directory = child;
      at = rest;
      continue;
    }
    walked->parent = directory;
    walked->node = child;
    walked->name = name;
    walked->length = length;
    walked->dot = dot;
    walked->slash = slash;
    return 0;
  }
}

static description *described(long number) {
  return number >= 0 && (size_t)number < table_size ? table[number].open : NULL;
}

/* The directory a path is walked from: the working directory, or the one DIRECTORY reads. */
static int start_of(long directory, const char *path, node **start) {
  if (path != NULL && path[0] == '/') {
    *start = root;
    return 0;
  }
  if (directory == AT_FDCWD) {
    *start = working;
    return 0;
  }
  description *open = described(directory);
  if (open == NULL) return -EBADF;
  if (open->node->kind != DIRECTORY) return -ENOTDIR;
  *start = open->node;
  return 0;
}

static int walk_at(long directory, const char *path, int follow, walk *walked) {
  node *start;
  const int status = start_of(directory, path, &start);
  return status != 0 ? status : walk_path(start, path, follow, walked);
}

/* What PATH names, or the node DIRECTORY reads when it is empty and EMPTY_PATH allows that. */
static int named_at(long directory, const char *path, int follow, int empty_path, node **found, walk *walked) {
  if (path != NULL && path[0] == 0 && empty_path) {
    if (directory == AT_FDCWD) {
      *found = working;
      return 0;
    }
    description *open = described(directory);
    if (open == NULL) return -EBADF;
    *found = open->node;
    return 0;
  }
  const int status = walk_at(directory, path, follow, walked);
  if (status != 0) return status;
  if (walked->node == NULL) return -ENOENT;
  if (walked->slash && walked->node->kind != DIRECTORY) return -ENOTDIR;
  *found = walked->node;
  return 0;
}

/* ---- File bytes ---- */

static size_t capacity_of(const node *file) {
  return file->file.count == 0 ? 0 : (file->file.count - 1) * (size_t)BLOCK + file->file.last;
}

/* Whether memory has `growth` more bytes and the reserve to give: what the break has not
 * reached, and what malloc holds free below it. */
static int fits(size_t growth) {
  const size_t used = *dolly_kernel_heap_break() - dolly_kernel_malloc_free();
  return used <= dolly_kernel_memory_maximum - reserve_bytes &&
      growth <= dolly_kernel_memory_maximum - reserve_bytes - used;
}

static int reserve(node *file, size_t wanted) {
  /* A growth of many blocks that cannot fit is refused before it takes any: allocating until
   * memory ran out left kernel memory at its maximum, which never shrinks, and Chrome then
   * collects garbage at every system call. */
  if (wanted > capacity_of(file) + BLOCK && !fits(wanted - capacity_of(file))) return 0;
  while (capacity_of(file) < wanted) {
    if (file->file.count == 0 || file->file.last == BLOCK) {
      uint8_t **blocks = realloc(file->file.blocks, (file->file.count + 1) * sizeof(*blocks));
      if (blocks == NULL) return 0;
      file->file.blocks = blocks;
      blocks[file->file.count++] = NULL;
      file->file.last = 0;
    }
    const size_t start = (file->file.count - 1) * (size_t)BLOCK;
    size_t grown = wanted - start > 2 * file->file.last ? wanted - start : 2 * file->file.last;
    if (grown > BLOCK) grown = BLOCK;
    if (!fits(grown - file->file.last)) return 0;
    void *block = realloc(file->file.blocks[file->file.count - 1], grown);
    if (block == NULL) return 0;
    file->file.blocks[file->file.count - 1] = block;
    file_bytes += grown - file->file.last;
    file->file.last = grown;
  }
  return 1;
}

/* Copies between BYTES and the file's [offset, offset + length): into the file when WRITE. */
static void copy_range(node *file, size_t offset, uint8_t *bytes, size_t length, int write) {
  while (length != 0) {
    const size_t within = offset % BLOCK, count = length < BLOCK - within ? length : BLOCK - within;
    uint8_t *block = file->file.blocks[offset / BLOCK] + within;
    if (bytes == NULL) memset(block, 0, count);
    else if (write) memcpy(block, bytes, count);
    else memcpy(bytes, block, count);
    if (bytes != NULL) bytes += count;
    offset += count;
    length -= count;
  }
}

/* Extends the file to `end` with [size, zeroed_end) zeroed, or fails with ENOSPC. */
static int grow(node *file, size_t end, size_t zeroed_end) {
  if (!reserve(file, end)) {
    release_blocks(file, file->file.size);
    return -ENOSPC;
  }
  copy_range(file, file->file.size, NULL, zeroed_end - file->file.size, 1);
  file->file.size = end;
  return 0;
}

static int resize(node *changed, uint64_t size) {
  if (changed->kind == INPUT) {
    /* An input image is shortened, as the engine shortens a snapshot it moves files out of;
     * it does not grow. */
    if (size > changed->input.size) return -EROFS;
    changed->input.size = size;
    return 0;
  }
  if (changed->kind == DIRECTORY) return -EISDIR;
  if (changed->kind != FILE_NODE) return -EINVAL;
  changed->file.version = ++last_version;
  modified(changed);
  if (size > changed->file.size) return grow(changed, size, size);
  release_blocks(changed, size);
  changed->file.size = size;
  return 0;
}

static int fill_window(node *input, size_t start) {
  input->input.length = 0;
  if (input->input.window == NULL && (input->input.window = malloc(WINDOW)) == NULL) return -ENOMEM;
  const size_t length = input->input.size - start < WINDOW ? input->input.size - start : WINDOW;
  const int status = dolly_build_input_read(input->input.image, start, input->input.window, length);
  if (status != 0) return status;
  input->input.start = start;
  input->input.length = length;
  return 0;
}

static long read_node(node *read, uint8_t *bytes, size_t length, uint64_t offset) {
  switch (read->kind) {
  case DIRECTORY:
    return -EISDIR;
  case FILE_NODE:
    if (offset >= read->file.size) return 0;
    if (length > read->file.size - offset) length = read->file.size - offset;
    copy_range(read, offset, bytes, length, 0);
    return (long)length;
  case INPUT:
    if (offset >= read->input.size) return 0;
    if (length > read->input.size - offset) length = read->input.size - offset;
    for (size_t done = 0; done < length;) {
      const size_t at = offset + done;
      if (at < read->input.start || at >= read->input.start + read->input.length) {
        const int status = fill_window(read, at - at % WINDOW);
        if (status != 0) return status;
      }
      size_t count = read->input.start + read->input.length - at;
      if (count > length - done) count = length - done;
      memcpy(bytes + done, read->input.window + (at - read->input.start), count);
      done += count;
    }
    return (long)length;
  case DEVICE:
    if (read->device == ZERO) {
      memset(bytes, 0, length);
      return (long)length;
    }
    if (read->device == RANDOM) {
      for (size_t done = 0; done < length;) {
        const ssize_t got = getrandom(bytes + done, length - done > 65536 ? 65536 : length - done, 0);
        if (got < 0) return -errno;
        done += (size_t)got;
      }
      return (long)length;
    }
    /* The kernel reads the terminal's input for processes itself (process-kernel.c). */
    return 0;
  default:
    return -EINVAL;
  }
}

static long write_node(node *written, const uint8_t *bytes, size_t length, uint64_t offset) {
  switch (written->kind) {
  case DIRECTORY:
    return -EISDIR;
  case INPUT:
    return -EROFS;
  case FILE_NODE: {
    if (length == 0) return 0;
    if (offset > SIZE_MAX - length) return -EFBIG;
    written->file.version = ++last_version;
    modified(written);
    const size_t end = offset + length;
    if (end > written->file.size) {
      const int status = grow(written, end, offset > written->file.size ? offset : written->file.size);
      if (status != 0) return status;
    }
    copy_range(written, offset, (uint8_t *)bytes, length, 1);
    return (long)length;
  }
  case DEVICE:
    if (written->device == TERMINAL) {
      const int status = dolly_kernel_terminal_write(bytes, length);
      return status < 0 ? status : (long)length;
    }
    if (written->device == BOOT_TEXT) {
      const int status = dolly_bootstrap_write_bytes(bytes, length);
      return status < 0 ? status : (long)length;
    }
    return (long)length;
  default:
    return -EINVAL;
  }
}

static size_t size_of(const node *named) {
  switch (named->kind) {
  case FILE_NODE: return named->file.size;
  case DIRECTORY: return 4096;
  case LINK: return named->link.length;
  case INPUT: return named->input.size;
  default: return 0;
  }
}

static int seekable(const node *named) { return !(named->kind == DEVICE && named->device >= STANDARD_INPUT); }

/* ---- Descriptors ---- */

static long install(description *open, int close_on_exec, long lowest) {
  size_t number = lowest < 0 ? 0 : (size_t)lowest;
  while (number < table_size && table[number].open != NULL) ++number;
  if (number >= table_size) {
    size_t size = table_size ? table_size : 64;
    while (size <= number) size *= 2;
    descriptor *grown = realloc(table, size * sizeof(*grown));
    if (grown == NULL) return -ENOMEM;
    memset(grown + table_size, 0, (size - table_size) * sizeof(*grown));
    table = grown;
    table_size = size;
  }
  table[number].open = open;
  table[number].close_on_exec = close_on_exec;
  open->references++;
  return (long)number;
}

static void drop(description *open) {
  if (--open->references != 0) return;
  node *opened = open->node;
  opened->opens--;
  if (opened->kind == INPUT && opened->opens == 0) {
    /* The window is a cache: a file nobody reads holds none. */
    free(opened->input.window);
    opened->input.window = NULL;
    opened->input.length = 0;
  }
  free(open);
  unreferenced(opened);
}

static int readable(const description *open) {
  return (open->flags & O_PATH) == 0 && (open->flags & O_ACCMODE) != O_WRONLY;
}
static int writable(const description *open) {
  return (open->flags & O_PATH) == 0 && (open->flags & O_ACCMODE) != O_RDONLY;
}

/* ---- The system calls ---- */

long __dolly_sys_openat(long directory, long path_address, long flags, long mode) {
  const char *path = (const char *)path_address;
  /* The descriptor first: out of memory, no file is made or emptied. */
  description *open = calloc(1, sizeof(*open));
  if (open == NULL) return -ENOMEM;
  const long number = install(open, (flags & O_CLOEXEC) != 0, 0);
  walk *walked = number < 0 ? NULL : malloc(sizeof(*walked));
  if (walked == NULL) {
    if (number >= 0) table[number].open = NULL;
    free(open);
    return -ENOMEM;
  }
  const int create = (flags & O_CREAT) != 0, exclusive = create && (flags & O_EXCL) != 0;
  long result = walk_at(directory, path, !exclusive && (flags & O_NOFOLLOW) == 0, walked);
  node *opened = walked->node;
  if (result == 0 && opened == NULL) {
    if (!create) result = -ENOENT;
    else if (walked->slash) result = -EISDIR;
    else if ((opened = make(FILE_NODE, S_IFREG | made_mode(mode))) == NULL) result = -ENOMEM;
    else if ((result = insert(walked->parent, walked->name, walked->length, opened)) != 0) {
      destroy(opened);
      opened = NULL;
    }
  } else if (result == 0) {
    if (exclusive) result = -EEXIST;
    else if (opened->kind == LINK) result = (flags & O_PATH) != 0 ? 0 : -ELOOP;
    else if (walked->slash && opened->kind != DIRECTORY) result = -ENOTDIR;
    else if ((flags & O_DIRECTORY) != 0 && opened->kind != DIRECTORY) result = -ENOTDIR;
    else if (opened->kind == DIRECTORY && (flags & O_PATH) == 0 &&
             ((flags & O_ACCMODE) != O_RDONLY || create)) result = -EISDIR;
    else if ((flags & O_TRUNC) != 0 && (flags & O_ACCMODE) != O_RDONLY && (flags & O_PATH) == 0 &&
             (opened->kind == FILE_NODE || opened->kind == INPUT)) result = resize(opened, 0);
  }
  free(walked);
  if (result != 0) {
    table[number].open = NULL;
    free(open);
    return result;
  }
  open->node = opened;
  open->flags = (int)flags & ~(O_CREAT | O_EXCL | O_NOCTTY | O_TRUNC | O_CLOEXEC);
  opened->opens++;
  return number;
}

long __dolly_sys_close(long number) {
  description *open = described(number);
  if (open == NULL) return -EBADF;
  table[number].open = NULL;
  drop(open);
  return 0;
}

static long read_at(long number, uint8_t *bytes, size_t length, int64_t offset) {
  description *open = described(number);
  if (open == NULL || !readable(open)) return -EBADF;
  if (offset >= 0 && !seekable(open->node)) return -ESPIPE;
  const long count = read_node(open->node, bytes, length, offset >= 0 ? (uint64_t)offset : open->offset);
  if (count > 0 && offset < 0 && seekable(open->node)) open->offset += (uint64_t)count;
  return count;
}

static long write_at(long number, const uint8_t *bytes, size_t length, int64_t offset) {
  description *open = described(number);
  if (open == NULL || !writable(open)) return -EBADF;
  if (offset >= 0 && !seekable(open->node)) return -ESPIPE;
  uint64_t at = offset >= 0 ? (uint64_t)offset : open->offset;
  if (offset < 0 && (open->flags & O_APPEND) != 0) at = size_of(open->node);
  const long count = write_node(open->node, bytes, length, at);
  if (count > 0 && offset < 0 && seekable(open->node)) open->offset = at + (uint64_t)count;
  return count;
}

static long vectors(long number, const struct iovec *vector, long count, int64_t offset, int write) {
  if (count < 0 || count > IOV_MAX) return -EINVAL;
  long total = 0;
  for (long index = 0; index < count; ++index) {
    if (vector[index].iov_len == 0) continue;
    const long done = write ? write_at(number, vector[index].iov_base, vector[index].iov_len, offset)
                            : read_at(number, vector[index].iov_base, vector[index].iov_len, offset);
    if (done < 0) return total != 0 ? total : done;
    total += done;
    if (offset >= 0) offset += done;
    if ((size_t)done < vector[index].iov_len) break;
  }
  return total;
}

long __dolly_sys_read(long number, long bytes, long length) { return read_at(number, (uint8_t *)bytes, (size_t)length, -1); }
long __dolly_sys_write(long number, long bytes, long length) {
  return write_at(number, (const uint8_t *)bytes, (size_t)length, -1);
}
long __dolly_sys_pread64(long number, long bytes, long length, long offset) {
  return offset < 0 ? -EINVAL : read_at(number, (uint8_t *)bytes, (size_t)length, offset);
}
long __dolly_sys_pwrite64(long number, long bytes, long length, long offset) {
  return offset < 0 ? -EINVAL : write_at(number, (const uint8_t *)bytes, (size_t)length, offset);
}
long __dolly_sys_readv(long number, long vector, long count) { return vectors(number, (const struct iovec *)vector, count, -1, 0); }
long __dolly_sys_writev(long number, long vector, long count) { return vectors(number, (const struct iovec *)vector, count, -1, 1); }
long __dolly_sys_preadv(long number, long vector, long count, long offset, long high) {
  (void)high;
  return offset < 0 ? -EINVAL : vectors(number, (const struct iovec *)vector, count, offset, 0);
}
long __dolly_sys_pwritev(long number, long vector, long count, long offset, long high) {
  (void)high;
  return offset < 0 ? -EINVAL : vectors(number, (const struct iovec *)vector, count, offset, 1);
}

long __dolly_sys_lseek(long number, long offset, long whence) {
  description *open = described(number);
  if (open == NULL) return -EBADF;
  if (!seekable(open->node)) return -ESPIPE;
  int64_t base;
  switch (whence) {
  case SEEK_SET: base = 0; break;
  case SEEK_CUR: base = (int64_t)open->offset; break;
  case SEEK_END: base = (int64_t)size_of(open->node); break;
  default: return -EINVAL;
  }
  if ((offset > 0 && base > INT64_MAX - offset) || base + offset < 0) return -EINVAL;
  open->offset = (uint64_t)(base + offset);
  return (long)open->offset;
}

static void fill(const node *named, struct kstat *metadata) {
  memset(metadata, 0, sizeof(*metadata));
  metadata->st_dev = 1;
  metadata->st_ino = named->inode;
  metadata->st_mode = named->mode;
  metadata->st_nlink = 1;
  metadata->st_size = (off_t)size_of(named);
  metadata->st_blksize = 4096;
  metadata->st_blocks = (metadata->st_size + 511) / 512;
  metadata->st_atime_sec = named->access.tv_sec;
  metadata->st_atime_nsec = named->access.tv_nsec;
  metadata->st_mtime_sec = named->modification.tv_sec;
  metadata->st_mtime_nsec = named->modification.tv_nsec;
  metadata->st_ctime_sec = named->change.tv_sec;
  metadata->st_ctime_nsec = named->change.tv_nsec;
}

long __dolly_sys_fstat(long number, long metadata) {
  description *open = described(number);
  if (open == NULL) return -EBADF;
  fill(open->node, (struct kstat *)metadata);
  return 0;
}

long __dolly_sys_newfstatat(long directory, long path, long metadata, long flags) {
  if (flags & ~(AT_SYMLINK_NOFOLLOW | AT_NO_AUTOMOUNT | AT_EMPTY_PATH)) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  const int status = named_at(directory, (const char *)path, (flags & AT_SYMLINK_NOFOLLOW) == 0,
                              (flags & AT_EMPTY_PATH) != 0, &found, walked);
  free(walked);
  if (status == 0) fill(found, (struct kstat *)metadata);
  return status;
}

long __dolly_sys_ftruncate(long number, long size) {
  description *open = described(number);
  if (open == NULL) return -EBADF;
  if (size < 0 || !writable(open)) return -EINVAL;
  return resize(open->node, (uint64_t)size);
}

long __dolly_sys_truncate(long path, long size) {
  if (size < 0) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  long status = named_at(AT_FDCWD, (const char *)path, 1, 0, &found, walked);
  free(walked);
  return status != 0 ? status : resize(found, (uint64_t)size);
}

long __dolly_sys_fsync(long number) { return described(number) ? 0 : -EBADF; }
long __dolly_sys_fdatasync(long number) { return described(number) ? 0 : -EBADF; }

/* Times: UTIME_NOW, UTIME_OMIT or a time; setting either changes the file's status now, as on
 * Linux. */
long __dolly_sys_utimensat(long directory, long path, long times_address, long flags) {
  if (flags & ~(AT_SYMLINK_NOFOLLOW | AT_EMPTY_PATH)) return -EINVAL;
  const struct timespec *times = (const struct timespec *)times_address;
  node *found;
  if (path == 0) {
    description *open = described(directory);
    if (open == NULL) return -EBADF;
    found = open->node;
  } else {
    walk *walked = malloc(sizeof(*walked));
    if (walked == NULL) return -ENOMEM;
    const int status = named_at(directory, (const char *)path, (flags & AT_SYMLINK_NOFOLLOW) == 0,
                                (flags & AT_EMPTY_PATH) != 0, &found, walked);
    free(walked);
    if (status != 0) return status;
  }
  const struct timespec current = now();
  for (int which = 0; which < 2; ++which) {
    const struct timespec *wanted = times ? &times[which] : &current;
    if (wanted->tv_nsec != UTIME_OMIT && wanted->tv_nsec != UTIME_NOW &&
        (wanted->tv_nsec < 0 || wanted->tv_nsec >= 1000000000)) return -EINVAL;
  }
  int set = 0;
  for (int which = 0; which < 2; ++which) {
    const struct timespec *wanted = times ? &times[which] : &current;
    if (wanted->tv_nsec == UTIME_OMIT) continue;
    *(which == 0 ? &found->access : &found->modification) = wanted->tv_nsec == UTIME_NOW ? current : *wanted;
    set = 1;
  }
  if (set) found->change = current;
  return 0;
}

long __dolly_sys_dup(long number) {
  description *open = described(number);
  return open == NULL ? -EBADF : install(open, 0, 0);
}

long __dolly_sys_dup3(long from, long to, long flags) {
  description *open = described(from);
  if (open == NULL) return -EBADF;
  if (from == to || (flags & ~O_CLOEXEC) != 0 || to < 0 || to > INT_MAX) return -EINVAL;
  if ((size_t)to < table_size && table[to].open != NULL) (void)__dolly_sys_close(to);
  const long installed = install(open, (flags & O_CLOEXEC) != 0, to);
  return installed == to || installed < 0 ? installed : -EBADF;
}

long __dolly_sys_fcntl(long number, long command, long argument) {
  description *open = described(number);
  if (open == NULL) return -EBADF;
  switch (command) {
  case F_DUPFD:
  case F_DUPFD_CLOEXEC:
    return argument < 0 ? -EINVAL : install(open, command == F_DUPFD_CLOEXEC, argument);
  case F_GETFD:
    return table[number].close_on_exec ? FD_CLOEXEC : 0;
  case F_SETFD:
    table[number].close_on_exec = (argument & FD_CLOEXEC) != 0;
    return 0;
  case F_GETFL:
    return open->flags;
  case F_SETFL:
    open->flags = (open->flags & ~(O_APPEND | O_NONBLOCK)) | ((int)argument & (O_APPEND | O_NONBLOCK));
    return 0;
  default:
    return -EINVAL;
  }
}

/* Entries as Linux's getdents64 gives them: ".", "..", then the directory's in order; the
 * description's offset is the next one's position. */
long __dolly_sys_getdents64(long number, long buffer, long size) {
  description *open = described(number);
  if (open == NULL) return -EBADF;
  node *directory = open->node;
  if (directory->kind != DIRECTORY) return -ENOTDIR;
  char *out = (char *)buffer;
  size_t written = 0;
  for (;;) {
    const uint64_t position = open->offset;
    const char *name;
    size_t length;
    const node *named;
    if (position == 0) named = directory, name = ".", length = 1;
    else if (position == 1) named = directory->parent, name = "..", length = 2;
    else {
      size_t slot = (size_t)position - 2;
      while (slot < directory->directory.used && directory->directory.order[slot] == NULL) ++slot;
      if (slot >= directory->directory.used) break;
      open->offset = slot + 2;
      const entry *found = directory->directory.order[slot];
      named = found->node, name = found->name, length = found->length;
    }
    const size_t record = (offsetof(struct dirent, d_name) + length + 1 + 7) & ~(size_t)7;
    if (written + record > (size_t)size) {
      if (written == 0) return -EINVAL;
      break;
    }
    struct dirent *each = (struct dirent *)(out + written);
    each->d_ino = named->inode;
    each->d_off = (off_t)open->offset + 1;
    each->d_reclen = (unsigned short)record;
    each->d_type = S_ISDIR(named->mode) ? DT_DIR : S_ISLNK(named->mode) ? DT_LNK
        : S_ISCHR(named->mode) ? DT_CHR : DT_REG;
    memcpy(each->d_name, name, length);
    each->d_name[length] = 0;
    written += record;
    open->offset++;
  }
  return (long)written;
}

long __dolly_sys_mkdirat(long directory, long path, long mode) {
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  long status = walk_at(directory, (const char *)path, NAME_ONLY, walked);
  node *made = NULL;
  if (status == 0 && walked->node != NULL) status = -EEXIST;
  else if (status == 0 && (made = make(DIRECTORY, S_IFDIR | made_mode(mode))) == NULL) status = -ENOMEM;
  else if (status == 0 && (status = insert(walked->parent, walked->name, walked->length, made)) != 0) destroy(made);
  free(walked);
  return status;
}

static int inside(const node *directory, const node *ancestor) {
  for (; directory != root; directory = directory->parent)
    if (directory == ancestor) return 1;
  return ancestor == root;
}

long __dolly_sys_unlinkat(long directory, long path, long flags) {
  if (flags & ~AT_REMOVEDIR) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  long status = walk_at(directory, (const char *)path, NAME_ONLY, walked);
  node *gone = walked->node;
  if (status == 0 && gone == NULL) status = -ENOENT;
  else if (status == 0 && (flags & AT_REMOVEDIR) != 0) {
    if (gone->kind != DIRECTORY) status = -ENOTDIR;
    else if (walked->dot) status = walked->length == 1 ? -EINVAL : -ENOTEMPTY;
    else if (gone == root) status = -EBUSY;
    else if (gone->directory.live != 0) status = -ENOTEMPTY;
  } else if (status == 0) {
    if (gone->kind == DIRECTORY) status = -EISDIR;
    else if (walked->slash) status = -ENOTDIR;
  }
  if (status == 0 && gone == devices) status = -EBUSY;
  else if (status == 0 && fixed_names(walked->parent)) status = -EACCES;
  if (status == 0) {
    take(walked->parent, gone->named);
    gone->change = now();
    unreferenced(gone);
  }
  free(walked);
  return status;
}

long __dolly_sys_renameat2(long from_directory, long from_path, long to_directory, long to_path, long flags) {
  if (flags & ~RENAME_NOREPLACE) return -EINVAL;
  walk *from = malloc(2 * sizeof(*from));
  if (from == NULL) return -ENOMEM;
  walk *to = from + 1;
  long status = walk_at(from_directory, (const char *)from_path, NAME_ONLY, from);
  if (status == 0) status = walk_at(to_directory, (const char *)to_path, NAME_ONLY, to);
  node *moved = from->node, *replaced = status == 0 ? to->node : NULL;
  if (status != 0) {
  } else if (moved == NULL) status = -ENOENT;
  else if (from->dot || to->dot) status = -EINVAL;
  else if ((from->slash || to->slash) && moved->kind != DIRECTORY) status = -ENOTDIR;
  else if (to->slash && replaced != NULL && replaced->kind != DIRECTORY) status = -ENOTDIR;
  else if (moved == replaced) status = 0;
  else if (replaced != NULL && (flags & RENAME_NOREPLACE) != 0) status = -EEXIST;
  else if (moved == devices || replaced == devices) status = -EBUSY;
  else if (fixed_names(from->parent)) status = -EACCES;
  else if (moved->kind == DIRECTORY && inside(to->parent, moved)) status = -EINVAL;
  else if (replaced != NULL && moved->kind == DIRECTORY && replaced->kind != DIRECTORY) status = -ENOTDIR;
  else if (replaced != NULL && moved->kind != DIRECTORY && replaced->kind == DIRECTORY) status = -EISDIR;
  else if (replaced != NULL && replaced->kind == DIRECTORY && replaced->directory.live != 0) status = -ENOTEMPTY;
  if (status == 0 && moved != replaced) {
    /* The new name first: a failed allocation leaves both files their old ones. */
    entry *old_name = moved->named;
    status = insert(to->parent, to->name, to->length, moved);
    if (status == 0) {
      entry *new_name = moved->named;
      if (replaced != NULL) {
        take(to->parent, replaced->named);
        replaced->change = now();
        unreferenced(replaced);
      }
      take(from->parent, old_name);
      moved->named = new_name;
      moved->change = now();
    }
  }
  free(from);
  return status;
}

long __dolly_sys_linkat(long from_directory, long from_path, long to_directory, long to_path, long flags) {
  if (flags & ~(AT_SYMLINK_FOLLOW | AT_EMPTY_PATH)) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  long status = named_at(from_directory, (const char *)from_path, (flags & AT_SYMLINK_FOLLOW) != 0,
                         (flags & AT_EMPTY_PATH) != 0, &found, walked);
  if (status == 0) status = walk_at(to_directory, (const char *)to_path, 0, walked);
  /* An image's records have no link kind, so a file has one name. */
  if (status == 0) status = walked->node != NULL ? -EEXIST : -EPERM;
  free(walked);
  return status;
}

long __dolly_sys_symlinkat(long target_address, long directory, long path) {
  const char *target = (const char *)target_address;
  const size_t length = strnlen(target, PATH_MAX);
  if (length == 0) return -ENOENT;
  if (length == PATH_MAX) return -ENAMETOOLONG;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  long status = walk_at(directory, (const char *)path, NAME_ONLY, walked);
  node *made = NULL;
  if (status == 0 && walked->node != NULL) status = -EEXIST;
  else if (status == 0 && walked->slash) status = -ENOENT;
  else if (status == 0 && ((made = make(LINK, S_IFLNK | 0777)) == NULL || (made->link.target = malloc(length + 1)) == NULL))
    status = -ENOMEM;
  if (status == 0) {
    memcpy(made->link.target, target, length + 1);
    made->link.length = length;
    status = insert(walked->parent, walked->name, walked->length, made);
  }
  if (status != 0 && made != NULL) destroy(made);
  free(walked);
  return status;
}

long __dolly_sys_readlinkat(long directory, long path, long bytes, long size) {
  if (size <= 0) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  long status = named_at(directory, (const char *)path, 0, 1, &found, walked);
  free(walked);
  if (status != 0) return status;
  if (found->kind != LINK) return -EINVAL;
  const size_t count = found->link.length < (size_t)size ? found->link.length : (size_t)size;
  memcpy((char *)bytes, found->link.target, count);
  return (long)count;
}

/* No permission bits: what exists may be read, written and run. */
long __dolly_sys_faccessat2(long directory, long path, long mode, long flags) {
  if (mode & ~(R_OK | W_OK | X_OK)) return -EINVAL;
  if (flags & ~(AT_SYMLINK_NOFOLLOW | AT_EACCESS | AT_EMPTY_PATH)) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  const int status = named_at(directory, (const char *)path, (flags & AT_SYMLINK_NOFOLLOW) == 0,
                              (flags & AT_EMPTY_PATH) != 0, &found, walked);
  free(walked);
  return status;
}
long __dolly_sys_faccessat(long directory, long path, long mode) { return __dolly_sys_faccessat2(directory, path, mode, 0); }

/* A mode is kept as the kernel sets it, as an image's records give it (fs-record.h); processes
 * change none (no permission bits). */
static long set_mode(node *changed, long mode) {
  changed->mode = (changed->mode & S_IFMT) | ((mode_t)mode & 07777);
  changed->change = now();
  return 0;
}
long __dolly_sys_fchmod(long number, long mode) {
  description *open = described(number);
  return open == NULL ? -EBADF : set_mode(open->node, mode);
}
long __dolly_sys_fchmodat2(long directory, long path, long mode, long flags) {
  if (flags & ~(AT_SYMLINK_NOFOLLOW | AT_EMPTY_PATH)) return -EINVAL;
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  long status = named_at(directory, (const char *)path, (flags & AT_SYMLINK_NOFOLLOW) == 0,
                         (flags & AT_EMPTY_PATH) != 0, &found, walked);
  free(walked);
  return status != 0 ? status : set_mode(found, mode);
}
long __dolly_sys_fchmodat(long directory, long path, long mode) { return __dolly_sys_fchmodat2(directory, path, mode, 0); }

static long change_directory(node *directory) {
  if (directory->kind != DIRECTORY) return -ENOTDIR;
  directory->opens++;
  node *previous = working;
  working = directory;
  previous->opens--;
  unreferenced(previous);
  return 0;
}
long __dolly_sys_chdir(long path) {
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  long status = named_at(AT_FDCWD, (const char *)path, 1, 0, &found, walked);
  free(walked);
  return status != 0 ? status : change_directory(found);
}
long __dolly_sys_fchdir(long number) {
  description *open = described(number);
  return open == NULL ? -EBADF : change_directory(open->node);
}

/* The working directory's path, built from its names up to the root; Linux's length counts the
 * terminating zero. */
long __dolly_sys_getcwd(long buffer, long size) {
  if (working != root && working->named == NULL) return -ENOENT;
  char *out = (char *)buffer;
  size_t end = PATH_MAX;
  char path[PATH_MAX];
  path[--end] = 0;
  for (const node *directory = working; directory != root; directory = directory->parent) {
    const entry *name = directory->named;
    if (name->length + 1 > end) return -ENAMETOOLONG;
    end -= name->length;
    memcpy(path + end, name->name, name->length);
    path[--end] = '/';
  }
  if (working == root) path[--end] = '/';
  const size_t length = PATH_MAX - end;
  if ((size_t)size < length) return -ERANGE;
  memcpy(out, path + end, length);
  return (long)length;
}

static void fill_statfs(struct statfs *capacity) {
  memset(capacity, 0, sizeof(*capacity));
  capacity->f_type = 0x01021994; /* TMPFS_MAGIC */
  capacity->f_bsize = capacity->f_frsize = 4096;
  capacity->f_blocks = dolly_kernel_memory_maximum / 4096;
  const size_t used = *dolly_kernel_heap_break() - dolly_kernel_malloc_free();
  capacity->f_bfree = capacity->f_bavail = used < dolly_kernel_memory_maximum ? (dolly_kernel_memory_maximum - used) / 4096 : 0;
  capacity->f_files = capacity->f_ffree = 1 << 20;
  capacity->f_namelen = NAME_MAX;
}
long __dolly_sys_statfs(long path, long capacity) {
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  node *found;
  long status = named_at(AT_FDCWD, (const char *)path, 1, 0, &found, walked);
  free(walked);
  if (status == 0) fill_statfs((struct statfs *)capacity);
  return status;
}
long __dolly_sys_fstatfs(long number, long capacity) {
  if (described(number) == NULL) return -EBADF;
  fill_statfs((struct statfs *)capacity);
  return 0;
}

/* Whether a kernel descriptor reads one of the kernel's standard streams or the terminal: isatty
 * for its stdio's buffering. */
int dolly_fs_terminal(long number) {
  const description *open = described(number);
  return open != NULL && open->node->kind == DEVICE && open->node->device >= STANDARD_INPUT;
}

/* ---- The kernel's own ---- */

static node *regular(int number) {
  const description *open = described(number);
  return open != NULL && open->node->kind == FILE_NODE ? open->node : NULL;
}

/* The version of the bytes a kernel descriptor reads, or 0 when it reads no regular file. */
uint64_t dolly_fs_version(int number) {
  const node *file = regular(number);
  return file == NULL ? 0 : file->file.version;
}

/* The address of block `index` of the bytes a kernel descriptor reads (1 MiB each, the last
 * short), or 0 past them or for no regular file: the supervisor copies an executable from its
 * blocks (abi/dolly-supervisor-0.wat). */
uintptr_t dolly_fs_block(int number, uintptr_t index) {
  const node *file = regular(number);
  return file == NULL || index * (size_t)BLOCK >= file->file.size ? 0 : (uintptr_t)file->file.blocks[index];
}

uint64_t dolly_kernel_file_bytes(void) { return file_bytes; }

/* A build's input image (abi/dolly-image-0.wat) at PATH: its bytes stay in the Worker, and reads
 * copy them into kernel memory a window at a time. */
int dolly_fs_input_file(const char *path, uint32_t image, uint64_t size) {
  walk *walked = malloc(sizeof(*walked));
  if (walked == NULL) return -ENOMEM;
  long status = walk_at(AT_FDCWD, path, 0, walked);
  node *made = NULL;
  if (status == 0 && walked->node != NULL) status = -EEXIST;
  else if (status == 0 && (made = make(INPUT, S_IFREG | 0644)) == NULL) status = -ENOMEM;
  if (status == 0) {
    made->input.image = image;
    made->input.size = size;
    if ((status = insert(walked->parent, walked->name, walked->length, made)) != 0) destroy(made);
  }
  free(walked);
  return (int)status;
}

static int mount_device(node *directory, const char *name, enum device device, mode_t mode) {
  node *made = make(DEVICE, S_IFCHR | mode);
  if (made == NULL) return -ENOMEM;
  made->device = (uint8_t)device;
  const int status = insert(directory, name, strlen(name), made);
  if (status != 0) destroy(made);
  return status;
}

/* The root as the kernel starts: /dev with its devices, /tmp, and the kernel's standard streams
 * as its descriptors 0 to 2. */
int dolly_fs_start(void) {
  root = make(DIRECTORY, S_IFDIR | 0777);
  if (root == NULL) return -ENOMEM;
  root->parent = root;
  working = root;
  root->opens = 1;
  node *dev = make(DIRECTORY, S_IFDIR | 0755), *tmp = make(DIRECTORY, S_IFDIR | 0777);
  if (dev == NULL || tmp == NULL || insert(root, "dev", 3, dev) != 0 || insert(root, "tmp", 3, tmp) != 0) return -ENOMEM;
  static const struct { const char *name; enum device device; mode_t mode; } mounts[] = {
    {"null", NULL_DEVICE, 0666}, {"zero", ZERO, 0666}, {"random", RANDOM, 0444}, {"urandom", RANDOM, 0444},
    {"stdin", STANDARD_INPUT, 0444}, {"stdout", BOOT_TEXT, 0222}, {"stderr", BOOT_TEXT, 0222},
    {"dolly-stdout", TERMINAL, 0222}, {"dolly-stderr", TERMINAL, 0222}, {"tty", TERMINAL, 0666},
  };
  for (size_t index = 0; index < sizeof(mounts) / sizeof(*mounts); ++index) {
    const int status = mount_device(dev, mounts[index].name, mounts[index].device, mounts[index].mode);
    if (status != 0) return status;
  }
  devices = dev;
  devices->mode = S_IFDIR | 0555;
  static const char *const streams[] = {"/dev/stdin", "/dev/stdout", "/dev/stderr"};
  for (int stream = 0; stream < 3; ++stream) {
    const long opened = __dolly_sys_openat(AT_FDCWD, (long)streams[stream], stream == 0 ? O_RDONLY : O_WRONLY, 0);
    if (opened != stream) return opened < 0 ? (int)opened : -EBADF;
  }
  return 0;
}
