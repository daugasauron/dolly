// every-byte in a session, on the graphics card: a pulled letter is a byte of the running banner, which goes on with it;
// a command's button runs it, and what its programs' calls carried is there to be shown; the file a compiler makes gets its lot.
// Usage: [DOLLY_BROWSER=firefox] node demos/every-byte/test/every-byte-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint } from "../../browser.mjs";
import { click, until, windowSession } from "../../cher/test/windows.mjs";
import { shell } from "../../landing/test/landing.mjs";
import { put } from "../../../test/browser.mjs";

// A tape (tape.c's records) of a program that writes COUNT files, each opened, written and closed at one and the same time.
function tapeAtOneTime(count) {
  const bytes = [];
  const call = (operation, time, result, request, answer = []) => {
    const kept = [...request, ...answer], head = new DataView(new ArrayBuffer(48));
    head.setUint32(0, operation, true), head.setUint32(4, 48 + kept.length + 7 & ~7, true);
    for (const [at, value] of [[8, time], [16, time], [24, result]]) head.setBigInt64(at, BigInt(value), true);
    for (const [at, value] of [[32, request.length], [36, request.length], [40, answer.length]]) head.setUint32(at, value, true);
    bytes.push(...new Uint8Array(head.buffer), ...kept, ...Array(-kept.length & 7).fill(0));
  };
  const words = (...values) => [...new Uint8Array(Uint32Array.from(values).buffer)];
  const [open, write, close, exit, path] = [32, 17, 18, 5, k => [...new TextEncoder().encode(`/workspace/one-time-${k}`)]];
  for (let k = 0; k < count; k++) {
    call(open, 1, 8, [...words(0xffffffff, 2 | 4, 0, path(k).length), ...path(k)], words(3, 0));
    call(write, 1, 8, [...words(3, 0, 5, 0), ...new TextEncoder().encode("hello")], words(5, 0));
    call(close, 1, 0, words(3, 0));
  }
  call(exit, 2, 0, words(0, 0));
  return Uint8Array.from(bytes);
}

const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) await demoTest("every-byte", { image: "system", webgpu: "window", browser, launch: launch[browser], timeout: 280_000 }, async ({ server, open }) => {
  const { page, submit } = await open({ ...await windowSession(server, ["every-byte-build", "every-byte-tape", "whitney-fonts"], ["console", "dso", "threads"]),
    viewport: { width: 1280, height: 800 } });
  const said = async command => (await shell(page, command)).output;
  const told = async (pattern, what) => until(what, async () => (await said("cat /tmp/every-byte/state 2> /dev/null")).match(pattern), 60_000);
  // The demo's terminal gets a shell of its own that tapes; this test's shells do not.
  await said("cp $(command -v slop) /tmp/slop && taped /usr/lib/every-byte/tape.wasm /tmp/slop /usr/libexec/dolly/process-bin/compiler $(command -v ls) $(command -v grep) $(command -v wc)");
  await submit(`printf '#include <stdio.h>\\nint main(void) { puts("hello"); }\\n' > hello.c`);
  submit("export DOLLY_WINDOWS=/dev/win; solo & SHELL=/tmp/slop every-byte 2> /tmp/errors; true").catch(() => {});
  await told(/^banner [1-9]\d* .*HELLO/m, "the banner's letters");

  const [x, y, wide, high] = (await told(/^letters (\d+) (\d+) (\d+) (\d+)$/m, "where the letters are")).slice(1).map(Number);
  const letter = [x + 1.5 * wide, y + high / 2];
  await page.mouse.move(...await framePoint(page, ...letter));
  await page.mouse.down();
  await page.mouse.move(...await framePoint(page, letter[0], letter[1] + high / 2), { steps: 5 });
  await page.mouse.up();
  const changed = await told(/^banner \d+ .*H([^E ])LLO.*\nanswered (\d+)$/m, "the banner with the pulled letter");
  assert.ok(Number(changed[2]) < 250, `the banner took ${changed[2]} ms`);

  const button = (await told(/^button 0 (\d+) (\d+)$/m, "the first command's button")).slice(1).map(Number);
  await click(page, ...button);
  await told(/^carry \d+ ls out [1-9]\d* pipe[^]*^carry \d+ wc out [1-9]\d* terminal/m, "ls's names in the pipe, and wc's number on the screen");

  // A browser's clock gives several calls one time: they stay in their order, or a file is closed before it is written.
  const files = Number((await told(/^prompt 1\nfiles (\d+)$/m, "the shell at its prompt, and the files"))[1]);
  await put(async command => (await shell(page, command)).status, "/tape/9999999-0000000000000001", tapeAtOneTime(20));
  const compile = (await told(new RegExp(`^files ${files + 20}$[^]*^button 1 (\\d+) (\\d+)$`, "m"), "a lot for each file of the tape")).slice(1).map(Number);

  await click(page, ...compile);
  await told(new RegExp(`^commands 2\\n[^]*^files ${files + 21}$[^]*^carry \\d+ a.out out 6 terminal`, "m"), "a lot for a.out, and its word on the screen");
  assert.equal(await said("cat /tmp/errors"), "");
});
