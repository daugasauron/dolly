// packages@0's page side (host/packages/transport.mjs) between a packages Worker and the kernel, both
// played here: the kernel takes a chunk marked as the end as the package whole, so the transport marks
// one only once the Worker has ended without an error (its image hash is checked as its chunks end).
import assert from "node:assert/strict";
import test from "node:test";
import { setImmediate as tick } from "node:timers/promises";
import * as A from "../host/packages/abi.mjs";
import { PackagesTransport } from "../host/packages/transport.mjs";
import { DOLLY_ERRNO as errno } from "../page/process-constants.mjs";

const capacity = A.DOLLY_PACKAGES_CHUNK_CAPACITY;

// A package of SIZE bytes asked for, which the Worker sends as PIECES and then ends with END (done,
// or an error, as a hash mismatch at its end is); the kernel's side reads each chunk, and at the end
// of file or an error cancels the request as kernel.c does. Resolves to what the kernel got.
async function install(size, pieces, end = { done: true }) {
  const worker = new EventTarget(), replies = [{ size }, ...pieces.map(length => ({ value: new Uint8Array(length), done: false }))];
  let ended = false;
  worker.postMessage = () => {
    const reply = replies.shift();
    if (reply) return queueMicrotask(() => worker.dispatchEvent(new MessageEvent("message", { data: reply })));
    // The Worker's last step (the hash check) takes a turn of its own before it answers.
    setImmediate(() => { ended = true; worker.dispatchEvent(new MessageEvent("message", { data: end })); });
  };
  worker.terminate = () => {};
  const address = 8, base = new URL("https://example.invalid/fixture/");
  const transport = new PackagesTransport(new SharedArrayBuffer(address + A.DOLLY_PACKAGES_CHUNK_OFFSET + capacity), address,
    base, () => assert.fail("no other directory"), () => worker);
  const word = name => A[`DOLLY_PACKAGES_WORD_${name}`];
  const get = name => Atomics.load(transport.words, word(name)), put = (name, value) => Atomics.store(transport.words, word(name), value);
  const directory = new TextEncoder().encode(base.href);
  transport.directory.set(directory);
  transport.pin.fill(48);
  put("DIRECTORY_LENGTH", directory.length);
  put("KIND", A.DOLLY_PACKAGES_KIND_SNAPSHOT);
  put("REQUEST", 1);
  transport.service();
  let received = 0, outcome, early = false;
  for (let turn = 0; turn < 200 && !(outcome && get("COMPLETED") === 1); turn++) {
    await tick();
    if (get("CHUNK") === get("CONSUMED")) continue;
    assert.equal(outcome, undefined, "nothing comes after the end");
    if (!get("ERROR")) received += get("LENGTH");
    put("CONSUMED", get("CHUNK"));
    Atomics.notify(transport.words, word("CONSUMED"));
    if (get("EOF") || get("ERROR")) {
      outcome = get("ERROR") ? get("ERROR") : received === size ? "whole" : "wrong length";
      early = outcome === "whole" && !ended;
      put("CANCELLED", 1);
      transport.service();
    }
  }
  transport.close();
  return { received, outcome, early };
}

test("a package the Worker ends cleanly is whole, in one piece or in two", async () => {
  for (const [size, pieces] of [[7, [7]], [capacity, [capacity]], [capacity + 5, [capacity, 5]]]) {
    assert.deepEqual(await install(size, pieces), { received: size, outcome: "whole", early: false }, `${size} bytes`);
  }
});

test("a package whose hash fails as the Worker ends is an I/O error, not whole", async () => {
  for (const [size, pieces] of [[7, [7]], [capacity, [capacity]], [capacity + 5, [capacity, 5]]]) {
    const { outcome } = await install(size, pieces, { error: "packed snapshot integrity mismatch" });
    assert.equal(outcome, errno.EIO, `${size} bytes`);
  }
});

test("a stream with more after its size, too long or too short is an I/O error", async () => {
  assert.equal((await install(7, [7, 1])).outcome, errno.EIO, "an extra chunk");
  assert.equal((await install(7, [8])).outcome, errno.EIO, "too long");
  assert.equal((await install(8, [7])).outcome, errno.EIO, "too short");
});
