// The Worker's end of dropped files against a guest that lies in the mailbox: each file goes to one request at most,
// and to none after the user's Cancel.
import assert from "node:assert/strict";
import test from "node:test";
import { UploadTransport } from "../host/upload/transport.mjs";
import { numbered, workerDrops } from "../host/upload/drop.mjs";
import { DOLLY_UPLOAD_CHUNK_CAPACITY as capacity, DOLLY_UPLOAD_WORD_REQUEST as REQUEST, DOLLY_UPLOAD_WORD_CANCELLED as CANCELLED,
  DOLLY_UPLOAD_WORD_CHUNK as CHUNK, DOLLY_UPLOAD_WORD_CONSUMED as CONSUMED, DOLLY_UPLOAD_WORD_LENGTH as LENGTH, DOLLY_UPLOAD_WORD_ERROR as ERROR,
  DOLLY_UPLOAD_WORD_EOF as EOF, DOLLY_UPLOAD_WORD_NAME as NAME } from "../host/upload/abi.mjs";

const until = async predicate => {
  for (let tries = 0; tries < 400; tries++) {
    if (predicate()) return;
    await new Promise(resolve => setTimeout(resolve, 5));
  }
  throw new Error("timed out");
};

// `program` plays the command the Worker starts: it gets this end of the mailbox and returns an exit status.
function fixture(program) {
  let pickers = 0;
  const transport = new UploadTransport(new SharedArrayBuffer(capacity + 128), 64, () => { pickers++; return null; }), { words } = transport;
  const said = [], commands = [];
  const guest = {
    words, transport,
    ask(sequence = Atomics.load(words, REQUEST) + 1) {
      Atomics.store(words, CONSUMED, Atomics.load(words, CHUNK));
      Atomics.store(words, REQUEST, sequence);
      return transport.poll();
    },
    // One request to its end: the file's name and text, or the error. `refuse(name)` cancels it at the name.
    async take(refuse = () => false) {
      const polled = guest.ask();
      let name = "", text = "";
      for (;;) {
        await until(() => Atomics.load(words, CHUNK) !== Atomics.load(words, CONSUMED));
        const chunk = Buffer.from(transport.bytes.slice(0, Atomics.load(words, LENGTH))).toString();
        const error = Atomics.load(words, ERROR), end = Atomics.load(words, EOF);
        if (Atomics.load(words, NAME)) name = chunk; else text += chunk;
        const refused = name && refuse(name);
        Atomics.store(words, CONSUMED, Atomics.load(words, CHUNK));
        Atomics.notify(words, CONSUMED);
        if (refused) { // As the kernel does: the name is consumed, and the request retired a moment after.
          await until(() => Atomics.load(words, CHUNK) !== Atomics.load(words, CONSUMED));
          Atomics.store(words, CANCELLED, Atomics.load(words, REQUEST));
          transport.retire(); await polled; return null;
        }
        if (end) { await polled; return { name, text, error }; }
      }
    },
  };
  const drops = workerDrops({ transport, send: message => said.push(message),
    spawn: async command => { commands.push(command); return { status: await program(guest) }; } });
  return { guest, drops, said, commands, pickers: () => pickers, ended: () => said.filter(({ type }) => type === "upload-drop-ended") };
}
const files = (...names) => names.map(name => new File([`text of ${name}`], name));

test("dropped files go one after the other, the command constant whatever their names", async () => {
  const taken = [];
  const { drops, commands, ended } = fixture(async guest => { taken.push(await guest.take()); return 0; });
  await drops.add(files("a; rm -rf ~", "$(b).txt"));
  assert.deepEqual(taken, [{ name: "a; rm -rf ~", text: "text of a; rm -rf ~", error: 0 }, { name: "$(b).txt", text: "text of $(b).txt", error: 0 }]);
  assert.deepEqual(commands, [["/bin/upload", "/workspace/"], ["/bin/upload", "/workspace/"]]);
  assert.deepEqual(ended().map(({ name, outcome }) => [name, outcome]), [["a; rm -rf ~", "in"], ["$(b).txt", "in"]]);
});

test("a name that is taken gets a number before its ending, and the next file goes on", async () => {
  const there = new Set(["report.pdf", "report (1).pdf"]);
  const { drops, ended } = fixture(async guest => {
    const got = await guest.take(name => there.has(name));
    if (got) there.add(got.name);
    return got ? 0 : 1;
  });
  await drops.add(files("report.pdf", "other"));
  assert.deepEqual(ended().map(({ name, outcome }) => [name, outcome]), [["report (2).pdf", "in"], ["other", "in"]]);
  assert.deepEqual([".profile", "Makefile"].map(name => numbered(name, 1)), [".profile (1)", "Makefile (1)"]);
});

test("one file answers one request: the next asks the user, however the sequence jumps", async () => {
  const { drops, pickers, guest } = fixture(async guest => {
    assert.equal((await guest.take()).text, "text of once");
    // Again at once, then after request and cancelled jumped by many in one tick.
    assert.equal((await guest.take()).text, "");
    Atomics.store(guest.words, REQUEST, 4000);
    Atomics.store(guest.words, CANCELLED, 4000);
    await guest.transport.poll();
    assert.equal(guest.transport.active, null);
    return 0;
  });
  await drops.add(files("once"));
  assert.equal(pickers(), 1);
  assert.equal(guest.transport.offered, null);
});

test("a retired request takes no file, and a program that never asks leaves none behind", async () => {
  const { drops, guest, ended } = fixture(async guest => {
    Atomics.store(guest.words, CANCELLED, 7);
    await guest.ask(7);
    assert.ok(guest.transport.offered, "a retired request took the file");
    return 127;
  });
  await drops.add(files("kept"));
  assert.equal(guest.transport.offered, null);
  assert.match(ended()[0].outcome, /no upload command/);
});

test("Cancel ends what waits: a program that asks afterwards gets nothing, and no picker opens", async () => {
  let got;
  const { drops, pickers, commands, ended } = fixture(async guest => { drops.cancel(); got = await guest.take(); return 1; });
  await drops.add(files("one", "two", "three"));
  assert.equal(got.text + got.name, "");
  assert.ok(got.error > 0);
  assert.equal(pickers(), 0);
  assert.equal(commands.length, 1);
  assert.deepEqual(ended().map(({ count }) => count), [3]);
});

test("a file the browser cannot read is said once, and no other name is tried", async () => {
  const { drops, commands, ended } = fixture(async guest => { assert.ok((await guest.take()).error > 0); return 1; });
  const [gone] = files("gone");
  gone.stream = () => new ReadableStream({ type: "bytes", pull() { throw new Error("NotFoundError"); } });
  await drops.add([gone]);
  assert.equal(commands.length, 1);
  assert.match(ended()[0].outcome, /could not read/);
});

test("files dropped during a transfer are counted by its Cancel", async () => {
  const { drops, ended } = fixture(async guest => {
    void drops.add(files("three", "four"));
    drops.cancel();
    await guest.take();
    return 1;
  });
  await drops.add(files("one", "two"));
  assert.equal(ended().reduce((sum, { count }) => sum + count, 0), 4);
});

test("a command that cannot start is said, and nothing rejects", async () => {
  const { drops, ended } = fixture(() => { throw new Error("Dolly process limit reached"); });
  await drops.add(files("a", "b"));
  assert.equal(ended().length, 2);
  assert.ok(ended().every(({ outcome }) => outcome !== "in"));
});
