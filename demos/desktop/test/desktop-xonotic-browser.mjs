// Xonotic on the desktop, drawn on gpu@0 (gpu-desktop.mjs): its tile in the package manager's Games
// installs it and opens its menu in an X window. Then, from Ghostty, a bot match on stormkeep,
// joined, in a window and, after 120 s, fullscreen at 1600x900 for 60 s from its reload (40 s
// left 3 frames to sample in round 019m's Chromium), recorded; and the recording replayed as fast as it draws (-benchmark), in a 1024x768 window and
// fullscreen. Each frame comes back from the GPU through libdolly-gpu into the X window, and the
// engine leaves its software surface undrawn: every frame sampled has the world's thousands of
// colours, never that surface's black.
// The frame rates: the match's frames gpu@0 drew each second, which the page counts, and the
// replays'. Last, a match in a window is closed by its title bar's button after a click in it,
// which may take the pointer, and Escape, which gives it back.
// Usage: [DOLLY_BROWSER=firefox] node demos/desktop/test/desktop-xonotic-browser.mjs
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { accent, afterX, at, categoriesTab, categoryRow, changed, click, clickIn, closeByTitleBar, desktop, evidence, focusedFrame, ghostty, gpuFrames,
  gpuBoxShown, install, keep, near, seesGpuBox, sleep, taskbar, type, until, windowFrame } from "./gpu-desktop.mjs";

const benchmark = /(\d+) frames ([\d.]+) seconds ([\d.]+) fps/;
const locked = page => page.evaluate(() => document.pointerLockElement?.id === "display");

