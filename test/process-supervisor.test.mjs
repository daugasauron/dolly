// The process supervisor (page/process-supervisor.mjs) against a kernel and process Workers under
// an attacker's control: what each may hand it, and what it must refuse.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test, { after } from "node:test";
import { controlWord, callFields, callFieldsOffset } from "../page/process-control.mjs";
import { DollyProcessSupervisor } from "../page/process-supervisor.mjs";
import { DOLLY_ERRNO, DOLLY_PROCESS_PACKET_LIMIT, DOLLY_PROCESS_SPAWN } from "../page/process-constants.mjs";
import { parseWasmInterface } from "../page/wasm-interface.mjs";
import { DOLLY_PROCESS_EVENT_KIND_SHIFT, DOLLY_PROCESS_EVENT_LAUNCH } from "../host/runtime/abi.mjs";

const program = await readFile(new URL("../build/process-minimal.wasm", import.meta.url));
const contract = parseWasmInterface(await readFile(new URL("../dist/dolly-process-0.wasm", import.meta.url)));
const gate = new WebAssembly.Module(Uint8Array.of(0, 97, 115, 109, 1, 0, 0, 0));
const imageAddress = 4096, mailboxAddress = 65536, memoryBytes = 8 * 1024 * 1024;
const anotherOperation = 77, supervisors = [];
after(() => supervisors.forEach(supervisor => supervisor.dispose()));

class FakeWorker extends EventTarget {
  terminated = false;
  postMessage(message) { this.configured = message; }
  terminate() { this.terminated = true; }
  send(data) { this.dispatchEvent(Object.assign(new Event("message"), { data })); }
  // The process's Worker started, or made a call: its fields, its sequence, its doorbell.
  ring({ started = false, sequence, call = sequence, ...fields }) {
    const words = new Int32Array(this.configured.control, 0, 8), numbers = new Float64Array(this.configured.control, callFieldsOffset);
    if (started) Atomics.store(words, controlWord.started, 1);
    callFields.forEach((name, index) => { numbers[index] = fields[name] ?? 0; });
    if (sequence !== undefined) {
      Atomics.store(words, controlWord.call, call);
      Atomics.store(words, controlWord.doorbell, sequence);
    }
    Atomics.notify(words, controlWord.doorbell);
  }
  get answered() { return new Int32Array(this.configured.control)[controlWord.answered]; }
  get answer() { return new Int32Array(this.configured.control)[controlWord.resultLow]; }
}

// A kernel that answers 0 to all it is not told to answer otherwise.
function world(answers = {}, threads = undefined) {
  const memory = new WebAssembly.Memory({ initial: memoryBytes / 65536 }), workers = [], failures = [], events = [];
  new Uint8Array(memory.buffer).set(program, imageAddress);
  let heap = mailboxAddress + DOLLY_PROCESS_PACKET_LIMIT;
  const functions = {
    dolly_process_mailbox_address: () => BigInt(mailboxAddress),
    dolly_process_spawn_serialized: () => 7,
    dolly_process_next_event: () => events.shift() ?? 0n,
    dolly_process_service_milliseconds: () => -1,
    dolly_process_image_size: () => BigInt(program.length),
    dolly_process_image_block: () => BigInt(imageAddress),
    dolly_process_image_version: () => 0n,
    dolly_process_memory_limit: () => (1n << 63n) - 1n,
    dolly_process_dispatch: () => 0n,
    malloc: size => { const at = heap; heap += Number(size); return at > memoryBytes - Number(size) ? 0n : BigInt(at); },
    dolly_process_worker_failed: (pid, length) => {
      failures.push(new TextDecoder().decode(new Uint8Array(memory.buffer, mailboxAddress, Number(length))));
      return 0;
    },
    dolly_process_collect: () => 126,
    ...answers,
  };
  const kernel = new Proxy({}, { get: (_, name) => functions[name] ?? (() => 0) });
  const supervisor = new DollyProcessSupervisor(kernel, memory, { shared: gate, unshared: gate }, new URL("blob:process"), contract,
    { modules: new Map() }, () => {}, threads, new Map(), () => { const worker = new FakeWorker(); workers.push(worker); return worker; });
  supervisors.push(supervisor);
  const launch = pid => events.push(BigInt(DOLLY_PROCESS_EVENT_LAUNCH) << BigInt(DOLLY_PROCESS_EVENT_KIND_SHIFT) | BigInt(pid));
  return { supervisor, workers, failures, events, launch, functions };
}
const until = async (condition, what) => {
  for (let turn = 0; turn < 400; turn++) { if (condition()) return; await new Promise(resolve => setTimeout(resolve, 5)); }
  assert.fail(`never: ${what}`);
};
// One running process, its Worker started.
async function running(answers) {
  const given = world(answers);
  given.launch(7);
  given.ending = given.supervisor.spawn(["/bin/x"]).then(() => "ended", error => error);
  await until(() => given.workers.length || given.failures.length, "a Worker for the process");
  given.worker = given.workers[0];
  if (given.worker) { given.worker.ring({ started: true }); await new Promise(resolve => setTimeout(resolve, 5)); }
  return given;
}

