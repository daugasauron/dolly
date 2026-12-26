// every-byte in a session, on the graphics card: a pulled letter is a byte of the running banner, which goes on with it;
// a command's button runs it, and what its programs' calls carried is there to be shown.
// Usage: [DOLLY_BROWSER=firefox] node demos/every-byte/test/every-byte-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint } from "../../browser.mjs";
import { click, until, windowSession } from "../../cher/test/windows.mjs";
import { shell } from "../../landing/test/landing.mjs";

const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };

for (const browser of browsers) await demoTest("every-byte", { image: "system", webgpu: "window", browser, launch: launch[browser], timeout: 280_000 }, async ({ server, open }) => {
  const { page, submit } = await open({ ...await windowSession(server, ["every-byte-build", "every-byte-tape", "whitney-fonts"], ["console", "dso", "threads"]),
    viewport: { width: 1280, height: 800 } });
  const said = async command => (await shell(page, command)).output;
  const told = async (pattern, what) => until(what, async () => (await said("cat /tmp/every-byte/state 2> /dev/null")).match(pattern), 60_000);
  await said("cd /tmp && taped /usr/lib/every-byte/tape.wasm $(command -v slop) $(command -v ls) $(command -v grep) $(command -v wc)");
  submit("export DOLLY_WINDOWS=/dev/win; solo & every-byte 2> /tmp/errors; true").catch(() => {});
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
  assert.equal(await said("cat /tmp/errors"), "");
});
