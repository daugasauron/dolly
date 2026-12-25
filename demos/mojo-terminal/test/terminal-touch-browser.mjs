// A finger in the terminal under cher, which has another workspace to swipe to, on a phone upright and on its side (CPU path): a slow drag along a row
// selects nothing and moves nothing, one down the rows scrolls the history back, one that is held still first
// selects, and a tap takes the selection away.
// Usage: [DOLLY_BROWSER=firefox] node demos/mojo-terminal/test/terminal-touch-browser.mjs
import assert from "node:assert/strict";
import { delay, demoTest, framePoint } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { phone, phoneContext } from "../../../test/browser.mjs";
import { pixels, until, windowSession } from "../../cher/test/windows.mjs";

const accent = [0xf2, 0xd4, 0x5c]; // The cursor's colour.

for (const browser of browsers) for (const side of [false, true]) {
  const where = side ? "on its side" : "upright";
  await demoTest(`a finger in the terminal, ${where}`, { image: "system", browser, timeout: 300_000 }, async ({ server, open }) => {
    const device = phoneContext(browser), { width: across, height: down } = device.viewport;
    const { page, submit, text } = await open({ ...await windowSession(server, ["mojo-terminal", "whitney-fonts"]),
      device: { ...device, viewport: side ? { width: down, height: across } : device.viewport } });
    assert.equal(await submit("mkdir -p /tmp/home/.config/cher && printf 'windows full\\nstart 2 other true\\n' > /tmp/home/.config/cher/keys"), 0, await text());
    const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home cher & cher=$!; terminal; status=$?; kill $cher; wait $cher; test $status = 0");
    ended.catch(() => {});
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), undefined, { timeout: 60_000, polling: 50 });
    await page.locator("#gpu-status").evaluate(note => { note.hidden = true; });
    const yellow = async () => (await pixels(page, [accent]))[0];
    // The frame as one number, once it has kept still for half a second.
    const hash = () => page.evaluate(async () => (await __dolly.frame()).data.reduce((hash, byte) => (hash * 31 + byte) >>> 0, 0));
    const still = async () => {
      for (let last = await hash(); ;) {
        await delay(500);
        const now = await hash();
        if (now === last) return now;
        last = now;
      }
    };
    const { fingers, tap } = await phone(browser, page);
    const at = async (x, y) => {
      const size = await page.evaluate(() => { const { width, height } = document.querySelector("#display"); return [width, height]; });
      return framePoint(page, x * size[0], y * size[1]);
    };
    // From one part of the frame to another in 24 steps, HELD milliseconds still first.
    const drag = async (from, to, held = 0) => {
      const [a, b] = [await at(...from), await at(...to)];
      await fingers("touchStart", [a]);
      await delay(held);
      for (let step = 1; step <= 24; step++) {
        await fingers("touchMove", [[a[0] + (b[0] - a[0]) * step / 24, a[1] + (b[1] - a[1]) * step / 24]]);
        await delay(40);
      }
      await fingers("touchEnd", [b]);
    };
    await until("the prompt's cursor", async () => await yellow() > 20);
    await page.keyboard.type("seq 1 300");
    await page.keyboard.press("Enter");
    await still();
    // The first finger brings the page's own buttons, and the frame is shorter by them.
    await tap(await at(0.5, 0.5));
    await page.locator("#buttons button", { hasText: /^keys$/ }).waitFor();
    const before = await still();
    await drag([0.3, 0.5], [0.7, 0.5]);
    assert.equal(await still(), before, "the frame after a slow drag along a row");
    await drag([0.5, 0.35], [0.5, 0.75]);
    const scrolled = await still();
    assert.notEqual(scrolled, before, "the frame after a drag down the rows");
    await tap(await at(0.5, 0.8));
    assert.equal(await still(), scrolled, "the frame after a tap: nothing had been selected");
    // Upright cher holds the press for half a second, since the finger may swipe to the other workspace; then the terminal does.
    await drag([0.1, 0.5], [0.6, 0.5], side ? 900 : 1400);
    assert.notEqual(await still(), scrolled, "the frame after a drag of a finger held still first");
    await tap(await at(0.5, 0.8));
    assert.equal(await still(), scrolled, "the frame after a tap");
    await page.keyboard.type("exit");
    await page.keyboard.press("Enter");
    assert.equal(await ended, 0, await text());
  });
}
