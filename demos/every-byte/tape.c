// tape.c: what taped.cpp puts into a program of Dolly, in the place of its one import (abi/dolly-process-0.wat). Each call goes on
// as it was, and is written down: its number, when it began and ended, its first bytes both ways, and now and then a coarse picture
// of the program's memory. All of this lies in a second memory; the program's own is only read, but for the packet a tape is
// written out with, which passes through the deep end of its 8 MiB stack.
// Before a program from elsewhere than /usr and /bin is started, the tape asks for it to be taped too (ASK), and waits
// until /tape/NAME.N is there, NAME being its own and N how often it asked, or 3 s: a slow computer takes longer than one.
//
// A tape is a file in /tape for each program and thread, where that folder is; without it nothing is written down.
#include <stdint.h>

#define IMPORT(name) __attribute__((import_module("tape"), import_name(name)))
IMPORT("call") int64_t call(uint32_t operation, uint64_t request, uint64_t request_size, uint64_t response, uint64_t capacity);
IMPORT("take") void take(void *mine, uint64_t theirs, uint64_t size);
IMPORT("give") void give(uint64_t theirs, const void *mine, uint64_t size);
IMPORT("peek") uint64_t peek(uint64_t theirs);
IMPORT("pages") uint64_t pages(void);
IMPORT("lock") int32_t lock(uint64_t theirs);  // What was there; 1 is there now.
IMPORT("unlock") void unlock(uint64_t theirs);

enum {
  EXIT = 5, READ = 16, WRITE = 17, CLOSE = 18, DUP = 22, PREAD = 25, PWRITE = 29, OPEN = 32, CLOCK = 48, TERMINAL = 50, SLEEP = 53, POLL = 54,
  EXEC = 61, SPAWN = 64, WAIT = 65, INTERRUPT_POLL = 66, INFO = 67, THREAD_EXIT = 146,
  INTERRUPTED = -27,
  BEGUN = 0x40000000, PICTURE = 0x20000001, START = 0x20000002, ASK = 0x20000003, OWN = 0x20000004,
  KEPT = 512, KEPT_BYTES = 4096, CELLS = 4096, ROOM = 1 << 17, PIECE = 1 << 15,
};
typedef struct {
  uint32_t operation, size;  // Of this record with all that follows, a multiple of 8.
  uint64_t began, ended;     // Nanoseconds; a call that may wait has a record as it begins too, whose end is 0.
  int64_t result;
  uint32_t request_size, request_kept, response_kept, pages;
} record;

// taped.cpp writes the two numbers in.
__attribute__((used)) volatile struct { char mark[8]; uint64_t deep, stack_end; } about = {"TAPEHERE", 0, 0};
static unsigned char bytes[ROOM] __attribute__((aligned(16))), asked[KEPT_BYTES];
static uint32_t before;
static uint64_t used, flushed, pictured, started, own;
static uint32_t state, descriptor, skipped;  // 0 not begun, 1 on, 2 off.

static void to(uint32_t address, uint32_t value) { give(about.deep + address, &value, 4); }
static void to_long(uint32_t address, uint64_t value) { give(about.deep + address, &value, 8); }

static void copy(void *out, const void *in, uint32_t size) {
  for (uint32_t i = 0; i < size; ++i) ((unsigned char *)out)[i] = ((const unsigned char *)in)[i];
}

static uint64_t now(void) {
  uint64_t out = 0;
  to(16, 1), to(20, 0), to_long(24, 0);
  if (call(CLOCK, about.deep + 16, 16, about.deep + 32, 8) == 8) take(&out, about.deep + 32, 8);
  return out;
}

static record *begin(uint32_t operation, uint32_t request_kept, uint32_t response_kept) {
  const uint64_t size = (sizeof(record) + request_kept + response_kept + 15) & ~7ull;
  if (used + size > ROOM) return 0;
  record *out = (record *)(bytes + used);
  used += size;
  out->operation = operation, out->size = (uint32_t)size, out->began = out->ended = 0, out->result = 0;
  out->request_size = 0, out->request_kept = request_kept, out->response_kept = response_kept, out->pages = (uint32_t)pages();
  return out;
}

// The program's lock is held: no other thread of it uses the packet.
static void flush(void) {
  record *cost = begin(OWN, 0, 0);  // What the tape took of this program's time so far, and the calls it left out: clocks, looks for signals.
  if (cost) cost->began = cost->ended = flushed, cost->result = (int64_t)own, cost->request_size = skipped;
  uint64_t done = 0;
  for (int tries = 0; done < used && tries < 64; ++tries) {
    const uint64_t part = used - done < PIECE ? used - done : PIECE;
    to(64, descriptor), to(68, 0), to_long(72, part);
    give(about.deep + 80, bytes + done, part);
    const int64_t result = call(WRITE, about.deep + 64, 16 + part, about.deep + 32, 8);
    uint64_t wrote = 0;
    if (result == INTERRUPTED) { if (tries > 2) break; continue; }
    if (result != 8) { state = 2; used = 0; return; }
    take(&wrote, about.deep + 32, 8);
    done += wrote;
  }
  for (uint64_t at = done; at < used; ++at) bytes[at - done] = bytes[at];
  used -= done;
}

