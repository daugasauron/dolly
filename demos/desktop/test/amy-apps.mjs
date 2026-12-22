// Applications opened from amy-gui on the desktop, as a user does: each named in the search, whose install
// opens it. The taskbar's list of windows says when its windows are there and gone, and the next starts only then.
import { mkdir } from "node:fs/promises";
import { accent, amySearch, amyShown, amyButton, at, changed, click, evidence, keep, near, sleep, taskbar, until } from "./gpu-desktop.mjs";

// The screen left of amy-gui and under the taskbar, where every window here has a part.
const besideAmy = [0, 30, 750, 870];
const greyText = [0x77, 0x73, 0x6c];
// A window's button on the taskbar, 312 pixels wide each from x 520: its name is in the accent when the window
// has the focus and grey otherwise. How many there are, and which has the focus.
const button = index => [520 + 312 * index + 24, 4, 270, 16];
async function windows(page) {
  let count = 0, focused = -1;
  for (let index = 0; index < 3; index++) {
    if (await near(page, button(index), accent) > 30) focused = index;
    else if (await near(page, button(index), greyText) <= 30) continue;
    count++;
  }
  return { count, focused };
}

// APPS: each package and how many windows it opens. The first also goes fullscreen (Ctrl+Alt+Shift+F),
// where it changes more of the screen than its window did, and back. Each shows its contents: left of amy-gui
// the screen changed in over 140 colours. A window still empty changes it in 104 at most, one drawn in 177 at
// least (Blender's; 22 December). Each closes with Ctrl+Alt+W.
export async function openFromAmy(page, name, apps) {
  await mkdir(evidence, { recursive: true });
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(page, name, async () => (await windows(page)).count === 1 && await amyShown(page), 120, "amy-gui shows no list");
  const opened = [];
  for (const [app, expected] of apps) {
    const pressed = performance.now();
    await amySearch(page, app);
    await keep(page);
    await click(page, amyButton());
    await until(page, name, async () => (await windows(page)).count === 1 + expected, 300, `${app} did not open its ${expected} window(s)`);
    const seconds = ((performance.now() - pressed) / 1000).toFixed(1);
    const looks = [];
    await until(page, name, async () => looks.push((await changed(page, besideAmy)).colours) && looks.at(-1) > 140, 60, `${app}'s window shows nothing`);
    opened.push(`${app} in ${seconds} s (${looks.join(", ")} colours)`);
    await page.screenshot({ path: `${evidence}${name}-amy-${app}.png` });
    // Its first window, the program's own, takes the focus by its button.
    if ((await windows(page)).focused !== 1) await click(page, [520 + 312 + 150, 12]);
    await until(page, name, async () => (await windows(page)).focused === 1, 20, `${app} has no focus`);
    if (app === apps[0][0]) {
      const { pixels } = await changed(page);
      await page.keyboard.press("Control+Alt+Shift+KeyF");
      await until(page, name, async () => !await taskbar(page) && (await changed(page)).pixels > pixels * 1.2, 60, `${app} does not fill the screen`);
      await page.keyboard.press("Control+Alt+Shift+KeyF");
      await until(page, name, () => taskbar(page), 20, `${app} stayed fullscreen`);
    }
    // Closed window by window until amy-gui is left alone. One that goes with the window closed before it
    // (mtPaint's toolbar) leaves the list while this waits: amy-gui, focused then, is not to be closed.
    for (let left; (left = await windows(page)).count > 1;) {
      if (left.focused < 1) await click(page, [520 + 312 * (left.count - 1) + 150, 12]);
      await until(page, name, async () => { const now = await windows(page); return now.focused >= 1 || now.count === 1; }, 20, `${app} has no focus to close`);
      if ((await windows(page)).count === 1) break;
      await page.keyboard.press("Control+Alt+w");
      await until(page, name, async () => (await windows(page)).count < left.count, 40, `${app}'s window did not close`);
      if (expected > 1) await sleep(1500);
    }
  }
  console.log(`${name}: opened from amy-gui: ${opened.join(", ")}`);
}
