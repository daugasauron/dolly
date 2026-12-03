// Dolly's root filesystem is WasmFS's memory filesystem with each file's bytes
// in blocks. WasmFS keeps a file in one std::vector: growing it copies the file
// into a buffer twice its size, and an allocation failure aborts the kernel.
// Here growth allocates only the new blocks, and growth that memory cannot
// hold fails with ENOSPC. The root also holds the terminal's output devices,
// and a build's input images, whose bytes stay in the Worker.
// Each version of a file's bytes has a number of its own, which every write
// and size change renews: the kernel names an executable by it without
// reading it (dolly_fs_version).
#include <algorithm>
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <list>
#include <string_view>
#include <unordered_map>
#include <malloc.h>
#include <unistd.h>

#include "memory_backend.h"
#include "paths.h"
#include "wasmfs.h"

extern "C" int dolly_kernel_terminal_write(const unsigned char *bytes, uintptr_t length);
// Copies `length` bytes at `offset` of the build's input image `input` to
// `bytes`: 0 or a negative errno (abi/dolly-browser-0.wat).
extern "C" __attribute__((import_module("env"), import_name("dolly_build_input_read")))
int dolly_build_input_read(uint32_t input, uint64_t offset, uint8_t *bytes, uintptr_t length);

namespace {

using namespace wasmfs;

constexpr size_t kBlockSize = size_t{1} << 20;
// File bytes never take the kernel's last memory: once files fill it, the
// kernel's own allocations (a process's arguments and environment, its pipes,
// a file's block table, the staging range of a capture or a restore) still
// succeed, and a full filesystem fails a write with ENOSPC instead.
constexpr size_t kKernelReserve = size_t{128} << 20;

// The last version number given, of any file; none is given twice.
uint64_t lastVersion;
// The bytes every file's blocks take (/proc/memory's files).
uint64_t fileBytes;

void *reallocateLeavingReserve(void *bytes, size_t size) {
  void *reserve = malloc(kKernelReserve);
  if (reserve == nullptr) return nullptr;
  void *resized = realloc(bytes, size);
  free(reserve);
  return resized;
}

class BlockFile : public DataFile {
  // Every block but the last holds kBlockSize bytes; the last grows by doubling.
  uint8_t **blocks = nullptr;
  size_t blockCount = 0, lastCapacity = 0, size = 0;

  size_t capacity() const {
    return blockCount == 0 ? 0 : (blockCount - 1) * kBlockSize + lastCapacity;
  }

  // Calls visit(bytes, length) on each block's part of [offset, offset + length).
  template <typename Visit> void visitRange(size_t offset, size_t length, Visit visit) {
    while (length != 0) {
      const size_t within = offset % kBlockSize;
      const size_t count = std::min(length, kBlockSize - within);
      visit(blocks[offset / kBlockSize] + within, count);
      offset += count;
      length -= count;
    }
  }

  // Whether memory has `growth` more bytes and the reserve to give: what the
  // break has not reached, and what malloc holds free below it.
  static bool fits(size_t growth) {
    const size_t used = reinterpret_cast<uintptr_t>(sbrk(0)) - mallinfo().fordblks;
    return used <= DOLLY_KERNEL_MEMORY_MAXIMUM - kKernelReserve &&
        growth <= DOLLY_KERNEL_MEMORY_MAXIMUM - kKernelReserve - used;
  }

  bool reserve(size_t wanted) {
    // A growth of many blocks that cannot fit is refused before it takes any:
    // allocating until memory ran out left kernel memory at its maximum, which
    // never shrinks, and Chrome then collects garbage at every system call.
    if (wanted > capacity() + kBlockSize && !fits(wanted - capacity())) return false;
    while (capacity() < wanted) {
      if (blockCount == 0 || lastCapacity == kBlockSize) {
        auto table = static_cast<uint8_t **>(realloc(blocks, (blockCount + 1) * sizeof(*blocks)));
        if (table == nullptr) return false;
        blocks = table;
        blocks[blockCount++] = nullptr;
        lastCapacity = 0;
      }
      const size_t start = (blockCount - 1) * kBlockSize;
      const size_t grown = std::min(kBlockSize, std::max(wanted - start, 2 * lastCapacity));
      void *block = reallocateLeavingReserve(blocks[blockCount - 1], grown);
      if (block == nullptr) return false;
      blocks[blockCount - 1] = static_cast<uint8_t *>(block);
      fileBytes += grown - lastCapacity;
      lastCapacity = grown;
    }
    return true;
  }