test("a call is dispatched and answered; one with a field out of its range ends the process, undispatched", async () => {
  const dispatched = [];
  const good = { sequence: 1, operation: anotherOperation, requestSize: 16, responseCapacity: 8 };
  const answers = { dolly_process_dispatch: (...given) => { dispatched.push(given); return 5n; } };
  const fine = await running(answers);
  fine.worker.ring(good);
  await until(() => fine.worker.answered === 1, "the answer");
  assert.deepEqual([fine.worker.answer, dispatched.length, fine.failures.length], [5, 1, 0]);
  for (const wrong of [
    { requestSize: DOLLY_PROCESS_PACKET_LIMIT + 1 }, { responseCapacity: DOLLY_PROCESS_PACKET_LIMIT + 1 },
    { operation: -1 }, { operation: 1.5 }, { requestSize: -1 }, { requestSize: NaN }, { responseCapacity: -8 },
    { requestAddress: -1 }, { responseAddress: 2 ** 53 }, { memoryBytes: -65536 }, { memoryBytes: Infinity },
    { sequence: -3, call: -3 }, { call: 2 },
  ]) {
    dispatched.length = 0;
    const { worker, failures } = await running(answers);
    worker.ring({ ...good, ...wrong });
    await until(() => failures.length, `a refusal of ${JSON.stringify(wrong)}`);
    assert.match(failures[0], /sent an invalid syscall/);
    assert.deepEqual([dispatched.length, worker.terminated], [0, true], JSON.stringify(wrong));
  }
});

test("a kernel's answer longer than the response's room ends the process and is not handed on", async () => {
  const { worker, failures } = await running({ dolly_process_dispatch: () => 9n });
  worker.ring({ sequence: 1, operation: anotherOperation, responseCapacity: 8 });
  await until(() => failures.length, "a refusal");
  assert.match(failures[0], /overfilled/);
  assert.ok(worker.terminated);
});

test("a Worker speaks for its own process and thread alone, in the words the supervisor knows", async () => {
  for (const message of [{ type: "finished", pid: 8, tid: 0 }, { type: "finished", pid: 7, tid: 1 }, null, { type: "sudo", pid: 7, tid: 0 },
    { type: "thread-finished", pid: 7, tid: 0, result: 0n }]) {
    const exits = [], { worker, failures } = await running({ dolly_process_worker_exited: pid => { exits.push(pid); return 0; } });
    worker.send(message);
    assert.deepEqual([failures.length, exits.length, worker.terminated], [1, 0, true], JSON.stringify(message?.type));
  }
});

test("an executable is copied from inside the kernel's memory alone", async () => {
  for (const [answer, value] of [["size", 7n], ["size", 1n << 60n], ["size", -5n], ["block", 0n], ["block", -4096n],
    ["block", BigInt(memoryBytes - program.length + 1)], ["block", 1n << 60n], ["consumed", 1]]) {
    const { workers, failures } = await running({ [`dolly_process_image_${answer}`]: () => value });
    assert.deepEqual([workers.length, failures.length], [0, 1], `${answer} ${value}`);
    assert.match(failures[0], /cannot read the executable|supplied an invalid executable|did not release executable/, `${answer} ${value}`);
  }
});

test("the kernel's mailbox lies inside its memory", () => {
  for (const address of [0n, -1n, BigInt(memoryBytes - DOLLY_PROCESS_PACKET_LIMIT + 1), 1n << 60n])
    assert.throws(() => world({ dolly_process_mailbox_address: () => address }), /invalid process mailbox/, `${address}`);
});

test("a process the kernel names is one it can name: once, above 0, its parent the one that spawned it", async () => {
  for (const answers of [{ dolly_process_spawn_serialized: () => 0 }, { dolly_process_spawn_flags: () => -3 }, { dolly_process_parent: () => 9 }])
    await assert.rejects(async () => world(answers).supervisor.spawn(["/bin/x"]), /invalid process/);
  const { supervisor } = await running();
  await assert.rejects(async () => supervisor.spawn(["/bin/x"]), /invalid process 7/);
  await assert.rejects(async () => world({ dolly_process_spawn_serialized: () => -DOLLY_ERRNO.ENOENT }).supervisor.spawn(["/bin/x"]), /ENOENT/);
});

test("an event of no known kind is refused", async () => {
  const { supervisor, events } = world();
  events.push(99n << BigInt(DOLLY_PROCESS_EVENT_KIND_SHIFT) | 7n);
  // spawn asks for the kernel's events before it returns its promise, which nobody has now.
  assert.throws(() => supervisor.spawn(["/bin/x"]), /unknown event/);
  supervisor.processes.get(7).reject = () => {};
});

