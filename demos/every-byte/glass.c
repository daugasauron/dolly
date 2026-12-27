// glass.c: what `taped` puts into a program of Dolly in the place of its one import: the program's memory can be
// looked at and touched from outside. Each time the program sleeps, the 4 KiB pages of its memory that changed since are written
// to /tmp/glass/mem, each at its own address, then /tmp/glass/beat; and what lies in /tmp/glass/hand is written into the memory.
// The copy it compares with lies in a second memory; packets pass through the deep end of the program's 8 MiB stack.
//
// beat: how often, when (ns), the memory's size, where the stack ends below and above, how much of `hand` is done, the program's
// clock as it last woke, then for each page of the memory when it last changed, in beats, 32 bits each. who: for each byte the number of the
// source line that wrote it (taped -l), once `control.who` asks. hand: an address and a size, 64 bits each, and the bytes, filled up
// to a multiple of 8; from CONTROL on the addresses are `control`'s.
#include <stdint.h>

#define IMPORT(name) __attribute__((import_module("tape"), import_name(name)))
IMPORT("call") int64_t call(uint32_t operation, uint64_t request, uint64_t request_size, uint64_t response, uint64_t capacity);
IMPORT("take") void take(void *mine, uint64_t theirs, uint64_t size);
IMPORT("give") void give(uint64_t theirs, const void *mine, uint64_t size);
IMPORT("peek") uint64_t peek(uint64_t theirs);
IMPORT("pages") uint64_t pages(void);

enum { PREAD = 25, PWRITE = 29, OPEN = 32, CLOCK = 48, SLEEP = 53, PAGE = 4096, MOST = 5120, PIECE = 32768, NEAR = 32 };
#define CONTROL (1ull << 48)

static struct {
  uint64_t hold;   // The program stays in its sleep,
  uint64_t steps;  // but for so many pictures more.
  uint64_t clock;  // What its clock says while it is held; 0: the time.
  uint64_t lost;   // What its clock is behind the time.
  uint64_t who;
  unsigned char off[256];  // The lines whose stores do nothing; the first is the line that called into the library last.
} control;
static unsigned char who[(uint64_t)MOST * PAGE] __attribute__((aligned(16)));
// taped.cpp writes the first two numbers in, and reads the others.
__attribute__((used)) volatile struct { char mark[8]; uint64_t deep, stack_end; unsigned char *who, *off; } about = {"TAPEHERE", 0, 0, who, control.off};
static unsigned char seen[(uint64_t)MOST * PAGE] __attribute__((aligned(16)));
static struct { uint64_t beat, when, size, low, high, done, clock; uint32_t changed[MOST]; } head;
static unsigned char piece[PIECE];
static uint32_t woke, state, mem, beat, hand, writers;  // 0 not begun, 1 on, 2 off.

static void to(uint32_t at, uint32_t value) { give(about.deep + at, &value, 4); }
static void to_long(uint32_t at, uint64_t value) { give(about.deep + at, &value, 8); }

static uint64_t now(void) {
  uint64_t out = 0;
  to(16, 1), to(20, 0), to_long(24, 0);
  if (call(CLOCK, about.deep + 16, 16, about.deep + 32, 8) == 8) take(&out, about.deep + 32, 8);
  return out;
}

static uint32_t opened(const char *path, uint32_t flags) {
  uint32_t size = 0, out = 0;
  while (path[size]) ++size;
  to(64, 0xFFFFFFFFu), to(68, flags), to(72, 0), to(76, size);
  give(about.deep + 80, path, size);
  if (call(OPEN, about.deep + 64, 16 + size, about.deep + 32, 8) != 8) return state = 2, 0;
  take(&out, about.deep + 32, 4);
  return out;
}

static void put(uint32_t file, const unsigned char *bytes, uint64_t at, uint64_t size) {
  for (uint64_t done = 0; done < size;) {
    const uint64_t part = size - done < PIECE ? size - done : PIECE;
    to(64, file), to(68, 0), to_long(72, at + done), to_long(80, part);
    give(about.deep + 88, bytes + done, part);
    if (call(PWRITE, about.deep + 64, 24 + part, about.deep + 32, 8) != 8) return;
    done += part;
  }
}