static int bits(uint64_t x) {
  x -= x >> 1 & 0x5555555555555555, x = (x & 0x3333333333333333) + (x >> 2 & 0x3333333333333333);
  return (int)(((x + (x >> 4) & 0x0F0F0F0F0F0F0F0F) * 0x0101010101010101) >> 56);
}

static int empty(uint64_t at, uint64_t size) {
  uint64_t any = 0;
  for (uint64_t j = 0; j < 8; ++j) any |= peek(at + (size / 8 * j + j * 24 % (size / 8) & ~7ull));
  return !any;
}

// The memory in use as 4096 equal pieces: its data, its stack as far down as it went, and what it asked for since as far up as
// anything but zeros lies. For each piece how many bits are set where eight looks fall, 0 for none, and a number that changes with them.
static void picture(uint64_t at) {
  const uint64_t size = pages() << 16, step = size / 4096;
  record *out = begin(PICTURE, 32, 2 * CELLS);
  if (!out) return;
  uint64_t *told = (uint64_t *)(out + 1), low = about.stack_end, high = about.stack_end;
  unsigned char *cell = (unsigned char *)(told + 4);
  out->began = at, out->result = (int64_t)size;
  for (uint64_t page = low & ~4095ull, none = 0; page > about.deep + 65536 && none < 8; page -= 4096) if (empty(page - 4096, 4096)) ++none; else none = 0, low = page - 4096;
  for (uint64_t top = size; top >= high + step; top -= step) if (!empty(top - step, step)) { high = top; break; }
  const uint64_t piece = ((about.deep + about.stack_end - low + high - about.stack_end) / (CELLS - 3) + 15) & ~15ull;
  told[0] = piece, told[1] = about.deep, told[2] = low, told[3] = high;
  const uint64_t from[] = {0, low, about.stack_end}, end[] = {about.deep, about.stack_end, high};
  uint32_t i = 0;
  for (int part = 0; part < 3; ++part) for (uint64_t place = from[part]; place < end[part] && i < CELLS; place += piece, ++i) {
    uint64_t sum = 0;
    uint32_t set = 0;
    for (uint64_t j = 0; j < 8; ++j) {
      const uint64_t offset = place + (piece * j / 8 & ~7ull), word = offset + 8 <= size ? peek(offset) : 0;
      set += (uint32_t)bits(word), sum = (sum ^ word) * 0x9E3779B97F4A7C15ull;
    }
    cell[2 * i] = set ? (unsigned char)(1 + set * 254 / 512) : 0, cell[2 * i + 1] = (unsigned char)(sum >> 40);
  }
  for (; i < CELLS; ++i) cell[2 * i] = cell[2 * i + 1] = 0;
  out->ended = now();
  pictured = out->ended;
}

static char name[48];
static uint32_t name_size, asked_for;

static void open_tape(void) {
  static const char folder[] = "/tape/";
  uint32_t size = 0, pid = 0, low = 0;
  state = 2;
  if (!about.deep) return;
  started = now();
  if (call(INFO, about.deep + 64, 0, about.deep + 32, 8) == 8) take(&pid, about.deep + 32, 4);
  for (; folder[size]; ++size) name[size] = folder[size];
  for (uint32_t ten = 1000000; ten; ten /= 10) name[size++] = (char)('0' + pid / ten % 10);
  name[size++] = '-';
  for (int shift = 60; shift >= 0; shift -= 4) name[size++] = "0123456789abcdef"[started >> shift & 15];
  name_size = size;
  to(64, 0xFFFFFFFFu), to(68, 2 | 4 | 32 | 256), to(72, 0), to(76, size);
  give(about.deep + 80, name, size);
  if (call(OPEN, about.deep + 64, 16 + size, about.deep + 32, 8) != 8) return;
  take(&low, about.deep + 32, 4);
  // Out of the way: a program counts on the lowest number being free.
  to(64, low), to(68, 900), to(72, 1 | 2), to(76, 0);
  const int64_t moved = call(DUP, about.deep + 64, 16, about.deep + 32, 8);
  if (moved == 8) take(&descriptor, about.deep + 32, 4);
  to(64, low), to(68, 0);
  call(CLOSE, about.deep + 64, 8, about.deep + 32, 0);
  if (moved != 8) return;
  state = 1;
  record *out = begin(START, 16, 0);
  uint64_t *told = (uint64_t *)(out + 1);
  out->began = started, out->ended = now(), out->result = pid;
  told[0] = about.deep, told[1] = about.stack_end;
  picture(out->ended);
}

