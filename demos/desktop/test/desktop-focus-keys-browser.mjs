// Keys typed at once after a click that moves the focus reach the window clicked, the first among
// them: IceWM's click to focus is a passive grab whose pointer the server holds until IceWM lets
// it go, after it has set the focus, and the server holds the keyboard with it (x11-lost-keys,
// demos/x11/xorg-server-dolly.patch). Two Ghostty windows, a click into one and a command typed
// with no pause, then into the other, five times each; the page's shell reads what each wrote.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-focus-keys-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { afterX, at, desktop, ghostty, sleep, type } from "./gpu-desktop.mjs";

// The first Ghostty opens at the top left, the second at the bottom right; these are each one's own.
const first = [150, 400], second = [1200, 700];
const press = async (page, point) => {
  await page.mouse.move(...await at(page, ...point));
  await page.mouse.down();
  await page.mouse.up();
};

for (const name of browsers) await desktop(name, async page => {
  await ghostty(page, name);
  await page.keyboard.press("Control+Alt+Enter");
  await sleep(10000);
  for (let round = 1; round <= 5; round++) {
    await press(page, first);
    await type(page, `echo a${round} >> /tmp/a\n`);
    await press(page, second);
    await type(page, `echo b${round} >> /tmp/b\n`);
  }
  await sleep(1000);
  // A key gone to the other window would wait on its command line and spoil the server's end.
  for (const point of [first, second]) {
    await press(page, point);
    await page.keyboard.press("Control+u");
  }
  const { status, screen } = await afterX(page, "cat /tmp/a /tmp/b | tr '\\n' ' '; echo");
  assert.equal(status, 0, screen);
  assert.match(screen, /a1 a2 a3 a4 a5 b1 b2 b3 b4 b5/);
});