  // Frees the blocks past the first `kept` bytes, including any a failed
  // reserve added.
  void release(size_t kept) {
    const size_t keptBlocks = (kept + kBlockSize - 1) / kBlockSize;
    while (blockCount > keptBlocks) {
      fileBytes -= lastCapacity;
      free(blocks[--blockCount]);
      // The blocks before the last are whole.
      lastCapacity = kBlockSize;
    }
    if (blockCount == 0) {
      free(blocks);
      blocks = nullptr;
      lastCapacity = 0;
    }
  }

  // Extends the file to `end` with [size, zeroedEnd) zeroed, or fails with ENOSPC.
  int grow(size_t end, size_t zeroedEnd) {
    if (!reserve(end)) {
      release(size);
      return -ENOSPC;
    }
    visitRange(size, zeroedEnd - size, [](uint8_t *bytes, size_t length) {
      memset(bytes, 0, length);
    });
    size = end;
    return 0;
  }

  int open(oflags_t) override { return 0; }
  int close() override { return 0; }
  int flush() override { return 0; }
  off_t getSize() override { return size; }

  int setSize(off_t newSize) override {
    version = ++lastVersion;
    if (size_t(newSize) > size) return grow(newSize, newSize);
    release(newSize);
    size = newSize;
    return 0;
  }

  ssize_t write(const uint8_t *buf, size_t len, off_t offset) override {
    version = ++lastVersion;
    const size_t end = offset + len;
    if (end > size) {
      if (int error = grow(end, std::max(size, size_t(offset)))) return error;
    }
    visitRange(offset, len, [&](uint8_t *bytes, size_t length) {
      memcpy(bytes, buf, length);
      buf += length;
    });
    return len;
  }

  ssize_t read(uint8_t *buf, size_t len, off_t offset) override {
    if (size_t(offset) >= size) return 0;
    len = std::min(len, size - size_t(offset));
    visitRange(offset, len, [&](uint8_t *bytes, size_t length) {
      memcpy(buf, bytes, length);
      buf += length;
    });
    return len;
  }

public:
  uint64_t version = ++lastVersion;
  BlockFile(mode_t mode, backend_t backend) : DataFile(mode, backend) {}
  ~BlockFile() override { release(0); }

  // The block holding the file's bytes from index * kBlockSize, or nullptr past the end.
  const uint8_t *block(size_t index) const {
    return index * kBlockSize < size ? blocks[index] : nullptr;
  }
};

// A character device whose writes render on the terminal (kernel/dolly.c), which
// has no position; reads are at end of file, since the kernel reads terminal
// input for processes itself (kernel/process-kernel.c).
class TerminalFile : public DataFile {
  int open(oflags_t) override { return 0; }
  int close() override { return 0; }
  int flush() override { return 0; }
  off_t getSize() override { return 0; }
  int setSize(off_t) override { return 0; }
  ssize_t read(uint8_t *, size_t, off_t) override { return 0; }

  ssize_t write(const uint8_t *buf, size_t len, off_t) override {
    const int status = dolly_kernel_terminal_write(buf, len);
    return status < 0 ? status : len;
  }

public:
  explicit TerminalFile(mode_t mode) : DataFile(mode, NullBackend, S_IFCHR) { seekable = false; }
};

// /dev/zero: reads give zero bytes, writes are discarded.
class ZeroFile : public DataFile {
  int open(oflags_t) override { return 0; }
  int close() override { return 0; }
  int flush() override { return 0; }
  off_t getSize() override { return 0; }
  int setSize(off_t) override { return 0; }
  ssize_t write(const uint8_t *, size_t len, off_t) override { return len; }