for (const name of browsers) await desktop(name, async page => {
  await mkdir(evidence, { recursive: true });
  // The tile, the fourth of Games: its install opens the menu in a window of its own.
  await page.mouse.move(...await at(page, 400, 700));
  await page.keyboard.press("Control+Alt+p");
  await until(page, name, async () => await near(page, categoriesTab, accent) > 800, 120, "amy-gui shows no categories");
  await sleep(3000);
  await keep(page);
  const pressed = performance.now();
  await click(page, install(categoryRow("Games"), 3));
  await until(page, name, async () => { const now = await changed(page); return now.pixels > 500_000 && now.colours > 1000; }, 600,
    "Xonotic's menu did not open from its tile");
  const opened = ((performance.now() - pressed) / 1000).toFixed(0);
  await sleep(5000);
  await page.screenshot({ path: `${evidence}${name}-xonotic-menu.png` });
  await page.keyboard.press("Control+Alt+w");
  await until(page, name, async () => (await changed(page)).pixels < 450_000, 60, "Xonotic's window did not close");
  // amy-gui's next, once IceWM has given it the focus back: pressed sooner, Ctrl+Alt+W closed
  // nothing (Firefox, 10 December), and Ghostty then opened where amy-gui left it room, not
  // where the test reads it.
  await windowFrame(page, name, "amy-gui");
  await page.keyboard.press("Control+Alt+w");
  await until(page, name, async () => await focusedFrame(page) === null, 30, "Ctrl+Alt+W did not close amy-gui");

  // The match and its replays, from Ghostty, one command each, typed once the one before has
  // quit: each ends by clearing Ghostty and filling it with a colour of its own, which the test
  // waits for (round 10m of 0.1.10, Firefox: typed as one line with sleeps between, a replay over
  // between two looks put the test a stage behind, and it took the fullscreen replay for its last
  // match). Each stage until its end: every two seconds, how many colours the changed pixels have,
  // and the frames gpu@0 drew each second over its last 10 s. In the match, Space every two seconds
  // joins it and respawns the player, as the game asks (cl_welcome 0: no welcome dialog, which
  // would pause it).
  await ghostty(page, name);
  await keep(page);
  const run = (command, [r, g, b]) =>
    type(page, `${command}; printf '\\033[2J\\033[H\\033[48;2;${r};${g};${b}m%320s\\033[0m\\n' ''\n`);
  const ended = colour => async () => await near(page, [0, 0, 1600, 900], colour) > 10_000;
  const colours = { match: [255, 0, 255], window: [255, 0, 128], fullscreen: [128, 0, 255] };
  const stages = {};
  // A stage lasts as long as its game: a replay is the engine's benchmark, drawn as fast as the
  // machine lets it, and beside round 11i's images stage (load average 25) the window's ran past the
  // 600 s it was given, still drawing (12 December, gate run 2). A stage fails only once gpu@0 has
  // drawn no frame for this long (2.4 s from a replay's command to its first frame, quiet; the
  // longest wait each stage had is in its line below).
  const stall = 120_000;
  const play = async (stage, fullscreen, condition, key) => {
    // Each look too, so a stage with too few samples says why, and the first look after the world
    // showed that is not sampled is kept, a reload's black before it being no flaw. A look is
    // sampled once its frame changed 400,000 pixels, fullscreen too: the world's dark ceiling and
    // shadows are near the desktop's colours, and fullscreen frames of it changed as few as 773,000
    // of 1,440,000 (9 December, Chromium: 21 such looks, each the world, under the 900,000 this asked).
    // A look is the game's only if gpu@0 drew a frame after it: a stage's last may come once its
    // window has closed, the desktop under it shown flat until its programs draw again, before
    // Ghostty's colour ends the stage (round 11c, Chromium: a replay's last, 841,405 pixels of 666
    // colours; work/evidence-2026-12-11/xonotic-hunt/end-3, gpu@0's count unchanged at that read).
    const frames = [], looks = [], started = performance.now();
    let flat = false, sampled = 0, lastFrame = started, longestWait = 0;
    // A stage that fails says how gpu@0 drew through it, the page's overall deadline (the desktop's
    // browser closed) included.
    const story = () => `gpu@0's frames a second between looks: ${frames.slice(1).map(([time, count], index) =>
      `${((time - started) / 1000).toFixed(0)} s ${((count - frames[index][1]) / ((time - frames[index][0]) / 1000)).toFixed(1)}/s`).join(", ")}; ` +
      `its looks: ${looks.map(({ text }) => text).join("; ")}`;
    try {
      for (; !await condition(); await sleep(2000)) {
        if (key) await page.keyboard.press(key);
        const now = await changed(page);
        frames.push([performance.now(), await gpuFrames(page)]);
        if (frames.length > 1 && frames.at(-1)[1] > frames.at(-2)[1]) lastFrame = frames.at(-1)[0];
        longestWait = Math.max(longestWait, frames.at(-1)[0] - lastFrame);
        if (frames.at(-1)[0] - lastFrame > stall) {
          await page.screenshot({ path: `${evidence}${name}-xonotic-failed.png` });
          throw new Error(`gpu@0 drew no frame for ${stall / 1000} s`);
        }
        const shown = await gpuBoxShown(page);
        const look = { text: `${((performance.now() - started) / 1000).toFixed(0)} s ${now.pixels} pixels ${now.colours} colours${shown ? "" : " hidden"}` };
        looks.push(look);
        if (fullscreen && !seesGpuBox(name)) { if (shown) look.sample = "shown"; }
        else if (now.pixels > 400_000) look.sample = now.colours;
        else if (fullscreen && sampled && !flat) {
          flat = true;
          const png = await page.evaluate(() => displaySnapshot.toDataURL());
          await writeFile(`${evidence}${name}-xonotic-${stage}-flat.png`, Buffer.from(png.split(",")[1], "base64"));
        }
        if (look.sample !== undefined && ++sampled === 8) await page.screenshot({ path: `${evidence}${name}-xonotic-${stage}.png` });
      }
    } catch (error) {
      throw new Error(`${stage}: ${error.message}; ${story()}`);
    }
    const drawn = await gpuFrames(page);
    looks.forEach((look, index) => { look.drawnAfter = (frames[index + 1]?.[1] ?? drawn) > frames[index][1]; });
    const samples = looks.filter(look => look.sample !== undefined && look.drawnAfter);
    // A replay is the engine's benchmark, whose frames its log counts (below), and Firefox may draw
    // one so fast that it is over before it is looked at (rounds 019v, 019y, 019z).
    if (!frames.length && stage.startsWith("replay")) return void (stages[stage] = { samples, looks, rate: 0, longestWait });
    if (!frames.length) {
      // Hunt of 9 December, Firefox: the match's window "opened" and the taskbar was gone at once.
      await page.screenshot({ path: `${evidence}${name}-xonotic-failed.png` });
      throw new Error(`${stage}: it had ended when it was first looked at`);
    }
    const last = frames.at(-1), from = frames.findLast(([time]) => time <= last[0] - 10_000) ?? frames[0];
    stages[stage] = { samples, looks, rate: (last[1] - from[1]) / ((last[0] - from[0]) / 1000), longestWait };
  };
  await run("xonotic +sv_public 0 +maxplayers 8 +bot_number 4 +minplayers 0 +g_warmup 0 +cl_welcome 0 +log_file live.log " +
    "+record live stormkeep +defer 120 \"vid_fullscreen 1; vid_width 1600; vid_height 900; vid_restart\" " +
    "+defer 121 \"defer 60 stop; defer 61 quit\"", colours.match);
  await until(page, name, async () => (await changed(page)).pixels > 400_000 && await taskbar(page), 300, "the match's window did not open");
  // The window's stage ends when gpu@0 shows its box, which it does only for a window covering the
  // screen. Not when the taskbar is gone: about a second after Xonotic starts, Firefox stalls 10 s,
  // then draws a frame or two without it (9 December: 1 of 10 probes, and the hunt's Firefox run 4).
  await play("match-window", false, () => gpuBoxShown(page), "Space");
  await play("match-fullscreen", true, ended(colours.match), "Space");
  await run("xonotic +vid_fullscreen 0 +vid_width 1024 +vid_height 768 +log_file window.log -benchmark live", colours.window);
  await play("replay-window", false, ended(colours.window));
  await run("xonotic +vid_fullscreen 1 +vid_width 1600 +vid_height 900 +log_file full.log -benchmark live", colours.fullscreen);
  await play("replay-fullscreen", true, ended(colours.fullscreen));
  for (const [stage, { samples, looks, rate, longestWait }] of Object.entries(stages)) {
    const played = samples.slice(-5), flat = played.filter(({ sample }) => sample !== "shown" && sample <= 1000);
    console.log(`desktop xonotic ${name}: ${stage}, ${samples.length} of ${looks.length} looks sampled, the last ones in ` +
      `${played.map(({ sample }) => sample).join(" ")} colours; ${rate.toFixed(1)} frames a second at its end; ` +
      `the longest wait for a frame ${(longestWait / 1000).toFixed(0)} s`);
    // A match: most of its last five (Firefox's drawing stalls at times: round 019x, 9.3 frames a
    // second in the window, two of the five nearly flat). A replay: every one seen, however few.
    assert.ok(stage.startsWith("replay") ? !flat.length : played.length === 5 && flat.length <= 2,
      `${stage}: its frames show the world, not a flat surface (${played.length} sampled last, flat: ` +
      `${flat.map(({ text }) => text).join("; ") || "none"}); its looks: ` +
      looks.map(({ text, drawnAfter }) => drawnAfter ? text : `${text}, no frame after it`).join("; "));
  }

  // A match in a window, left as a player leaves it: a click in it, then its title bar's button.
  await keep(page);
  await type(page, "xonotic +vid_fullscreen 0 +vid_width 1024 +vid_height 768 +sv_public 0 +bot_number 2 +cl_welcome 0 " +
    "+g_warmup 0 +map stormkeep\n");
  await until(page, name, async () => (await changed(page)).pixels > 400_000, 300, "the last match's window did not open");
  await until(page, name, async () => { const first = await gpuFrames(page); await sleep(3000); return await gpuFrames(page) - first > 10; },
    300, "the last match never drew");
  await sleep(10_000);
  await clickIn(page, await windowFrame(page, name, "Xonotic"));
  await sleep(3000);
  if (await locked(page)) {
    await page.keyboard.press("Escape");
    await until(page, name, async () => !await locked(page), 10, "Escape did not give the pointer back");
  }
  await closeByTitleBar(page, name, await windowFrame(page, name, "Xonotic"), "Xonotic in a match");
  // The engine's logs, read by the page's shell once the X server has ended, each check with its
  // log and the shell's screen should it fail.
  const logs = "/home/dolly/.xonotic/data";
  const shell = async (what, command) => {
    const { status, screen } = await page.evaluate(async command =>
      ({ status: await __dolly.submit(command), screen: await __dolly.visibleTerminalText() }), command);
    assert.equal(status, 0, `${what}: ${command} ended with ${status}\n${screen}`);
    return screen;
  };
  const { status, screen } = await afterX(page, `ls -l ${logs}/live.log ${logs}/window.log ${logs}/full.log`);
  assert.equal(status, 0, `the engine's logs, the match's live.log and the replays' window.log and full.log:\n${screen}`);
  await shell("live.log: the match drawn on gpu@0, on stormkeep, with the player", `grep -q 'dpgpurast: drawing on gpu@0' ${logs}/live.log && ` +
    `grep -q 'SpawnServer: stormkeep' ${logs}/live.log && grep -q 'is now playing' ${logs}/live.log`);
  await shell("live.log: four bots", `test "$(grep -c '\\[BOT\\].* connected' ${logs}/live.log)" -ge 4`);
  const rates = (await shell("window.log and full.log: the replays' frame rates", `grep -h ' frames ' ${logs}/window.log ${logs}/full.log`))
    .split("\n").map(line => line.match(benchmark)).filter(Boolean);
  assert.equal(rates.length, 2, "both replays printed their frame rates");
  console.log(`desktop xonotic ${name}: opened from its tile ${opened} s after the press; a bot match on stormkeep with 4 bots, ` +
    `in a window and fullscreen; replayed at ${rates[0][3]} fps in a 1024x768 window and ${rates[1][3]} fps fullscreen at 1600x900 ` +
    `(${rates[0][1]} and ${rates[1][1]} frames)`);
  console.log(`desktop xonotic: ${name} passed`);
});
