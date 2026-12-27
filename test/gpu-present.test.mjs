import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { setTimeout as delay } from "node:timers/promises";

// The GPU Worker's own present and show, taken from its file, with the page's frame counter in the
// test's hand: frames a surface presents faster than the page shows them retire one a page frame, or a
// program is not paced by the page (3d8304f1c retired all, and 41653baaf took it back).
test("a page frame retires one presented frame, and all of a SHOW_NEWEST surface's", async () => {
  const worker = await readFile(new URL("../host/gpu/worker.mjs", import.meta.url), "utf8");
  const [present] = /^function present\(scope[\s\S]*?^}\n/m.exec(worker) ?? [], [show] = /^async function show\(scope[\s\S]*?^}\n/m.exec(worker) ?? [];
  assert.ok(present && show, "host/gpu/worker.mjs has present and show");
  const pageFrames = new Int32Array(new SharedArrayBuffer(4));
  const presented = new Function("pageFrames", `${present}${show}return present;`)(pageFrames);
  const frame = async () => { Atomics.add(pageFrames, 0, 1); Atomics.notify(pageFrames, 0); await delay(20); };
  const waiting = async newest => {
    const scope = { shows: [], frames: [], newest }, left = [];
    for (let i = 0; i < 3; i++) presented(scope, Promise.resolve());
    await delay(20);
    for (let i = 0; i < 4; i++) { left.push(scope.frames.length); await frame(); }
    return left;
  };
  assert.deepEqual(await waiting(false), [3, 2, 1, 0]);
  assert.deepEqual(await waiting(true), [3, 0, 0, 0]);
});