static int changed(uint64_t page) {
  const uint64_t *was = (const uint64_t *)(seen + page * PAGE), at = page * PAGE;
  for (uint32_t i = 0; i < PAGE / 8; i += 4)
    if ((peek(at + 8 * i) ^ was[i]) | (peek(at + 8 * i + 8) ^ was[i + 1]) | (peek(at + 8 * i + 16) ^ was[i + 2]) | (peek(at + 8 * i + 24) ^ was[i + 3])) return 1;
  return 0;
}

static void look(uint64_t from, uint64_t end) {
  for (uint64_t page = from; page < end;) {
    if (!changed(page)) { ++page; continue; }
    uint64_t last = page;
    do {
      take(seen + last * PAGE, last * PAGE, PAGE);
      head.changed[last] = (uint32_t)head.beat;
      ++last;
    } while (last < end && changed(last));
    put(mem, seen + page * PAGE, page * PAGE, (last - page) * PAGE);
    if (control.who) put(writers, who + page * PAGE, page * PAGE, (last - page) * PAGE);
    page = last;
  }
}

static int touched_once(void) {
  to(64, hand), to(68, 0), to_long(72, head.done), to_long(80, PIECE);
  const int64_t size = call(PREAD, about.deep + 64, 24, about.deep + 128, PIECE);
  if (size <= 0) return 0;
  take(piece, about.deep + 128, size);
  int64_t at = 0;
  while (at + 16 <= size) {
    const uint64_t where = *(uint64_t *)(piece + at), count = *(uint64_t *)(piece + at + 8);
    if (count > PIECE || at + 16 + (int64_t)count > size) break;
    if (where >= CONTROL && where + count <= CONTROL + sizeof control) for (uint64_t i = 0; i < count; ++i) ((unsigned char *)&control)[where - CONTROL + i] = piece[at + 16 + i];
    else if (where + count <= pages() << 16) give(where, piece + at + 16, count);
    at += 16 + (count + 7 & ~7ull);
  }
  head.done += at;
  return at > 0;
}
static void touched(void) { while (touched_once()) {} }

static void tell(void) {
  static uint64_t asked;
  const uint64_t most = pages() * 16 < MOST ? pages() * 16 : MOST, high = about.stack_end / PAGE, low = about.deep / PAGE;
  ++head.beat, head.when = now(), head.size = most * PAGE;
  if (control.who && !asked) put(writers, who, 0, about.deep);  // From here on what changes.
  asked = control.who;
  look(0, low);
  look(high - NEAR, high);  // The stack as deep as this program goes; the rest is empty, but for the packets.
  if (head.beat % 8 == 1) look(high, most);
  put(beat, (const unsigned char *)&head, 0, sizeof head - sizeof head.changed + 4 * most);
}

int64_t taped(uint32_t operation, uint64_t request, uint64_t request_size, uint64_t response, uint64_t capacity) {
  if (operation == CLOCK && state == 1) {
    const int64_t result = call(operation, request, request_size, response, capacity);
    uint64_t time = 0;
    if (result != 8) return result;
    take(&time, response, 8);
    time = control.clock ? control.clock : time - control.lost;
    if (woke) head.clock = time, woke = 0;
    give(response, &time, 8);
    return result;
  }
  if (operation != SLEEP || state == 2 || !about.deep) return call(operation, request, request_size, response, capacity);
  // The sleep's own request lies in the program's stack, above what is written here.
  if (!state) {
    state = 1;
    mem = opened("/tmp/glass/mem", 2 | 256), beat = opened("/tmp/glass/beat", 2 | 256), hand = opened("/tmp/glass/hand", 1 | 256), writers = opened("/tmp/glass/who", 2 | 256);
    if (state == 2) return call(operation, request, request_size, response, capacity);
    head.low = about.deep, head.high = about.stack_end;
  }
  touched();
  tell();
  while (control.hold && !control.steps) {
    to(64, 1), to(68, 0), to_long(72, now() + 4000000);
    call(SLEEP, about.deep + 64, 16, about.deep + 32, 8);
    const uint64_t before = head.done;
    touched();
    if (head.done != before) tell();
  }
  if (control.steps) --control.steps;
  // Its sleep ends at a time of its own clock.
  const uint64_t until = peek(request + 8) + (control.clock ? 0 : control.lost);
  give(request + 8, &until, 8);
  woke = 1;
  return call(operation, request, request_size, response, capacity);
}
