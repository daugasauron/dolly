// adele, cher's file browser and picker (demos/adele), under solo: `adele pick` over a folder of a
// subfolder and two files picks the file the keys reach (j j Enter: folders come first), two marked
// with --multiple (space, space, Enter), the one / finds, and nothing (status 1) where q cancels; with
// the pointer, the third row clicked twice (selected, then picked), and its bar's last button (cancel).
// Then adele over the same folder, wide enough for its preview: beside an empty folder nothing, beside
// a file its lines, q ends it.
// And a file opens in the program a package names for it (/usr/share/adele/open), before what enya, which is there,
// would fetch for it, or in the person's (~/.config/adele/open), where that names one too.
// In Chrome alone, or in the browser DOLLY_BROWSER names: how keys and clicks reach a window in either browser is cher's tests'.
// Usage: node demos/adele/test/adele-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { click, frames, pixels, until, windowSession } from "../../cher/test/windows.mjs";

// The selected row in the frame, a band drawn raised (#363636), read near the end
// of the list beside a preview: { top, bottom, width }; null without one, or before the window has taken the screen's size.
const selected = page => page.evaluate(async () => {
  const image = await __dolly.frame();
  if (image?.width !== innerWidth) return null;
  const { data, width, height } = image, column = Math.floor(width * 2 / 5) - 4;
  const raised = y => [0, 1, 2].every(channel => data[(y * width + column) * 4 + channel] === 0x36);
  for (let top = 0; top < height; top++) {
    let bottom = top;
    while (bottom < height && raised(bottom)) bottom++;
    if (bottom - top > 10) return { top, bottom, width };
    top = bottom;
  }
  return null;
});

await demoTest("adele", { image: "system", browser: process.env.DOLLY_BROWSER ?? "chromium" }, async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["adele", "whitney-fonts", "enya"]));
  assert.equal(await submit("mkdir -p /tmp/files/sub && echo a > /tmp/files/a.txt && echo b > /tmp/files/b.txt"), 0, await text());
  // A pick under solo, `act` done once adele's window shows its first row selected; its status and output.
  const pick = async (flags, act) => {
    const before = await frames(page);
    const ended = submit(`export DOLLY_WINDOWS=/dev/win; solo > /tmp/solo.out 2>&1 & s=$!; adele pick ${flags} /tmp/files > /tmp/picked; ` +
      "echo $? > /tmp/status; kill $s; wait $s; true");
    ended.catch(() => {});
    const row = await until("adele's window", async () => await page.evaluate(() => __dolly.transport.graphicsActive()) &&
      await frames(page) > before && selected(page), 60_000);
    if (Array.isArray(act)) for (const key of act) await page.keyboard.press(key);
    else await act(row);
    assert.equal(await ended, 0, await text());
    await submit("clear; echo STATUS $(cat /tmp/status); sed 's/^/PICKED /' /tmp/picked");
    const shown = await text();
    return { status: Number(shown.match(/STATUS (\d+)/)?.[1]), picked: [...shown.matchAll(/PICKED (\S+)/g)].map(match => match[1]) };
  };
  assert.deepEqual(await pick("", ["j", "j", "Enter"]), { status: 0, picked: ["/tmp/files/b.txt"] });
  assert.deepEqual(await pick("--multiple", ["j", "Space", "Space", "Enter"]), { status: 0, picked: ["/tmp/files/a.txt", "/tmp/files/b.txt"] });
  assert.deepEqual(await pick("", ["/", "b", ".", "Enter", "Enter"]), { status: 0, picked: ["/tmp/files/b.txt"] });
  assert.deepEqual(await pick("", ["q"]), { status: 1, picked: [] });
  assert.deepEqual(await pick("", async ({ top, bottom, width }) => {
    const third = [width / 2, top + 2.5 * (bottom - top)];
    await click(page, ...third);
    await until("the third row selected", async () => (await selected(page))?.top === top + 2 * (bottom - top));
    await click(page, ...third);
  }), { status: 0, picked: ["/tmp/files/b.txt"] });
  const before = await frames(page);
  const ended = submit("for n in 1 2 3 4 5 6; do echo MMMMMMMMMMMMMMMMMMMM; done > /tmp/files/a.txt; export DOLLY_WINDOWS=/dev/win; " +
    "solo > /tmp/solo.out 2>&1 & s=$!; adele /tmp/files; kill $s; wait $s; true");
  ended.catch(() => {});
  const row = await until("adele's window to browse in", async () => await page.evaluate(() => __dolly.transport.graphicsActive()) &&
    await frames(page) > before && selected(page), 60_000);
  // The preview's right end, below the bar, where the list has nothing: its text is quiet (QUIET).
  const lines = { x: Math.round(row.width * 0.45), y: row.top, width: Math.round(row.width * 0.5), height: 6 * (row.bottom - row.top) };
  const shown = async () => (await pixels(page, [[0x6c, 0x73, 0x77]], lines))[0];
  assert.equal(await shown(), 0);
  await page.keyboard.press("j");
  await until("the file's lines", async () => await shown() > 200);
  await page.keyboard.press("q");
  assert.equal(await ended, 0, await text());
  // The third row's file, b.txt, opened while browsing: which program ran, and with what.
  assert.equal(await submit("mkdir -p /usr/share/adele/open ~/.config/adele; for who in package person; do printf '#!/bin/sh\\necho %s $1 > /tmp/opened\\n' $who > /usr/bin/by-$who; done; " +
    "echo '.txt by-package' > /usr/share/adele/open/mariah"), 0, await text());
  const opened = async () => {
    const before = await frames(page);
    const ended = submit("rm -f /tmp/opened; export DOLLY_WINDOWS=/dev/win; solo > /tmp/solo.out 2>&1 & s=$!; adele /tmp/files; " +
      "for i in 1 2 3 4 5 6 7 8 9 10; do test -s /tmp/opened || sleep 0.2; done; kill $s; wait $s; true");
    ended.catch(() => {});
    await until("adele's window to open from", async () => await page.evaluate(() => __dolly.transport.graphicsActive()) &&
      await frames(page) > before && selected(page), 60_000);
    for (const key of ["j", "j", "Enter", "q"]) await page.keyboard.press(key);
    assert.equal(await ended, 0, await text());
    await submit("clear; echo OPENED $(cat /tmp/opened 2>/dev/null || echo by nothing)");
    return (await text()).match(/OPENED (.*)/)?.[1].trim();
  };
  assert.equal(await opened(), "package /tmp/files/b.txt");
  await submit("echo '.txt by-person' > ~/.config/adele/open");
  assert.equal(await opened(), "person /tmp/files/b.txt");
  // The buttons are the first line, the last one's end 16 pixels from the window's.
  assert.deepEqual(await pick("", ({ top, bottom, width }) => click(page, width - 40, (bottom - top) / 2)), { status: 1, picked: [] });
});
