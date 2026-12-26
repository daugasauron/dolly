# Of sixteen recent mends six have no test, and the Mojo tests that guard two more are run by nobody

- STATUS: CLOSED
- PRIORITY: 160
- TAGS: audit,test,cher,gpu,parked

## State
Found by reading, 24 December 2026, at main 4a8ea7f9a. Nothing is changed. Sixteen mends of 14 to 22 December in `page/`, `kernel/`, `programs/`, `host/` and `demos/cher`. "Fails without it" was run in a copy where it says so, else read.

## The finding
**The test fails without the mend, as it should:**
- run: 73d606018 (`..;` in a path), 1297fa161 (thread's wait), f071f055a (poll's count)
- read: 27b9d7117 (module compiled twice), 19a9bf128 (amy remove), 9ceaa4090 (a call that ends its caller), be49e0cc8 (lost surface, in Chrome), 791df4c48 (queue writes)

**The test is right and nobody runs it.** No script, recipe or `package.json` names a Mojo test:
- 5a79f6fb3 (cher's swipe): `demos/cher/test/cher-desk.mojo` fails without it (run).
- 5c2b74b1d (a screen larger than the display): `demos/tina/test/bindings.mojo` calls `fit` by itself. The fault was that cher, phone-shell and solo did not; were one to read its records past `Input.read` again, no test would say so. Its second half, no frame for a refused size, has none.

Nine such files pass natively today in 112 seconds on two cores, nearly all of it compiling: five of aretha's, two of tina's, `cher-desk`, `phone-desk`. A tenth, `demos/whitney/test/text.mojo`, needs a font and an object file. Since tried: it and the terminal's `terminal-paint` pass too (A5-tests-nobody-starts).

**No test:**

| Mend | What would come back unseen |
| --- | --- |
| 206fd8642 | one program's flood of small calls holds the kernel from all others (25 ms for a frame's write instead of 4) |
| 41653baaf | a page's frame retires all presents: programs run faster than the page. This line was changed the wrong way once already (3d8304f1c), and it took a round to notice |
| caa619485 | cher polls each millisecond while a program covers it |
| 096630158 | cher sorts every frame time since its start: a stutter that grows over hours |
| 5cc136143 | packs read in 16 KiB pieces: installs fail on an iPhone. The test that shows it (`landing-browser.mjs webkit`) runs only when asked for, and passed in 5 of 20 runs without the mend |
| 927adb5b9 | solo ends when a present fails, or shows a window's old size |

Four of the six are about time or growth. The tests ask whether a thing comes out right, seldom how often or how long.

## Ways to reconcile
Recommended: the four files and the runner below, as they are. No rebuild, no browser. Each was tried in a copy of the files at main c43b4bd9c's tree: it passes, and fails with the mend undone (the three `.mjs` against the file as it was before its commit, five times each, always the same; the Mojo one with `FrameTimes`' two `clear()` taken out). The three `.mjs` also pass on round/0.1.12. They stand in `work/swarm/audit/scratch-A5/tests/`; `try.sh` there repeats the trial.

| Mend | File | Without the mend |
| --- | --- | --- |
| 41653baaf | `test/gpu-present.test.mjs` | fails: one page frame retires all three |
| 206fd8642 | `test/process-doorbell.test.mjs` | fails: "answered after 2000 of the flood's" |
| 5cc136143 | `test/snapshot-pieces.test.mjs` | fails: "pieces of 16384 bytes" |
| 096630158 | `demos/cher/test/frame-times.mojo` | fails: 250 kept, not 50 |

The three `.mjs` take the function out of its file by its first line, as `test/poll-packet.test.mjs` does; renamed, the test fails and says what it looked for.

The other two need more:
- caa619485: cher running in a browser with a program over it, and a count of its turns in its state file, which it does not write today.
- 927adb5b9: solo in a browser, a window resized under it (the size), and a graphics device lost (the failed present). It goes with A5-lost-device-nobody-comes-back.

### `test/gpu-present.test.mjs`
```js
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
```

