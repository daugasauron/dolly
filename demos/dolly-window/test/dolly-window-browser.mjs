// Two programs in windows of cher's through dolly-window (test/two.c), side by side, each drawing from a thread of its
// own: their colours and corners where the tiles are, also a second after twenty sizes in a row; the clipboard from
// one to the other; the pointer held and its shape back; both closed by cher and ended well.
// Usage: [DOLLY_BROWSER=firefox] node demos/dolly-window/test/dolly-window-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { click, drawing, frames, pixels, shows, until, windowSession } from "../../cher/test/windows.mjs";

const red = [200, 40, 40], green = [40, 160, 40], blue = [40, 60, 200], white = [255, 255, 255], yellow = [255, 255, 0];

for (const browser of browsers) await demoTest("dolly-window", { image: "system", server: { fixtures: { "two.c": "demos/dolly-window/test/two.c" } },
  browser, timeout: 240_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await windowSession(server, ["dolly-window", "libdolly-display"], ["threads"]), viewport: { width: 1200, height: 800 } });
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/two.c -o /tmp/two.c && ` +
    "cc -pthread /tmp/two.c -ldolly-window -lx11-window -ltina -lX11 -lxcb -lXau -o /tmp/two && " +
    "mkdir -p /tmp/home/.config/cher && printf '%s\\n' 'windows tiled' 'F10 close' > /tmp/home/.config/cher/keys"), 0, await text());
  const before = await frames(page);
  const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home cher & cher=$!; /tmp/two a 200 40 40 & a=$!; " +
    "until test -d /dev/win/1; do sleep 0.1; done; sleep 1; /tmp/two b 40 60 200 & b=$!; " +
    "slop -c 'while :; do cat /dev/win/2/ctl 2> /dev/null; sleep 0.2; done > /tmp/shapes' & look=$!; " +
    "wait $a && wait $b; ended=$?; kill $look $cher; wait $cher; test $ended = 0");
  ended.catch(() => {});
  await drawing(page, before);
  // The first window has the left half, the second the right one: the corners' yellow is in each, 20 pixels each way.
  const settled = async (what, half, whole) => {
    await until(what, async () => {
      const size = await page.evaluate(async () => { const image = await __dolly.frame(); return image && [image.width, image.height]; });
      if (!size) return false;
      for (const [colour, from] of half) {
        const box = { x: from ? Math.floor(size[0] / 2) : 0, y: 0, width: whole ? size[0] : Math.floor(size[0] / 2), height: size[1] };
        const [ground, corners] = await pixels(page, [colour, yellow], box);
        if (ground < box.width * box.height * 0.8 || Math.abs(corners - 4 * 20 * 20) > 60) return false;
      }
      return true;
    }, 15_000);
  };
  await settled("the two windows in their halves", [[red, 0], [blue, 1]]);
  for (let step = 0; step < 20; step++) await page.setViewportSize({ width: 1200 - 17 * step, height: 800 - 11 * step });
  await delay(1000);
  await settled("the two after twenty sizes in a row", [[red, 0], [blue, 1]]);
  // a's name copied, read by b.
  await click(page, 200, 300);
  await page.keyboard.press("c");
  await shows(page, 200, 400, green, "a, which copied its name");
  await click(page, 700, 300);
  await page.keyboard.press("v");
  await shows(page, 700, 300, white, "b, which read what a copied");
  for (let press = 0; press < 2; press++) {
    await page.keyboard.press("h");
    await delay(1000);
  }
  await page.keyboard.press("F10");
  await settled("a alone", [[green, 0]], true);
  await page.keyboard.press("F10");
  assert.equal(await ended, 0, await text());
  const said = await text();
  for (const name of ["a", "b"]) assert.match(said, new RegExp(`${name}: closed, [1-9][0-9]* frames a second`));
  assert.equal(await submit("clear; uniq /tmp/shapes | tail -n 12"), 0);
  const shapes = await text();
  assert.match(shapes, / captured /, "the held pointer");
  assert.match(shapes.trimEnd().split("\n").filter(line => / (captured|crosshair) /.test(line)).at(-1) ?? "", / crosshair /, `its shape again:\n${shapes}`);
  console.log(said.match(/[ab]: closed.*/g).join("; "));
});
