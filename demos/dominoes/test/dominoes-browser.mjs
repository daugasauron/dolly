// dominoes: the evening pushed once falls to its bell, and is heard; a line drawn with the pointer is a chain that runs, in
// a window as small as the landing page's; saved through the page and opened again it is the same chain; one with a gap is
// said to stop there; a text that is none is refused; and it draws at many sizes of the page, and while its edge is dragged.
// Usage: node demos/dominoes/test/dominoes-browser.mjs, in the browser DOLLY_BROWSER names or in both, on a display with a GPU.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { acceptDownload, demoTest, heardAudio, meterAudio, shellPrompt, writeCommand } from "../../browser.mjs";

const gap = "line -70,20 -60,20\nline -40,20 -30,20\n";

for (const browser of browsers) await demoTest("dominoes", { image: "dominoes", webgpu: "window", browser, timeout: 600_000 }, async ({ open }) => {
  const { page, prompt, run, start, submit, text } = await open({ prompt: null, viewport: { width: 640, height: 400 }, setup: page => page.addInitScript(meterAudio) });
  // The program's picture is in #gpu-display, its width rounded up to a multiple of 32 (host/gpu/worker.mjs); the terminal's is in #display.
  const shows = (width, height) => page.waitForFunction(([width, height]) => {
    const picture = document.querySelector("#gpu-display");
    return __dolly.transport.graphicsActive() && picture?.checkVisibility() && picture.width === Math.ceil(width / 32) * 32 && picture.height === height;
  }, [width, height], { timeout: 60_000 });
  const drawn = () => shows(page.viewportSize().width, page.viewportSize().height);
  await drawn();
  await page.keyboard.press("F10");
  await prompt(shellPrompt);

  // The evening, to its end.
  assert.equal(await submit("dominoes -r > /tmp/evening"), 0, await text());
  await run("clear; cat /tmp/evening");
  const [, lie, lean] = (await text()).match(/dominoes: (\d+) lie, (\d+) lean\./) ?? [];
  assert.equal(Number(lie) + Number(lean), 6952);
  assert.ok(lean < 40, `${lean} of them lean`);
  assert.ok(Math.min(...await heardAudio(page)) > 0.01, "nothing was heard");

  // Sizes: its first picture fills one packet to the GPU, about, so where that is cut hangs on a few pixels (1098x650 ended it).
  for (const [width, height] of [[320, 240], [333, 251], [390, 844], [641, 401], [900, 560], [1024, 768], [1090, 650], [1098, 648], [1098, 650], [1099, 651], [1100, 650], [1104, 648], [1280, 720], [1366, 768], [1599, 899], [1920, 1080]]) {
    await page.setViewportSize({ width, height });
    const one = start("dominoes > /tmp/size 2>&1");
    await shows(width, height).catch(async error => { throw new Error(`${width}x${height}, status ${one.status}`, { cause: error }); });
    await page.keyboard.press("F10");
    assert.equal(await one.done, 0, `${width}x${height}`);
  }
  // The edge dragged while it runs: it lives, and ends at the last size.
  const dragged = start("dominoes > /tmp/dragged 2>&1");
  await drawn();
  await page.keyboard.press("Enter");
  for (let i = 0; i < 80; i++) await page.setViewportSize({ width: 1500 - 11 * i, height: 900 - 6 * i }), await page.waitForTimeout(50);
  await page.setViewportSize({ width: 640, height: 400 });
  await shows(640, 400);
  assert.equal(dragged.status, null, "it ended while the edge was dragged");
  await page.keyboard.press("F10");
  assert.equal(await dragged.done, 0);

  // A line drawn on the empty floor, kept as it is drawn.
  const drawing = start("dominoes /tmp/mine");
  await drawn();
  await page.mouse.move(180, 190), await page.mouse.down();
  await page.mouse.move(400, 170, { steps: 12 }), await page.mouse.up();
  await page.keyboard.press("d");
  const saved = await readFile(await (await acceptDownload(page, () => page.keyboard.press("s"))).path(), "utf8");
  assert.match(saved, /^line( -?\d+\.\d\d,-?\d+\.\d\d){2,}\n$/);
  await page.keyboard.press("F10");
  assert.equal(await drawing.done, 0);
  await run("dominoes -t /tmp/mine");
  await run("dominoes -r /tmp/mine > /tmp/run");

  // Opened again from the page: what it saves then is what was opened.
  const opening = start("dominoes /tmp/other");
  await drawn();
  await page.keyboard.press("o");
  await page.locator("#file-upload input").setInputFiles({ name: "theirs.txt", mimeType: "text/plain", buffer: Buffer.from(saved) });
  await page.locator("#file-upload").waitFor({ state: "detached" });
  const again = await acceptDownload(page, async () => {
    await page.keyboard.press("d");
    for (let tries = 0; tries < 50 && !await page.locator("#downloads button").count(); tries++) await page.keyboard.press("s"), await page.waitForTimeout(200);
  });
  assert.equal(await readFile(await again.path(), "utf8"), saved);
  await page.keyboard.press("F10");
  assert.equal(await opening.done, 0);

  await run(writeCommand("/tmp/gap", gap));
  await run("clear; dominoes -t /tmp/gap", 1);
  assert.match(await text(), /It stops at -59\.\d,20\.0 .*thing 1 of 2/s);
  await run("echo spyral > /tmp/none; clear; dominoes -t /tmp/none", 2);
  assert.match(await text(), /line 1: "spyral" is none of/);
});