  ssize_t read(uint8_t *buf, size_t len, off_t) override {
    memset(buf, 0, len);
    return len;
  }

public:
  ZeroFile() : DataFile(0666, NullBackend, S_IFCHR) {}
};

// A build's input image (abi/dolly-image-0.wat): its bytes stay in the Worker,
// and reads copy them into kernel memory a window at a time. Truncating it
// shortens it, as the engine shortens a snapshot it moves files out of; it
// takes no write and does not grow.
class InputFile : public DataFile {
  static constexpr size_t kWindowSize = size_t{8} << 20;
  const uint32_t input;
  size_t size, windowStart = 0, windowLength = 0;
  uint8_t *window = nullptr;

  int open(oflags_t) override { return 0; }
  // The window is a cache: a file nobody reads holds none.
  int close() override {
    free(window);
    window = nullptr;
    windowLength = 0;
    return 0;
  }
  int flush() override { return 0; }
  off_t getSize() override { return size; }
  ssize_t write(const uint8_t *, size_t, off_t) override { return -EROFS; }

  int setSize(off_t newSize) override {
    if (size_t(newSize) > size) return -EROFS;
    size = newSize;
    return 0;
  }

  ssize_t read(uint8_t *buf, size_t len, off_t offset) override {
    if (size_t(offset) >= size) return 0;
    len = std::min(len, size - size_t(offset));
    for (size_t done = 0; done < len;) {
      const size_t at = offset + done;
      if (at < windowStart || at >= windowStart + windowLength) {
        if (int error = fill(at - at % kWindowSize)) return error;
      }
      const size_t count = std::min(len - done, windowStart + windowLength - at);
      memcpy(buf + done, window + (at - windowStart), count);
      done += count;
    }
    return len;
  }

  int fill(size_t start) {
    windowLength = 0;
    if (window == nullptr && (window = static_cast<uint8_t *>(malloc(kWindowSize))) == nullptr) return -ENOMEM;
    const size_t length = std::min(kWindowSize, size - start);
    if (int error = dolly_build_input_read(input, start, window, length)) return error;
    windowStart = start;
    windowLength = length;
    return 0;
  }

public:
  InputFile(uint32_t input, size_t size) : DataFile(0644, NullBackend), input(input), size(size) {}
};

// A directory: its entries in the order they were made, as WasmFS's memory
// directory keeps them, so readdir, and the images and sessions made from it,
// list them as before; with an index by name and by file, so that a lookup, an
// unlink or a rename costs the same among 40,000 entries as among ten. WasmFS's
// searches its list. A rename moves a file only
// between directories of one backend (WasmFS refuses it with EXDEV), so a moved
// file's old parent is a BlockDirectory too.
class BlockDirectory : public Directory {
  struct ChildEntry {
    std::string name;
    std::shared_ptr<File> child;
  };
  using Position = std::list<ChildEntry>::iterator;
  std::list<ChildEntry> entries;
  // The names are views of the entries' own, which a list never moves.
  std::unordered_map<std::string_view, Position> byName;
  std::unordered_map<const File *, Position> byFile;

  void insertChild(const std::string &name, std::shared_ptr<File> child) {
    const Position entry = entries.insert(entries.end(), {name, std::move(child)});
    byName.emplace(entry->name, entry);
    byFile.emplace(entry->child.get(), entry);
  }

  void erase(Position entry) {
    byName.erase(entry->name);
    byFile.erase(entry->child.get());
    entries.erase(entry);
  }

protected:
  std::shared_ptr<File> getChild(const std::string &name) override {
    const auto found = byName.find(name);
    return found == byName.end() ? nullptr : found->second->child;
  }

  int removeChild(const std::string &name) override {
    const auto found = byName.find(name);
    if (found != byName.end()) {
      found->second->child->locked().setParent(nullptr);
      erase(found->second);
    }
    return 0;
  }

  std::shared_ptr<DataFile> insertDataFile(const std::string &name, mode_t mode) override {
    auto child = getBackend()->createFile(mode);
    insertChild(name, child);
    return child;
  }

  std::shared_ptr<Directory> insertDirectory(const std::string &name, mode_t mode) override {
    auto child = getBackend()->createDirectory(mode);
    insertChild(name, child);
    return child;
  }

  std::shared_ptr<Symlink> insertSymlink(const std::string &name, const std::string &target) override {
    auto child = getBackend()->createSymlink(target);
    insertChild(name, child);
    return child;
  }

