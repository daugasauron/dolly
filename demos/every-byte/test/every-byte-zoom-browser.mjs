// every-byte's ground in a session: the wheel leads to a single byte under the pointer, told with its file, its place and its value
// as they are in the file, and marked in the picture, from which the commands have gone; a drag there takes that byte along and does not turn the plate; the wheel
// leads back to the first view.
// Usage: [DOLLY_BROWSER=firefox] node demos/every-byte/test/every-byte-zoom-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, framePoint } from "../../browser.mjs";
import { until, windowSession } from "../../cher/test/windows.mjs";
import { shell } from "../../landing/test/landing.mjs";

const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false } };
const mark = [220, 192, 98], button = [52, 48, 42];

for (const browser of browsers) await demoTest("every-byte's ground", { image: "system", webgpu: "window", browser, launch: launch[browser], timeout: 280_000 }, async ({ server, open }) => {
  const { page, submit } = await open({ ...await windowSession(server, ["every-byte-build", "every-byte-tape", "whitney-fonts"], ["console", "dso", "threads"]),
    viewport: { width: 1280, height: 800 } });
  const said = async command => (await shell(page, command)).output;
  const text = Array.from({ length: 300 }, (_, line) => `line ${line} of a file whose bytes are known\n`).join("");
  await submit(`for n in $(seq 0 299); do echo "line $n of a file whose bytes are known"; done > known.txt`);
  submit("export DOLLY_WINDOWS=/dev/win; solo & every-byte 2> /tmp/errors; true").catch(() => {});

  let state;
  const says = (what, check, timeout = 15_000) => until(what, async () => {
    const told = await said("cat /tmp/every-byte/state 2> /dev/null"), line = name => told.match(new RegExp(`^${name} (.*)$`, "m"))?.[1].split(" ");
    const byte = line("byte"), [near, x, z] = (line("near") ?? []).map(word => Number(word) + 0);
    state = { files: Number(line("files")?.[0]), read: Number(line("read")?.[0]), turn: line("eye")?.[0], near, x, z, there: near === Number(line("eye")?.[1]),
      byte: byte && { at: Number(byte[0]), value: Number(byte[1]), pixels: Number(byte[2]), path: byte.slice(3).join(" ") } };
    return check(state) && state;
  }, timeout).catch(error => { throw new Error(`${error.message}; there is ${JSON.stringify(state)}`); });
  const { mouse } = page;
  const wheel = async (notches, by) => { for (let n = 0; n < notches; n++) { await mouse.wheel(0, by); await page.waitForTimeout(60); } };
  const inFile = async ({ path, at }) => path === "/workspace/known.txt" ? text.charCodeAt(at) : Number((await said(`dd if='${path}' bs=1 skip=${at} count=1 2> /dev/null | od -An -tu1`)).trim());
  // A picture's pixels of a colour: what the card shows is not in __dolly.frame().
  const coloured = async (clip, colour, off) => {
    const png = (await page.screenshot({ clip })).toString("base64");
    return page.evaluate(async ([png, colour, off]) => {
      const image = Object.assign(new Image(), { src: `data:image/png;base64,${png}` });
      await image.decode();
      const context = new OffscreenCanvas(image.width, image.height).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      let same = 0;
      for (let i = 0; i < data.length; i += 4) if (colour.every((value, channel) => Math.abs(data[i + channel] - value) <= off)) same++;
      return same;
    }, [png, colour, off]);
  };
  const marked = (x, y, pixels) => coloured({ x: x - pixels, y: y - pixels, width: 2 * pixels, height: 2 * pixels }, mark, 24);
  const [left, top] = await framePoint(page, 20, 740);
  const commands = async () => await coloured({ x: left, y: top, width: 700, height: 40 }, button, 2) > 2000;

  const first = await says("the first view, every file read", state => state.files > 0 && state.read === state.files, 90_000);
  assert.ok(await commands(), "the commands are there at first");
  const seen = new Set();
  // In front on the right lies what is one's own, known.txt among it; the others are the system's.
  for (const [x, y] of [[1050, 600], [500, 560], [700, 430]]) {
    const at = await framePoint(page, x, y);
    await mouse.move(...at);
    await wheel(28, -100);
    const near = await says("a byte large enough to read", state => state.there && state.byte?.pixels > 60 && state.byte.value >= 0), { byte } = near;
    assert.equal(byte.value, await inFile(byte), `byte ${byte.at} of ${byte.path}`);
    assert.ok(await marked(...at, Math.ceil(byte.pixels)) > byte.pixels, "the byte under the pointer is marked in the picture");
    assert.ok(!await commands(), "no command lies over the bytes");
    seen.add(byte.path);

    await mouse.down();
    await mouse.move(at[0] - 200, at[1] - 100, { steps: 8 });
    await mouse.up();
    const along = await says("the plate moved along", state => Math.abs(state.x - near.x) > 1e-6 && state.byte?.value >= 0);
    assert.deepEqual([along.byte.path, along.byte.at], [byte.path, byte.at], "the byte goes with the hand");
    assert.equal(along.turn, near.turn, "a drag from near does not turn the plate");

    await wheel(34, 100);
    const back = await says("the first view again", state => state.near === 1);
    assert.deepEqual([back.x, back.z, back.turn, back.byte], [first.x, first.z, first.turn, undefined]);
    assert.ok(await commands(), "the commands are back");
  }
  assert.ok(seen.size > 1, `different files: ${[...seen]}`);
  assert.equal(await said("cat /tmp/errors"), "");
});