// PATH_SIZE bytes of the program's at PATH are what it is about to start.
static void ask(uint64_t path, uint32_t path_size) {
  char here[KEPT];
  if (path_size > KEPT) return;
  take(here, path, path_size);
  if ((path_size > 5 && here[0] == '/' && here[1] == 'u' && here[2] == 's' && here[3] == 'r' && here[4] == '/') ||
      (path_size > 5 && here[0] == '/' && here[1] == 'b' && here[2] == 'i' && here[3] == 'n' && here[4] == '/')) return;
  record *out = begin(ASK, path_size, 0);
  if (!out) return;
  const uint64_t began = now();
  out->began = began, out->result = ++asked_for, out->request_size = path_size;
  copy(out + 1, here, path_size);
  flush();
  char door[60];
  uint32_t size = name_size;
  copy(door, name, size);
  door[size++] = '.';
  for (uint32_t ten = 1000; ten; ten /= 10) door[size++] = (char)('0' + asked_for / ten % 10);
  while (now() - began < 3000000000) {
    to(64, 0xFFFFFFFFu), to(68, 1 | 256), to(72, 0), to(76, size);
    give(about.deep + 80, door, size);
    if (call(OPEN, about.deep + 64, 16 + size, about.deep + 32, 8) == 8) {
      uint32_t low = 0;
      take(&low, about.deep + 32, 4);
      to(64, low), to(68, 0);
      call(CLOSE, about.deep + 64, 8, about.deep + 32, 0);
      return;
    }
    to(64, 1), to(68, 0), to_long(72, now() + 1000000);
    if (call(SLEEP, about.deep + 64, 16, about.deep + 32, 8) == INTERRUPTED) return;
  }
}

static int waits(uint32_t operation) {
  return operation == WAIT || operation == READ || operation == POLL || operation == SLEEP || operation == TERMINAL || operation == WRITE;
}

int64_t taped(uint32_t operation, uint64_t request, uint64_t request_size, uint64_t response, uint64_t capacity) {
  if (state == 2 || operation == CLOCK || operation == INTERRUPT_POLL) { ++skipped; return call(operation, request, request_size, response, capacity); }
  const int leaves = operation == EXIT || (operation == EXEC && request_size) || operation == THREAD_EXIT;
  while (lock(about.deep)) if (!leaves) return call(operation, request, request_size, response, capacity);
  if (!state) { open_tape(); if (state == 1) flush(), flushed = now(), own = flushed - started; }  // At once: a program that only reckons calls no more.
  uint64_t began = 0;
  uint32_t asks = 0;
  if (state == 1) {
    began = now();
    const uint64_t since = began - pictured, whole = began - started;
    if (leaves || (since > 1000000 && since > whole / 64)) picture(began);
    const uint64_t most = operation == WRITE || operation == PWRITE || operation == SPAWN ? KEPT_BYTES : KEPT;
    asks = (uint32_t)(request_size < most ? request_size : most);
    take(asked, request, asks);  // Now: the answer may lie where the request did.
    if (operation == SPAWN && asks >= 32 + 24 + 16) ask(request + 72, *(uint32_t *)(asked + 28));
    if (operation == EXEC && asks >= 48) ask(request + 48, *(uint32_t *)(asked + 24));
    if (used + 5 * CELLS + 2 * sizeof(record) + 2 * KEPT_BYTES > ROOM) flush();
    // What may wait is told before it does, once the rest is old enough to be worth a call, or where a program turns to waiting for input.
    const int turns = operation == WAIT || (operation == TERMINAL && *(uint32_t *)asked == 1) || ((operation == READ || operation == POLL) && before != operation && before != WRITE);
    before = operation;
    if (leaves || operation == SPAWN || (waits(operation) && (began - flushed > 1000000 || turns))) {
      record *out = begin(operation | BEGUN, asks, 0);
      if (out) { out->began = began, out->request_size = (uint32_t)request_size; copy(out + 1, asked, asks); }
      flush();
      flushed = now();
    }
    own += now() - began;
    began = now();
  }
  unlock(about.deep);
  const int64_t result = call(operation, request, request_size, response, capacity);
  if (state != 1) return result;
  if (lock(about.deep)) return result;
  const uint64_t ended = now();
  const uint32_t most = operation == READ || operation == PREAD ? KEPT_BYTES : KEPT, answers = result <= 0 ? 0 : (uint32_t)(result < most ? result : most);
  record *out = begin(operation, asks, answers);
  if (out) {
    out->began = began, out->ended = ended, out->result = result, out->request_size = (uint32_t)request_size;
    copy(out + 1, asked, asks);
    if (answers) take((unsigned char *)(out + 1) + asks, response, answers);
  }
  own += now() - ended;
  unlock(about.deep);
  return result;
}
