// Airtime on the desktop, as the owner plays it (2026-11-27: "it never takes the mouse on click"):
// installed and started in Ghostty, Godot's window on the X server through x11-window (gpu@0's
// frames read back into it). With Ghostty focused, a click in Airtime's world takes the page's
// pointer and gives Airtime the focus too (2026-11-28: one window had the pointer, another the
// keys); its view turns by the mouse's motion and stops with it, and Escape gives the pointer back;
// its title bar's close button closes it.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-airtime-browser.mjs
import { browsers } from "../../browsers.mjs";
import { answering, changed, click, closeByTitleBar, desktop, evidence, focusedFrame, ghostty, keep, sleep, turned, type,
  until, windowFrame } from "./gpu-desktop.mjs";

const locked = page => page.evaluate(() => document.pointerLockElement?.id === "display");

for (const name of browsers) await desktop(name, async page => {
  await ghostty(page, name);
  await keep(page);
  await type(page, "amy install airtime-godot > /tmp/amy 2>&1; airtime-godot > /tmp/airtime 2>&1 &\n");
  // Its scene drawn, not Godot's boot splash: by then its _ready has asked for the mouse, as a player
  // sees the game ask before clicking.
  await until(page, name, async () => { const now = await changed(page); return now.pixels > 600_000 && now.colours > 2000; }, 600,
    "Airtime's scene did not show");
  await sleep(2000);
  await page.screenshot({ path: `${evidence}${name}-airtime.png` });
  const frame = await windowFrame(page, name, "Airtime");
  if (await locked(page)) throw new Error("Airtime had the pointer before a click");
  // Ghostty's strip left of Airtime's window.
  await click(page, [frame[0] / 2, 400]);
  await until(page, name, async () => String(await focusedFrame(page)) !== String(frame), 10,
    "a click in Ghostty did not take the focus from Airtime");
  // Its world right of Ghostty's window, which now covers its left part.
  await click(page, [frame[2] - 200, frame[1] + 300]);
  await until(page, name, () => locked(page), 10, "a click in Airtime's world did not capture the pointer");
  // The focus is read off the screen. Twice on 22 December Firefox failed here, once for 10 s after a
  // first look that held, with Airtime framed in the screenshot taken then: each look is in the error.
  const seen = [];
  await until(page, name, async () => { seen.push(String(await focusedFrame(page))); return seen.at(-1) === String(frame); }, 10,
    "the click that captured the pointer for Airtime left the focus elsewhere").catch(error => {
    throw new Error(`${error.message}: its frame was ${frame}, the focused ones after ${seen.join(" ")}`);
  });
  // A 40-pixel move turns the view; then, the mouse still, it does not turn. A band across the
  // window's middle, from the press's point, once the view answers the captured pointer.
  const [x, y] = [(frame[0] + frame[2]) / 2, frame[1] + 300], band = [frame[0] + 10, frame[1] + 200, frame[2] - 10, frame[1] + 400];
  const from = await answering(page, band, [x, y]);
  const turn = await turned(page, band, [from + 40, y]), after = await turned(page, band, [from + 40, y]);
  if (Math.abs(turn) < 10 || Math.abs(after) > 2) throw new Error(`a 40-pixel move turned Airtime's view ${turn} pixels, then ${after}`);
  console.log(`desktop airtime: ${name}: a 40-pixel move turned the view ${turn} pixels`);
  // A long turn, to the page's left edge (Firefox moves nowhere beyond it), takes the server's unseen
  // pointer over Ghostty's window; a press then is still Airtime's, which keeps the pointer and the
  // focus (the owner, 2026-11-30: Xonotic's shots went to the window behind it).
  await page.mouse.move(10, y, { steps: 40 });
  await sleep(1000);
  await page.mouse.down();
  await sleep(150);
  await page.mouse.up();
  await sleep(2000);
  if (!await locked(page) || String(await focusedFrame(page)) !== String(frame))
    throw new Error("a press after a long turn left Airtime: it lost the pointer or the focus");
  await page.keyboard.press("Escape");
  await until(page, name, async () => !await locked(page), 10, "Escape did not end Airtime's capture");
  await closeByTitleBar(page, name, await windowFrame(page, name, "Airtime"), "Airtime");
});
