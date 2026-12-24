/* The kernel's fd_poll_packet (extracted into dispatch.inc by test/poll-packet.test.mjs) under
 * readiness that changes between any two reads of a descriptor: each descriptor is read once, the
 * header's count is the results', a call that defers leaves its request as it was, and a bad request
 * changes nothing. Only readiness and the clock are stubbed. After Codex's boundary check. */
#include <assert.h>
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <dolly/process.h>

static unsigned char process_mailbox[DOLLY_PROCESS_PACKET_LIMIT], before[DOLLY_PROCESS_PACKET_LIMIT];
/* A descriptor's first read answers FIRST's bit, a later read LATER's. */
typedef struct { unsigned calls, count, first, later; } dolly_kernel_process;
static uint16_t fd_poll_events(dolly_kernel_process *process, const dolly_process_poll_query *query) {
  const unsigned read = process->calls++;
  assert(read < 2 * process->count && query->descriptor == read % process->count);
  const unsigned mask = read < process->count ? process->first : process->later;
  return (mask & (1U << (query->descriptor % 32))) ? DOLLY_PROCESS_POLL_READ : 0;
}
static uint32_t fd_waiting(const dolly_kernel_process *process, const dolly_process_poll_query *query) {
  (void)process;
  return query->events & DOLLY_PROCESS_POLL_COUNT ? 17 + query->descriptor : 0;
}
static int dolly_kernel_deadline_pending(uint64_t deadline) { return deadline != 0; }
#ifndef DOLLY_PROCESS_DISPATCH_DEFERRED
#define DOLLY_PROCESS_DISPATCH_DEFERRED (-9999)
#endif
#include "dispatch.inc"

static unsigned cases, deferred, refused;

static size_t prepare(unsigned count, uint64_t deadline) {
  const dolly_process_poll_request header = {deadline, count, 0};
  memcpy(process_mailbox, &header, sizeof(header));
  for (unsigned index = 0; index < count; ++index) {
    const dolly_process_poll_query query = {index, DOLLY_PROCESS_POLL_READ, 0};
    memcpy(process_mailbox + sizeof(header) + index * sizeof(query), &query, sizeof(query));
  }
  const size_t bytes = sizeof(header) + sizeof(dolly_process_poll_query) * count;
  memcpy(before, process_mailbox, bytes);
  return bytes;
}

static void verify(unsigned count, uint64_t deadline, unsigned first, unsigned later) {
  const size_t bytes = prepare(count, deadline);
  dolly_kernel_process process = {0, count, first, later};
  int64_t answered = fd_poll_packet(&process, bytes, bytes);
  ++cases;
  assert(process.calls <= count);
  if (answered == DOLLY_PROCESS_DISPATCH_DEFERRED) {
    assert(deadline && !first && memcmp(before, process_mailbox, bytes) == 0);
    ++deferred;
    if (count == 0) return;
    /* The retry, once a descriptor is ready. */
    process = (dolly_kernel_process){0, count, 1, 1};
    answered = fd_poll_packet(&process, bytes, bytes);
    first = 1;
  }
  assert(answered == (int64_t)bytes);
  dolly_process_poll_response header;
  memcpy(&header, process_mailbox, sizeof(header));
  assert(header.count == count && !header.reserved);
  unsigned ready = 0;
  for (unsigned index = 0; index < count; ++index) {
    dolly_process_poll_result result;
    memcpy(&result, process_mailbox + sizeof(header) + index * sizeof(result), sizeof(result));
    assert(!result.reserved && !result.waiting);
    ready += result.events != 0;
    assert(!!result.events == !!(first & (1U << (index % 32))));
  }
  assert(header.ready == ready);
  assert(!deadline || header.ready);
}

static void refuse(unsigned scenario) {
  size_t bytes = prepare(3, 1), capacity = bytes;
  dolly_kernel_process process = {0, 3, 1, 0};
  dolly_process_poll_query query = {2, DOLLY_PROCESS_POLL_READ, 0};
  dolly_process_poll_request header = {1, 3, 0};
  switch (scenario) {
    case 0: query.events = 0xffff; break;
    case 1: query.reserved = 1; break;
    case 2: header.reserved = 1; break;
    case 3: --capacity; break;
    case 4: --bytes; break;
    case 5: header.count = UINT32_MAX; break;
    case 6: bytes = 0; break;
  }
  memcpy(process_mailbox, &header, sizeof(header));
  memcpy(process_mailbox + sizeof(header) + 2 * sizeof(query), &query, sizeof(query));
  memcpy(before, process_mailbox, capacity);
  assert(fd_poll_packet(&process, bytes, capacity) == -EINVAL);
  assert(memcmp(before, process_mailbox, capacity) == 0);
  ++refused;
}

/* A query that asks for a count answers at once, ready or not, and the unready ones before it with zeros. */
static void counted(void) {
  const size_t bytes = prepare(3, 1);
  const dolly_process_poll_query query = {1, DOLLY_PROCESS_POLL_READ | DOLLY_PROCESS_POLL_COUNT, 0};
  memcpy(process_mailbox + sizeof(dolly_process_poll_request) + sizeof(query), &query, sizeof(query));
  dolly_kernel_process process = {0, 3, 0, 0};
  assert(fd_poll_packet(&process, bytes, bytes) == (int64_t)bytes && process.calls == 3);
  dolly_process_poll_response header;
  memcpy(&header, process_mailbox, sizeof(header));
  assert(header.ready == 0 && header.count == 3);
  for (unsigned index = 0; index < 3; ++index) {
    dolly_process_poll_result result;
    memcpy(&result, process_mailbox + sizeof(header) + index * sizeof(result), sizeof(result));
    assert(!result.events && !result.reserved && result.waiting == (index == 1 ? 18 : 0));
  }
}

int main(void) {
  const unsigned most = (DOLLY_PROCESS_PACKET_LIMIT - sizeof(dolly_process_poll_request)) / sizeof(dolly_process_poll_query);
  for (unsigned count = 0; count <= 5; ++count)
    for (unsigned first = 0; first < (1U << count); ++first)
      for (unsigned later = 0; later < (1U << count); ++later)
        for (unsigned wait = 0; wait < 2; ++wait) verify(count, wait, first, later);
  verify(most, 1, 0, 0);
  verify(most, 0, 0, 0);
  verify(most, 1, UINT32_MAX, UINT32_MAX);
  verify(most, 0, 0x80000000U, 0x80000000U);
  for (unsigned scenario = 0; scenario < 7; ++scenario) refuse(scenario);
  counted();
  printf("POLL-PACKET-OK %u cases, %u deferred, %u refused\n", cases, deferred, refused);
  return 0;
}
