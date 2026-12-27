import assert from "node:assert/strict";
import test from "node:test";
import { DOLLY_ERRNO as E } from "../page/process-constants.mjs";
import * as D from "../host/download/abi.mjs";
import { worker as downloads } from "../host/download/download.mjs";
import { ClipboardTransport, browser as clipboardPage } from "../host/clipboard/clipboard.mjs";
import { DOLLY_CLIPBOARD_CAPACITY, DOLLY_CLIPBOARD_HEADER_SIZE, DOLLY_CLIPBOARD_WORD_LENGTH } from "../host/clipboard/abi.mjs";
import { browser as consolePage, worker as consoleWorker } from "../host/console/console.mjs";
import { DOLLY_CONSOLE_TRANSFER_BYTES } from "../host/console/abi.mjs";
import { bootFiles } from "../host/runtime/boot-files.mjs";

const encoder = new TextEncoder(), shared = pages => new WebAssembly.Memory({ initial: pages, maximum: pages, shared: true });

test("download: at most four offers wait, each of a name that hides nothing, from bytes of Wasm memory", () => {
  const memory = shared(1), sent = [], pending = new SharedArrayBuffer(4);
  const dispatch = downloads({ send: message => sent.push(message), get: () => ({ memory }), configuration: { pending } }).bindings["env.dolly_download_dispatch"];
  const open = name => {
    const bytes = typeof name === "string" ? encoder.encode(name) : name;
    new Uint8Array(memory.buffer, 8, bytes.length).set(bytes);
    return dispatch(D.DOLLY_DOWNLOAD_OPEN, 8n, BigInt(bytes.length));
  };
  for (const name of ["", ".", "..", "a/b", "a\\b", "a\n", "a\0", "a\u202egnp.exe", "a\u2066", "x".repeat(256), Uint8Array.of(0xff)]) {
    assert.equal(open(name), -E.EINVAL, JSON.stringify(name));
  }
  assert.equal(dispatch(D.DOLLY_DOWNLOAD_WRITE, 8n, 1n), -E.EBADF);
  assert.equal(open("a"), 0);
  assert.equal(open("b"), -E.EBUSY, "one file at a time");
  for (const [address, size] of [[-1n, 1n], [65536n, 1n], [65535n, 2n], [2n ** 62n, 1n], [8n, 0n], [8n, -1n]]) {
    assert.equal(dispatch(D.DOLLY_DOWNLOAD_WRITE, address, size), -E.EINVAL, `${address} ${size}`);
  }
  assert.equal(dispatch(D.DOLLY_DOWNLOAD_CLOSE, 8n, 1n), -E.EINVAL);
  assert.equal(dispatch(99, 0n, 0n), -E.EINVAL);
  assert.equal(dispatch(D.DOLLY_DOWNLOAD_CLOSE, 0n, 0n), 0);
  for (const name of ["b", "c", "d"]) { assert.equal(open(name), 0); dispatch(D.DOLLY_DOWNLOAD_CLOSE, 0n, 0n); }
  assert.equal(open("e"), -E.EBUSY, "a fifth offer");
  Atomics.sub(new Int32Array(pending), 0, 1); // The page's, at the user's click.
  assert.equal(open("e"), 0);
  assert.equal(dispatch(D.DOLLY_DOWNLOAD_ABORT, 0n, 0n), 0);
  assert.equal(open("f"), 0, "an aborted file is no offer");
  assert.equal(sent.filter(({ type }) => type === "download").length, 4);
});