  int insertMove(const std::string &name, std::shared_ptr<File> file) override {
    auto &old = *std::static_pointer_cast<BlockDirectory>(file->locked().getParent());
    if (const auto found = old.byFile.find(file.get()); found != old.byFile.end()) old.erase(found->second);
    (void)removeChild(name);
    insertChild(name, std::move(file));
    return 0;
  }

  ssize_t getNumEntries() override { return entries.size(); }

  Directory::MaybeEntries getEntries() override {
    std::vector<Directory::Entry> result;
    result.reserve(entries.size());
    for (auto &[name, child] : entries) result.push_back({name, child->kind, child->getIno()});
    return {result};
  }

  std::string getName(std::shared_ptr<File> file) override {
    const auto found = byFile.find(file.get());
    return found == byFile.end() ? "" : found->second->name;
  }

  bool maintainsFileIdentity() override { return true; }

public:
  BlockDirectory(mode_t mode, backend_t backend) : Directory(mode, backend) {}
};

class BlockBackend : public Backend {
  // WasmFS's memory backend only populates the root with /dev and /tmp.
  backend_t memory = createMemoryBackend();

public:
  std::shared_ptr<DataFile> createFile(mode_t mode) override {
    return std::make_shared<BlockFile>(mode, this);
  }
  std::shared_ptr<Directory> createDirectory(mode_t mode) override {
    return std::make_shared<BlockDirectory>(mode, this);
  }
  std::shared_ptr<Symlink> createSymlink(std::string target) override {
    return std::make_shared<MemorySymlink>(target, this);
  }
  void populateRoot(Directory::Handle &root) override {
    memory->populateRoot(root);
    auto dev = root.getChild("dev")->cast<Directory>()->locked();
    dev.mountChild("dolly-stdout", std::make_shared<TerminalFile>(0222));
    dev.mountChild("dolly-stderr", std::make_shared<TerminalFile>(0222));
    dev.mountChild("tty", std::make_shared<TerminalFile>(0666));
    dev.mountChild("zero", std::make_shared<ZeroFile>());
  }
};

} // namespace

static std::shared_ptr<BlockFile> blockFile(int descriptor) {
  auto open = wasmFS.getFileTable().locked().getEntry(descriptor);
  if (open == nullptr) return nullptr;
  return std::dynamic_pointer_cast<BlockFile>(open->locked().getFile());
}

// The version of the bytes a kernel descriptor reads, or 0 when it reads no
// regular file.
extern "C" uint64_t dolly_fs_version(int descriptor) {
  auto file = blockFile(descriptor);
  return file == nullptr ? 0 : file->version;
}

// The address of block `index` of the bytes a kernel descriptor reads
// (kBlockSize each, the last short), or 0 past them or for no regular file:
// the supervisor copies an executable from its blocks (abi/dolly-supervisor-0.wat).
extern "C" uintptr_t dolly_fs_block(int descriptor, uintptr_t index) {
  auto file = blockFile(descriptor);
  return file == nullptr ? 0 : reinterpret_cast<uintptr_t>(file->block(index));
}

extern "C" uint64_t dolly_kernel_file_bytes(void) { return fileBytes; }

// Setting a file's times changes its status, so its change time is now, as on Linux:
// WasmFS's utimensat leaves it.
extern "C" void dolly_fs_status_changed(int directory, const char *path, int flags) {
  auto parsed = path::getFileAt(directory, path, flags | AT_EMPTY_PATH);
  if (!parsed.getError()) parsed.getFile()->locked().updateCTime();
}

extern "C" int dolly_fs_input_file(const char *path, uint32_t input, uint64_t size) {
  auto parsed = path::parseParent(path);
  if (long error = parsed.getError()) return error;
  auto &[parent, name] = parsed.getParentChild();
  auto directory = parent->locked();
  const std::string child(name);
  if (directory.getChild(child) != nullptr) return -EEXIST;
  return directory.mountChild(child, std::make_shared<InputFile>(input, size)) ? 0 : -ENOENT;
}

// Replaces WasmFS's weak default root, its memory backend.
extern "C" backend_t wasmfs_create_root_dir(void) {
  return wasmFS.addBackend(std::make_unique<BlockBackend>());
}