### `test/process-doorbell.test.mjs`
```js
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { callFields, callFieldsOffset, controlBytes, controlWord } from "../page/process-control.mjs";

// The supervisor's doorbell loop, taken from its file, with two threads that only ring: one rings again
// before each of its calls is answered (a flood of small writes), and the other's one call is answered
// among them, not after them (206fd8642). Counted, not timed.
test("a thread's flood of calls does not hold the kernel from another thread's call", { timeout: 10_000 }, async () => {
  const source = await readFile(new URL("../page/process-supervisor.mjs", import.meta.url), "utf8");
  const [loop] = /^    const fields = new Float64Array\(control[\s\S]*?^    ring\(0, false.*\);\n/m.exec(source) ?? [];
  const [behind = ""] = /^  #behindOthers\([\s\S]*?^  }\n/m.exec(source) ?? [];
  assert.ok(loop, "page/process-supervisor.mjs has the doorbell loop");
  const Bells = new Function("callFields", "callFieldsOffset", "controlWord", `return class {
    constructor(answer) { this.answer = answer; }
    #message(process, message, thread) { if (message.type === "syscall") this.answer(thread); }
    listen(thread, worker, control, process = {}, pid = 1) {\n${loop}}\n${behind}}`)(callFields, callFieldsOffset, controlWord);
  const thread = () => {
    const control = new SharedArrayBuffer(controlBytes);
    return { control: new Int32Array(control), worker: {}, buffer: control };
  };
  const ring = ({ control }) => { Atomics.add(control, controlWord.doorbell, 1); Atomics.notify(control, controlWord.doorbell); };
  const flooding = thread(), other = thread(), calls = 2000;
  let answered = 0, before, bells;
  const finished = new Promise(resolve => {
    bells = new Bells(caller => {
      if (caller === other) return before = answered;
      if (++answered === 3) ring(other);
      if (answered < calls) ring(flooding); else setImmediate(resolve);
    });
    for (const each of [flooding, other]) bells.listen(each, each.worker, each.buffer);
    ring(flooding);
  });
  await finished;
  bells.turns?.channel.port1.close();
  assert.equal(answered, calls);
  assert.ok(before < 100, `the other thread's call was answered after ${before ?? calls} of the flood's`);
});
```

### `test/snapshot-pieces.test.mjs`
```js
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";

// A pack goes to its decompressor in large pieces: DecompressionStream gives each piece's output as one
// buffer, and WebKit in an iPhone's room for memories runs out of buffers under 512 KiB (5cc136143).
test("a pack is decompressed in pieces of half a MiB or more", async () => {
  const page = await readFile(new URL("../page/packaged-snapshot.mjs", import.meta.url), "utf8");
  const [source] = /^function streamOf\([\s\S]*?^}\n/m.exec(page) ?? [];
  assert.ok(source, "page/packaged-snapshot.mjs has streamOf");
  const bytes = Uint8Array.from({ length: 5_000_000 }, (_, index) => index * 7919 >>> 3), pieces = [];
  for await (const piece of new Function(`${source}return streamOf;`)()(bytes)) pieces.push(piece);
  assert.ok(pieces.slice(0, -1).every(piece => piece.length >= 512 * 1024), `pieces of ${pieces[0].length} bytes`);
  assert.deepEqual(Buffer.concat(pieces), Buffer.from(bytes));
});
```

### `demos/cher/test/frame-times.mojo`
```mojo
"""What a manager keeps of its frames' times: the current hundred, not every frame since it started
(096630158: sorting them all each hundredth frame cost 95 to 144 ms after four hours). Run:

mojo run -I demos/aretha -I demos/tina -I demos/cher demos/cher/test/frame-times.mojo"""

from screen import FrameTimes
from std.testing import assert_equal


def main() raises:
    var times = FrameTimes()
    for frame in range(250):
        times.shown("test", frame, frame)
    assert_equal(times.count, 250)
    assert_equal(len(times.frames), 50)
    assert_equal(len(times.draws), 50)
```

### The Mojo tests in the round: A5-tests-nobody-starts

## Done when
Undoing 41653baaf, 206fd8642 or 5cc136143 in a copy makes `npm run test:source` fail, and undoing 5a79f6fb3 or 096630158 makes the round's Mojo tests fail.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