test("clipboard: a mailbox of Wasm memory, at most its capacity, and only text", () => {
  const size = DOLLY_CLIPBOARD_HEADER_SIZE + DOLLY_CLIPBOARD_CAPACITY, buffer = new SharedArrayBuffer(size + 64);
  for (const at of [0, -4, 66, 68, NaN, 2 ** 53]) assert.throws(() => new ClipboardTransport(buffer, at), /invalid clipboard mailbox/, String(at));
  const transport = new ClipboardTransport(buffer, 64);
  new Uint8Array(buffer, 64 + DOLLY_CLIPBOARD_HEADER_SIZE).fill(97);
  for (const length of [-1, DOLLY_CLIPBOARD_CAPACITY + 1]) {
    Atomics.store(transport.words, 16 + DOLLY_CLIPBOARD_WORD_LENGTH, length);
    assert.equal(transport.read().length, DOLLY_CLIPBOARD_CAPACITY);
  }
  assert.equal(transport.write("b".repeat(DOLLY_CLIPBOARD_CAPACITY + 1)), false);
  transport.text[0] = 0xff;
  assert.equal(transport.read(), null);
});

test("clipboard: a copy reaches the browser only on a page with the focus and the user's activation", t => {
  const written = [], state = { focus: true, active: true };
  for (const [name, value] of Object.entries({ document: { documentElement: { dataset: {} }, hasFocus: () => state.focus },
    navigator: { clipboard: { writeText: async text => { written.push(text); } }, userActivation: { get isActive() { return state.active; } } } })) {
    const own = Object.getOwnPropertyDescriptor(globalThis, name);
    Object.defineProperty(globalThis, name, { configurable: true, value });
    t.after(() => own ? Object.defineProperty(globalThis, name, own) : delete globalThis[name]);
  }
  const copy = clipboardPage({ send() {}, get: () => ({ pastes() {} }), showStatus() {} }).messages["clipboard-copy"];
  for (const [focus, active] of [[false, true], [true, false], [false, false], [true, true]]) {
    Object.assign(state, { focus, active });
    copy({ text: `${focus} ${active}` });
  }
  assert.deepEqual(written, ["true true"]);
  assert.throws(() => copy({ text: { toString: () => "x" } }), /invalid clipboard copy/);
});

test("console: a kernel that always has more is read a window a tick, and not at all while the page's reader waits", async () => {
  const memory = shared(3), window = 4 * 1024 * 1024, toPage = [], toWorker = [];
  const side = consoleWorker({ send: message => toPage.push(message), get: () => ({ memory, serviceDeferred() {} }) });
  let reads = 0;
  side.imageRestored({ supervisor: { spawn: (argv, { start }) => (start(8), new Promise(() => {})) }, kernel: { dolly_console_transfer_address: () => 1024n,
    dolly_console_open: () => 1, dolly_console_spawn: () => 1, dolly_console_close() {},
    dolly_console_read: () => (reads++, BigInt(DOLLY_CONSOLE_TRANSFER_BYTES)) } });
  const page = consolePage({ send: message => toWorker.push(message), ask: async message => side.messages[message.type](message) });
  const held = await page.page.openConsole({ argv: ["/bin/yes"] });
  side.service();
  assert.equal(reads * DOLLY_CONSOLE_TRANSFER_BYTES, window);
  for (const message of toPage.splice(0)) page.messages[message.type]?.(message);
  assert.deepEqual(toWorker, [{ type: "console-pause", id: 1, descriptor: 1 }]);
  side.messages["console-pause"](toWorker.pop());
  side.service();
  assert.equal(reads * DOLLY_CONSOLE_TRANSFER_BYTES, window, "read while paused");
  const reader = held.output.getReader();
  for (let bytes = 0; bytes < window;) bytes += (await reader.read()).value.length;
  await new Promise(setImmediate);
  assert.deepEqual(toWorker, [{ type: "console-resume", id: 1, descriptor: 1 }]);
});

test("a boot file is read from the kernel at most as long as its reader allows", () => {
  const memory = shared(1), freed = [];
  let size;
  const files = bootFiles({ malloc: () => 1024n, free: address => freed.push(address), dolly_read_file: () => size }, memory);
  for (const [answer, reason] of [[17, /larger than 16 bytes/], [-E.EFBIG, /larger than 16 bytes/], [-E.ENOENT, /could not read/]]) {
    size = answer;
    assert.throws(() => files.read("/etc/dolly/image", 16), reason);
  }
  size = 16;
  assert.equal(files.read("/etc/dolly/image", 16).length, 16);
  assert.equal(freed.length, 8);
});
