// windfield (demos/windfield), Mojo's own triangles through tina: the page opens on the field, sky above and grass below,
// at a desktop's size and, by touch, an upright phone's; it goes on drawing after a line is drawn over it and the
// eye is turned. And the wind of a stroke is where the stroke was drawn, on screens whose field is drawn with fewer
// pixels too: as the program reads it from its own field on the card.
// On gpu@0 with a real adapter.
// Usage: [DOLLY_BROWSER=firefox] node demos/windfield/test/windfield-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";

const [browser] = browsers;
const presents = page => page.evaluate(() => __dolly.gpu.stats.presents);
const drawsOn = async page => {
  const before = await presents(page);
  await page.waitForFunction(before => __dolly.gpu.stats.presents > before + 20, before);
};
// The mean colour of the display's upper and lower quarter.
const quarters = page => page.evaluate(() => {
  const small = new OffscreenCanvas(8, 8).getContext("2d");
  small.imageSmoothingQuality = "high";
  small.drawImage(document.querySelector("#gpu-display"), 0, 0, 8, 8);
  return [0, 6].map(row => {
    const { data } = small.getImageData(0, row, 8, 2);
    return [0, 1, 2].map(channel => data.reduce((sum, value, i) => i % 4 === channel ? sum + value : sum, 0) / 16);
  });
});

for (const [name, device] of [["desktop", { viewport: { width: 1280, height: 720 } }],
  ["phone", { viewport: { width: 390, height: 844 }, deviceScaleFactor: 3, hasTouch: true }]]) {
  await demoTest(`windfield ${name}`, { image: "windfield", browser, webgpu: "window" }, async ({ open }) => {
    const { page } = await open({ prompt: null, device });
    await page.waitForFunction(() => __dolly.gpu?.stats?.presents > 3, null, { timeout: 120_000 });
    await drawsOn(page);
    const [sky, grass] = await quarters(page);
    assert(sky[2] > sky[0] * 0.9 && sky[2] > 90, `a pale sky: ${sky}`);
    assert(grass[0] > grass[2] * 1.3 && grass[0] > 50, `yellow grass: ${grass}`);
    const { width, height } = page.viewportSize();
    if (device.hasTouch) await page.touchscreen.tap(width / 2, height * 0.7);
    else {
      await page.mouse.move(width * 0.2, height * 0.8);
      await page.mouse.down();
      await page.mouse.move(width * 0.8, height * 0.7, { steps: 20 });
      await page.mouse.up();
      await page.keyboard.down("ArrowRight");
      await page.waitForTimeout(1500);
      await page.keyboard.up("ArrowRight");
    }
    await drawsOn(page);
    assert.deepEqual(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
  });
}

// The same image with a shell first, for the program to note in a file where each stroke's wind came to be.
const recipe = (await readFile(new URL("../Dollyfile-windfield", import.meta.url), "utf8")).replace("/bin/slop /etc/dolly/init.slop", "/bin/slop");
const shell = { path: "/custom/rebuild/", setup: page => page.addInitScript(recipe => sessionStorage.setItem("dolly-custom-source", recipe), recipe) };
const strokes = [[0.8, 0.6], [0.2, 0.62], [0.85, 0.67]];

for (const [width, height, deviceScaleFactor, hasTouch] of [[1280, 800, 1, false], [1920, 1080, 1, false], [2560, 1440, 1, false], [390, 844, 3, true]]) {
  await demoTest(`windfield's wind at ${width}x${height}`, { image: "windfield", browser, webgpu: "window" }, async ({ open }) => {
    const { page, start, run, text } = await open({ ...shell, device: { viewport: { width, height }, deviceScaleFactor, hasTouch } });
    const field = start("windfield /tmp/wind");
    await page.waitForFunction(() => __dolly.gpu?.stats?.presents > 3, null, { timeout: 120_000 });
    const box = await page.evaluate(() => {
      const canvas = document.querySelector("#gpu-display"), bounds = canvas.getBoundingClientRect();
      const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
      const wide = canvas.width * scale, high = canvas.height * scale;
      return { x: bounds.left + (bounds.width - wide) / 2, y: bounds.top + (bounds.height - high) / 2, wide, high };
    });
    // Only Chromium lets a test drag a finger; in Firefox the mouse draws at the phone's size too.
    const touch = hasTouch && browser === "chromium" && await page.context().newCDPSession(page);
    const finger = (type, ...points) => touch.send("Input.dispatchTouchEvent", { type, touchPoints: points });
    for (const [across, down] of strokes) {
      const at = step => ({ x: box.x + (across + 0.02 * (step / 4 - 1)) * box.wide, y: box.y + down * box.high });
      if (touch) await finger("touchStart", at(0));
      else { await page.mouse.move(at(0).x, at(0).y); await page.mouse.down(); }
      for (let step = 1; step <= 8; step++) {
        if (touch) await finger("touchMove", at(step));
        else await page.mouse.move(at(step).x, at(step).y);
        await delay(16);
      }
      if (touch) await finger("touchEnd");
      else await page.mouse.up();
      await delay(5000); // Until its wind has died away.
    }
    await page.keyboard.press("Control+c");
    await field.done;
    await run("clear; cat /tmp/wind");
    const notes = [...(await text()).matchAll(/wind (\S+) (\S+) (\S+)/g)].map(note => note.slice(1).map(Number));
    assert.equal(notes.length, strokes.length, "a note for each stroke");
    for (const [n, [x, y, wide]] of notes.entries()) {
      const [across, down] = strokes[n];
      console.log(`  drawn at ${across} ${down}, the wind at ${x.toFixed(3)} ${y.toFixed(3)}, half as strong ${wide.toFixed(1)} m away`);
      // A stroke ends 0.02 on, and its wind goes on the same way.
      // The field's cells are a metre: a tenth of what an upright screen shows there.
      assert(Math.abs(x - across - 0.02) < (width < height ? 0.1 : 0.05) && Math.abs(y - down) < 0.035, `the wind is where it was drawn: ${x} ${y}`);
      assert(wide < 6, `and nowhere else: ${wide} m`);
    }
  });
}
