// 0 A.D. on the desktop, drawn on gpu@0 (gpu-desktop.mjs): its tile in the package manager's Games
// installs it and opens its main menu in an X window. Then, from Ghostty, the combat demo in a
// 1024x768 window and fullscreen (the desktop's Ctrl+Alt+Shift+F), each a minute: the frames gpu@0
// drew each second, which the page counts, and frames sampled with the battle's thousands of
// colours. Each frame comes back from the GPU through libdolly-gpu into the X window. Then, back
// in its window by the chord, a click in the battle and its title bar's close button close it.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-zero-ad-browser.mjs
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { accent, at, categoriesTab, categoryRow, changed, click, clickIn, closeByTitleBar, desktop, evidence, focusedFrame, ghostty, gpuFrames, install,
  gpuBoxShown, keep, near, seesGpuBox, sleep, taskbar, type, until, windowFrame } from "./gpu-desktop.mjs";

for (const name of browsers) await desktop(name, async page => {
  await mkdir(evidence, { recursive: true });
  // The tile, the fifth of Games: its install opens the main menu in a window of its own.
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(page, name, async () => await near(page, categoriesTab, accent) > 800, 120, "amy-gui shows no categories");
  await sleep(3000);
  await keep(page);
  const pressed = performance.now();
  await click(page, install(categoryRow("Games"), 4));
  await until(page, name, async () => { const now = await changed(page); return now.pixels > 500_000 && now.colours > 1000; }, 900,
    "0 A.D.'s menu did not open from its tile");
  const opened = ((performance.now() - pressed) / 1000).toFixed(0);
  await sleep(5000);
  await page.screenshot({ path: `${evidence}${name}-zero-ad-menu.png` });
  await page.keyboard.press("Control+F10");
  await until(page, name, async () => (await changed(page)).pixels < 450_000, 60, "0 A.D. did not exit");
  await page.keyboard.press("Control+Alt+w");
  await sleep(2000);

  // The combat demo, once its units move: a minute in the window, a minute fullscreen.
  await ghostty(page, name);
  await keep(page);
  // As an observer (-autostart-player=-1): the demo defeats player 1 at once, and the dialog that
  // says so stays over the battle.
  await type(page, "zero-ad -autostart=scenarios/combat_demo -autostart-player=-1\n");
  await until(page, name, async () => (await changed(page)).pixels > 400_000, 600, "the match's window did not open");
  const play = async (stage, pixels) => {
    const colours = [], first = await gpuFrames(page), started = performance.now();
    for (let sample = 0; sample < 12; sample++) {
      await sleep(5000);
      if (stage === "fullscreen" && !seesGpuBox(name)) {
        assert.ok(await gpuBoxShown(page), `${stage}: the page shows gpu@0's frames`);
        colours.push("shown");
      } else {
        const now = await changed(page);
        assert.ok(now.pixels > pixels && now.colours > 1000, `${stage}: a frame shows the battle (${now.pixels} pixels changed, ${now.colours} colours)`);
        colours.push(now.colours);
      }
      if (sample === 6) await page.screenshot({ path: `${evidence}${name}-zero-ad-${stage}.png` });
    }
    const rate = (await gpuFrames(page) - first) / ((performance.now() - started) / 1000);
    console.log(`desktop zero-ad ${name}: ${stage}, ${rate.toFixed(1)} frames a second, frames sampled in ${colours.join(" ")} colours`);
    return rate;
  };
  // gpu@0 draws steadily once the scenario has loaded (the loading screen draws few frames); then
  // its units take some seconds to meet.
  await until(page, name, async () => { const first = await gpuFrames(page); await sleep(3000); return await gpuFrames(page) - first > 10; },
    600, "the match never drew");
  await sleep(15_000);
  const windowed = await play("window", 400_000);
  await page.keyboard.press("Control+Alt+Shift+f");
  await until(page, name, async () => !await taskbar(page), 60, "0 A.D. did not go fullscreen");
  await sleep(5000);
  const fullscreen = await play("fullscreen", 900_000);
  // Back in its window by the chord, then left as a player leaves a game: a click in the battle,
  // and its title bar's close button.
  await page.keyboard.press("Control+Alt+Shift+f");
  await until(page, name, () => taskbar(page), 60, "0 A.D. stayed fullscreen");
  // Its frame shows a moment after the taskbar (Firefox, round 019m).
  await until(page, name, async () => !!await focusedFrame(page), 30, "0 A.D.'s frame did not show back from fullscreen");
  await clickIn(page, await windowFrame(page, name, "0 A.D., back from fullscreen,"));
  await sleep(2000);
  await until(page, name, async () => !!await focusedFrame(page), 30, "0 A.D.'s frame did not show after the click");
  await closeByTitleBar(page, name, await windowFrame(page, name, "0 A.D."), "0 A.D.");
  console.log(`desktop zero-ad ${name}: opened from its tile ${opened} s after the press; the combat demo at ` +
    `${windowed.toFixed(1)} frames a second in a 1024x768 window and ${fullscreen.toFixed(1)} fullscreen at 1600x900`);
  console.log(`desktop zero-ad: ${name} passed`);
});