// Processes 7 and on, each spawned by the page and running.
async function many(count) {
  const dispatched = [], given = world({ malloc: () => BigInt(mailboxAddress), dolly_process_dispatch: () => { dispatched.push(1); return 0n; } });
  for (let pid = 7; pid < 7 + count; pid++) {
    given.functions.dolly_process_spawn_serialized = () => pid;
    given.launch(pid);
    given.supervisor.spawn(["/bin/x"]).catch(() => {});
  }
  await until(() => given.workers.length === count, `${count} Workers`);
  given.workers[0].ring({ started: true });
  return { ...given, dispatched };
}
const answers = () => new Promise(resolve => setTimeout(resolve, 60));

test("past 56 processes the page's spawn is refused and a program's waits, whatever the kernel would answer", async () => {
  const { supervisor, workers: [worker], dispatched } = await many(56);
  assert.throws(() => supervisor.spawn(["/bin/x"]), /process limit reached/);
  worker.ring({ sequence: 1, operation: DOLLY_PROCESS_SPAWN, requestSize: 64, responseCapacity: 8 });
  await answers();
  assert.deepEqual([dispatched.length, worker.answered], [0, 0]);
});

test("a kernel that announces 500 processes gets 56 Workers", async () => {
  const { supervisor, workers, launch, functions, failures, worker } = await running({ malloc: () => BigInt(mailboxAddress) });
  functions.dolly_process_parent = pid => pid === 7 ? 0 : 7;
  for (let pid = 8; pid < 507; pid++) launch(pid);
  worker.ring({ sequence: 1, operation: anotherOperation });
  await until(() => workers.length === 56 && failures.length === 444, "the refusals");
  await answers();
  assert.equal(workers.length, 56);
  assert.match(failures[0], /was refused: process limit reached/);
  assert.ok(supervisor.processes.size <= 56);
});

test("a program with a child running spawns no other while 4 GiB are in use", async () => {
  for (const [memory, answered] of [[1024 ** 3, 2], [4 * 1024 ** 3, 1]]) {
    const { launch, functions, workers, worker, supervisor } = await running();
    functions.dolly_process_parent = pid => pid === 8 ? 7 : 0;
    launch(8);
    worker.ring({ sequence: 1, operation: anotherOperation, memoryBytes: memory });
    await until(() => workers.length === 2 && supervisor.processes.size === 2, "the child");
    worker.ring({ sequence: 2, operation: DOLLY_PROCESS_SPAWN, memoryBytes: memory });
    await answers();
    assert.equal(worker.answered, answered, `${memory} bytes`);
  }
});

// A threaded process whose main thread is 1; the kernel answers its spawn of a thread with the words given.
async function threaded(tid, high = 0, result = 8n) {
  const workers = [], operations = { spawn: 90 };
  const given = world({}, { operations, threaded: () => true, attach: () => 1, available: () => true, unstarted() {},
    create: () => { const worker = new FakeWorker(); workers.push(worker); return worker; }, release: worker => worker.terminate(),
    retired: () => 0,
    dispatch: () => {
      new Uint32Array(given.supervisor.kernelMemory.buffer, given.supervisor.processes.get(7).mailbox, 2).set([tid, high]);
      return result;
    } });
  given.launch(7);
  given.supervisor.spawn(["/bin/x"]).catch(() => {});
  await until(() => workers.length || given.failures.length, "the main thread's Worker");
  const [worker] = workers, { port1 } = new MessageChannel();
  worker.ring({ started: true });
  const words = new Int32Array(worker.configured.control);
  words[controlWord.call] = 1;
  worker.send({ type: "syscall", pid: 7, tid: 1, sequence: 1, operation: operations.spawn, requestAddress: 0, requestSize: 8,
    responseAddress: 0, responseCapacity: 16, memoryBytes: 0, port: port1 });
  port1.close();
  return { ...given, workers, worker };
}

test("a thread the kernel names is a new one of the process, or the process ends with every Worker it has", async () => {
  const { workers, failures, worker, supervisor } = await threaded(2);
  assert.deepEqual([workers.length, failures.length, worker.answered], [2, 0, 1]);
  assert.deepEqual([...supervisor.processes.get(7).threads.keys()], [1, 2]);
  for (const wrong of [[1], [0], [0x80000000], [2, 1], [2, 0, 7n], [2, 0, 16n]]) {
    const { workers, failures } = await threaded(...wrong);
    assert.deepEqual([workers.length, failures.length], [1, 1], `${wrong}`);
    assert.match(failures[0], /invalid kernel thread/);
    assert.ok(workers[0].terminated);
  }
});

test("a process that has ended is not ended again by what its Workers sent before", async () => {
  const ended = [], { worker, failures, supervisor } = await running({ dolly_process_worker_exited: pid => { ended.push(pid); return 0; }, dolly_process_collect: () => 0 });
  const message = worker => worker.dispatchEvent(Object.assign(new Event("message"), { data: { type: "finished", pid: 7, tid: 0 } }));
  message(worker);
  message(worker);
  assert.deepEqual([ended, failures.length, supervisor.processes.size, worker.terminated], [[7], 0, 0, true]);
});
