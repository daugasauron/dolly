// adele, cher's file browser and picker (demos/adele), under solo: `adele pick` over a folder of a
// subfolder and two files picks the file the keys reach (j j Enter: folders come first), two marked
// with --multiple (space, space, Enter), the one / finds, and nothing (status 1) where q cancels; with
// the pointer, the third row clicked twice (selected, then picked), and its bar's last button (cancel).
// In Chrome alone: how keys and clicks reach a window in either browser is cher's tests'.
// Usage: node demos/adele/test/adele-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { click, frames, until, windowSession } from "../../cher/test/windows.mjs";

// The selected row in the frame, a band drawn raised (#363636): { top, bottom, width }; null without one,
// or before the window has taken the screen's size.
const selected = page => page.evaluate(async () => {
  const image = await __dolly.frame();
  if (image?.width !== innerWidth) return null;
  const { data, width, height } = image, middle = Math.floor(width / 2);
  const raised = y => [0, 1, 2].every(channel => data[(y * width + middle) * 4 + channel] === 0x36);
  for (let top = 0; top < height; top++) {
    let bottom = top;
    while (bottom < height && raised(bottom)) bottom++;
    if (bottom - top > 10) return { top, bottom, width };
    top = bottom;
  }
  return null;
});

await demoTest("adele", { image: "system" }, async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["adele", "whitney-fonts"]));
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
  // The buttons are the first line, the last one's end 16 pixels from the window's.
  assert.deepEqual(await pick("", ({ top, bottom, width }) => click(page, width - 40, (bottom - top) / 2)), { status: 1, picked: [] });
});
