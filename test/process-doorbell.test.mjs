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
