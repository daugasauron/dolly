// every-byte in a session, on the graphics card: a pulled letter is a byte of the running banner, which goes on with it;
// a command's button runs it, and what its programs' calls carried is there to be shown; the file a compiler makes gets its lot.
// Usage: [DOLLY_BROWSER=firefox] node demos/every-byte/test/every-byte-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint } from "../../browser.mjs";
import { click, until, windowSession } from "../../cher/test/windows.mjs";
import { shell } from "../../landing/test/landing.mjs";
import { put } from "../../../test/browser.mjs";

// Tapes (tape.c's records): of a program that writes COUNT files, each opened, written and closed at one and the same time; and of one
// that starts another in /workspace, whose clock is behind and which writes a file there.
function tape(calls) {
  const bytes = [];
  const call = (operation, time, result, request, answer = []) => {
    const kept = [...request, ...answer], head = new DataView(new ArrayBuffer(48));
    head.setUint32(0, operation, true), head.setUint32(4, 48 + kept.length + 7 & ~7, true);
    for (const [at, value] of [[8, time], [16, time], [24, result]]) head.setBigInt64(at, BigInt(value), true);
    for (const [at, value] of [[32, request.length], [36, request.length], [40, answer.length]]) head.setUint32(at, value, true);
    bytes.push(...new Uint8Array(head.buffer), ...kept, ...Array(-kept.length & 7).fill(0));
  };
  const words = (...values) => [...new Uint8Array(Uint32Array.from(values).buffer)];
  const text = string => [...new TextEncoder().encode(string)];
  calls({
    writes(path, time) {
      call(32, time, 8, [...words(0xffffffff, 2 | 4, 0, path.length), ...text(path)], words(3, 0));
      call(17, time, 8, [...words(3, 0, 5, 0), ...text("hello")], words(5, 0));
      call(18, time, 0, words(3, 0));
    },
    starts(pid, path, folder, time) {
      call(64, time, 8, [...words(0, 0, 0, folder.length, 0, 1, 0, path.length, ...Array(10).fill(0)), ...text(path + folder)], words(pid, 0));
    },
    ends(time) { call(5, time, 0, words(0, 0)); },
  });
  return Uint8Array.from(bytes);
}
const atOneTime = count => tape(({ writes, ends }) => { for (let k = 0; k < count; k++) writes(`/workspace/one-time-${k}`, 1); ends(2); });
const starter = tape(({ starts, ends }) => { starts(9999998, "/usr/bin/behind", "/workspace", 2_000_000); ends(9_000_000); });
const behind = tape(({ writes, ends }) => { writes("by-one-behind", 1_000_000); ends(1_100_000); });

const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) await demoTest("every-byte", { image: "system", webgpu: "window", browser, launch: launch[browser], timeout: 280_000 }, async ({ server, open }) => {
  const { page, submit } = await open({ ...await windowSession(server, ["every-byte-build", "every-byte-tape", "whitney-fonts"], ["console", "dso", "threads"]),
    viewport: { width: 1280, height: 800 } });
  const said = async command => (await shell(page, command)).output;
  const told = async (pattern, what) => {
    let state;
    return until(what, async () => (state = await said("cat /tmp/every-byte/state 2> /dev/null")).match(pattern), 60_000)
      .catch(error => { throw new Error(`${error.message}; there is\n${state}`); });
  };
  // The demo's terminal gets a shell of its own that tapes; this test's shells do not.
  await said("cp $(command -v slop) /tmp/slop && taped /usr/lib/every-byte/tape.wasm /tmp/slop /usr/libexec/dolly/process-bin/compiler $(command -v ls) $(command -v grep) $(command -v wc)");
  // A slow computer: a new program takes a second to be taped.
  await said(`taped=$(command -v taped); mv $taped /tmp/taped; printf '#!/bin/slop\\nsleep 1\\n/tmp/taped "$@"\\n' > $taped`);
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
  for (const [pid, bytes] of [[9999997, starter], [9999998, behind], [9999999, atOneTime(20)]])
    await put(async command => (await shell(page, command)).status, `/tape/${pid}-0000000000000001`, bytes);
  await told(/^carry \d+ behind out 5 \/workspace\/by-one-behind /m, "the program that was started, by its name and in its folder, though its clock is behind");
  const compile = (await told(new RegExp(`^files ${files + 21}$[^]*^button 1 (\\d+) (\\d+)$`, "m"), "a lot for each file of the tape")).slice(1).map(Number);

  await click(page, ...compile);
  await told(new RegExp(`^commands 2\\n[^]*^files ${files + 22}$[^]*^carry \\d+ a.out out 6 terminal`, "m"), "a lot for a.out, and its word on the screen");
  assert.equal(await said("cat /tmp/errors"), "");
});
