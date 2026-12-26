// dominoes: walking, turning and the wheel move the eye as the program's own numbers say; a click sets a stone, a line a row,
// a click pushes it; all is set up again, one's own stones too, and then without them; the evening pushed once falls to its
// bell, and is heard; it draws at many sizes of the page, and while its edge is dragged.
// Usage: node demos/dominoes/test/dominoes-browser.mjs, in the browser DOLLY_BROWSER names or in both, on a display with a GPU.
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, heardAudio, meterAudio, shellPrompt } from "../../browser.mjs";

const width = 1280, height = 720;
for (const browser of browsers) await demoTest("dominoes", { image: "dominoes", webgpu: "window", browser, timeout: 600_000 }, async ({ open }) => {
  const { page, prompt, run, start, text } = await open({ prompt: null, viewport: { width, height }, setup: page => page.addInitScript(meterAudio) });
  const { keyboard, mouse } = page;
  // The program's picture is in #gpu-display, its width rounded up to a multiple of 32 (host/gpu/worker.mjs); the terminal's is in #display.
  const shows = (width, height) => page.waitForFunction(([width, height]) => {
    const picture = document.querySelector("#gpu-display");
    return __dolly.transport.graphicsActive() && picture?.checkVisibility() && picture.width === Math.ceil(width / 32) * 32 && picture.height === height;
  }, [width, height], { timeout: 60_000 });
  // Plays, leaves, and gives what the program said of it, without its two-second lines.
  async function played(play) {
    const going = start("dominoes > /tmp/said 2>&1");
    await shows(width, height), await delay(1500), await play(), await delay(500), await keyboard.press("F10");
    assert.equal(await going.done, 0);
    await run("clear; grep -v -e pictures -e spared /tmp/said");
    return text();
  }
  const places = said => [...said.matchAll(/stands at (\S+),(\S+),(\S+), turned (\S+), down (\S+)/g)].map(one => one.slice(1).map(Number));
  const hold = async key => { await keyboard.down(key), await delay(700), await keyboard.up(key), await delay(500); };
  const look = async (x, y) => { await mouse.move(640, 360), await mouse.down({ button: "right" }), await mouse.move(640 + x, 360 + y, { steps: 12 }), await mouse.up({ button: "right" }), await delay(300); };
  await shows(width, height), await delay(500), await keyboard.press("F10"), await prompt(shellPrompt);

  // W and S go there and back along the look, D to its right; the button turns and the wheel comes down, never through the floor.
  const moves = places(await played(async () => {
    await look(-200, 60), await hold("w"), await hold("s"), await hold("d"), await mouse.move(640, 500);
    for (let i = 0; i < 40; i++) await mouse.wheel(0, -120), await delay(20);
    await delay(800);
  }));
  const [turned, ahead, back, right, near] = moves, far = (a, b) => Math.hypot(a[0] - b[0], a[2] - b[2]);
  assert.ok(turned && ahead && back && right && near, JSON.stringify(moves));
  const along = [-Math.sin(turned[3]), -Math.cos(turned[3])], gone = [ahead[0] - turned[0], ahead[2] - turned[2]], aside = [right[0] - back[0], right[2] - back[2]];
  assert.ok(far(ahead, turned) > 3 && Math.abs(gone[0] * along[1] - gone[1] * along[0]) < 0.3, "W went ahead");
  assert.ok(far(back, turned) < far(ahead, turned) / 2, "S came back");
  assert.ok(aside[0] * -along[1] + aside[1] * along[0] > 3, `D went to the right: ${JSON.stringify(moves)}`);
  assert.ok(turned.every((n, i) => i === 1 ? right[1] === n : true) && right[3] === turned[3], "walking keeps the height and the look");
  assert.ok(near[1] < right[1] && near[1] >= 1.6, "the wheel came down to the floor and not through it");

  // A key held while the window is another's does not walk on.
  const left = places(await played(async () => { await keyboard.down("w"), await delay(300), await page.evaluate(() => dispatchEvent(new Event("blur"))), await delay(1500), await keyboard.up("w"); }));
  assert.equal(left.length, 1, JSON.stringify(left));
  assert.ok(Math.hypot(left[0][0] - turned[0], left[0][2] - turned[2]) < 8, `it walked on to ${left[0]}`);

  // One stone, a row, pushed; all up again; then without them.
  const built = await played(async () => {
    await look(-240, 60), await mouse.click(640, 300), await delay(200);
    await mouse.move(380, 620), await mouse.down(), await mouse.move(640, 560, { steps: 12 }), await mouse.move(900, 620, { steps: 12 }), await mouse.up(), await delay(300);
    await mouse.click(382, 618), await delay(2500);
    await keyboard.press("r"), await delay(1200), await keyboard.press("r"), await delay(1200);
  });
  const row = Number(built.match(/a row of (\d+)/)?.[1]);
  assert.ok(row >= 6, built);
  assert.match(built, /pushed stone \d+/);
  assert.deepEqual([...built.matchAll(/(\d+) stones stand, (\d+) of them/g)].map(one => one.slice(1).map(Number)), [[6952, 0], [6953 + row, 1 + row], [6952, 0]]);
  await run("clear; sed -n 's/.* s, \\([0-9]* of [0-9]* lie\\).*/\\1/p' /tmp/said | sort -n | tail -n 1");
  assert.match(await text(), new RegExp(`^${row} of ${6953 + row} lie`, "m"), "the row fell, the stone beside it and the evening stood");

  // The evening, to its end: the first stone glows left of the middle, and a row begun beside its first bend falls with it.
  const evening = await played(async () => {
    await mouse.move(width * 0.47, height * 0.60), await mouse.down(), await mouse.move(width * 0.8, height * 0.85, { steps: 24 }), await mouse.up(), await delay(200);
    await mouse.click(width * 0.34, height * 0.63), await delay(85_000);
  });
  const rowed = Number(evening.match(/a row of (\d+)/)?.[1]);
  await run("clear; sed -n 's/.* s, \\([0-9]* of [0-9]* lie, [0-9]* of [0-9]*\\).*/\\1/p' /tmp/said | tail -n 1");
  const [lie, all, ownLie, own] = (await text()).match(/(\d+) of (\d+) lie, (\d+) of (\d+)/).slice(1).map(Number);
  assert.ok(own > 4 && own === rowed && all === 6952 + own && ownLie === own, `${ownLie} of one's own ${own} lie`);
  assert.ok(lie > all - 40, `${lie} of ${all} lie`);
  const heard = await heardAudio(page);
  assert.ok(Math.min(...heard) > 0.01, `the evening was heard at ${heard}`);

  // Sizes: its first picture fills one packet to the GPU, about, so where that is cut hangs on a few pixels (1098x650 ended it).
  for (const [width, height] of [[320, 240], [333, 251], [390, 844], [641, 401], [1024, 768], [1098, 648], [1098, 650], [1099, 651], [1366, 768], [1599, 899], [1920, 1080]]) {
    await page.setViewportSize({ width, height });
    const one = start("dominoes > /tmp/size 2>&1");
    await shows(width, height).catch(async error => { throw new Error(`${width}x${height}, status ${one.status}`, { cause: error }); });
    await keyboard.press("F10");
    assert.equal(await one.done, 0, `${width}x${height}`);
  }
  // The edge dragged while it runs: it lives, and ends at the last size.
  const dragged = start("dominoes > /tmp/dragged 2>&1");
  await shows(1920, 1080);
  for (let i = 0; i < 60; i++) await page.setViewportSize({ width: 1500 - 14 * i, height: 900 - 8 * i }), await delay(50);
  await page.setViewportSize({ width: 640, height: 400 });
  await shows(640, 400);
  assert.equal(dragged.status, null, "it ended while the edge was dragged");
  await keyboard.press("F10");
  assert.equal(await dragged.done, 0);
});
