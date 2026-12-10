// 3D New Era AI's editor on gpu@0, on a real adapter, on the private X display DISPLAY names:
// Chrome on Vulkan, or the installed Firefox (docs/gpu.md). newera-editor opens the editor under
// the page's credit line, which links 3dneweraai.com. In its plan the walls tool draws a closed
// rectangle and the rooms tool makes a room of it; the catalog's single bed is placed in it and
// dragged to its other half; Plan › Import 3D model brings ~/Models' chair, a GLB, through zenity's
// dialog; Ctrl+S saves the project through zenity. Once the window is closed, newera's own MCP
// server (stdio) reads the saved file in the shell, and download@0 hands its answer to the test:
// four walls that close, one room, the bed where it was dragged, the chair's model. No request
// leaves the page's origin, and WebGPU reports no error.
// Usage: [DOLLY_BROWSER=firefox] node demos/newera/test/newera-gpu-browser.mjs
import assert from "node:assert/strict";
import { readFile, writeFile } from "node:fs/promises";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, shownColor, shownShades } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "newera-editor");
  // Firefox hands WebGPU's frames to its compositor without reading them back, which a display
  // without a GPU, as Xvfb is, does not show: read back, its screenshots have them too.
  const browser = name === "firefox"
    ? await launchInstalledFirefox({ "dom.webgpu.allow-present-without-readback": false })
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 600_000);
  let saving;
  try {
    const context = await browser.newContext({ viewport: { width: 1600, height: 900 }, acceptDownloads: true });
    const page = await context.newPage(), errors = [], outside = [];
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    // WebGPU's validation errors reach the page's console after their batch is answered.
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    page.on("request", request => {
      if (!/^(?:blob|data):/.test(request.url()) && new URL(request.url()).origin !== server.origin) outside.push(request.url());
    });
    const started = Date.now();
    await page.goto(server.origin + "/newera-editor/");
    await page.waitForFunction(() => window.__dolly?.gpu?.active, null, { polling: 250, timeout: 180_000 });
    await page.waitForFunction(() => __dolly.gpu.stats?.frames > 0, null, { polling: 250, timeout: 180_000 });
    const shown = (Date.now() - started) / 1000;
    // The page's own line under the display credits 3D New Era AI.
    const credit = page.locator("footer.credits a");
    assert.equal(await credit.getAttribute("href"), "https://3dneweraai.com");
    assert.ok(await credit.isVisible(), "the credit's link shows");

    // The sky of the 3D view, light blue while the editor answers: zenity's window, which takes the
    // page, and the backdrop of a running job's dialog (opening, saving) darken it. Idle is a light
    // sky through 1.5 s, longer than the editor takes to read a dialog's answer and start its job.
    const sky = async () => { const [red, , blue] = await shownColor(page, 1300, 500); return red > 120 && blue > 180; };
    const until = async (predicate, what, timeout = 120_000) => {
      for (const end = Date.now() + timeout; !await predicate();) {
        if (Date.now() > end) throw new Error(`${name}: ${what} never came`);
        await sleep(250);
      }
    };
    const idle = async () => {
      for (let since = Date.now(); Date.now() - since < 1500; await sleep(250)) {
        if (!await sky()) { await until(sky, "the editor's light sky"); since = Date.now(); }
      }
    };
    const zenity = () => until(async () => (await shownColor(page, 1000, 490)).every(value => value < 40), "zenity's window");
    // Text in a box of the display: some of its pixels light.
    const lit = (x, y, width) => async () => (await shownShades(page, { x, y, width, height: 14 })).light > 0.02;
    // An action on zenity's listing that does what it should, made again when it did not (at most
    // twice, each named in the passed line). egui counts a click that comes within 0.3 s of the one
    // before as the second of a double click, so clicks wait that long.
    const again = [];
    const clickUntil = async (click, done, what) => {
      for (let tries = 0; ; tries++) {
        await click();
        try { return await until(done, what, 5000); } catch (error) { if (tries === 2) throw error; again.push(what); }
      }
    };
    const drag = async (from, to) => {
      await page.mouse.move(...from);
      await page.mouse.down();
      for (let step = 1; step <= 20; step++) {
        await page.mouse.move(from[0] + (to[0] - from[0]) * step / 20, from[1] + (to[1] - from[1]) * step / 20);
        await sleep(30);
      }
      await page.mouse.up();
      await sleep(500);
    };
    // Each launch asks how to connect an AI to the window (the editor keeps no settings on Dolly):
    // its Close button is the theme's blue. Escape closes it.
    await until(async () => { const [red, green, blue] = await shownColor(page, 1063, 751); return blue > 200 && red < 150 && green < 160; },
      "the connection dialog");
    await clickUntil(() => page.keyboard.press("Escape"), sky, "the dialog closed");
    await idle();

    // Walls (W): the corners of a 4 by 3 m rectangle, the first again, a double click to end there.
    // Rooms (R): a double click inside finds the room the walls close.
    await page.mouse.move(677, 300);
    await page.keyboard.press("w");
    for (const corner of [[517, 180], [837, 180], [837, 420], [517, 420], [517, 180]]) {
      await page.mouse.click(...corner);
      await sleep(400);
    }
    await page.mouse.dblclick(517, 180);
    await sleep(600);
    await page.keyboard.press("r");
    await page.mouse.dblclick(677, 300);
    await sleep(600);
    // The catalog's Bedroom, its single bed, a click in the room's left half places it there; with
    // Select (V) it is dragged 2 m into the right half.
    await page.keyboard.press("v");
    await page.mouse.click(90, 285);
    await sleep(500);
    await page.mouse.click(110, 435);
    await sleep(300);
    await page.mouse.click(600, 300);
    await sleep(500);
    await page.keyboard.press("v");
    await drag([600, 300], [760, 340]);

    // Plan › Import 3D model: zenity's dialog, Home, Models, the chair, Open; the import is a job.
    await page.mouse.click(89, 16);
    await sleep(500);
    await page.mouse.click(158, 581);
    await zenity();
    await sleep(500);
    await clickUntil(() => page.mouse.click(72, 18), lit(12, 43, 50), "~'s Models/");
    await sleep(600);
    await clickUntil(() => page.mouse.dblclick(40, 50), lit(100, 43, 70), "the chair's file");
    await sleep(600);
    await clickUntil(() => page.mouse.click(80, 50),
      async () => { const [red, , blue] = await shownColor(page, 120, 44); return blue > red + 40; }, "the chair chosen");
    await page.mouse.click(1567, 854);
    await idle();
    // The chair comes in at the middle of the plan, right of the room: dragged into its left half. The
    // 3D view's cutaway shows the room with both.
    await drag([935, 292], [585, 332]);
    await page.mouse.click(768, 55);
    await idle();
    await page.screenshot({ path: `build/newera-editor-${name}.png` });
    // Ctrl+S: zenity's save dialog, in ~ with the project's name; the save is a job.
    await page.keyboard.press("Control+s");
    await zenity();
    await sleep(500);
    await until(lit(62, 824, 90), "the project's name");
    // Typed over the name it offers, "Nova casa.newera", which ends further right.
    await clickUntil(async () => {
      await page.mouse.click(800, 830);
      await sleep(300);
      await page.keyboard.press("Control+a");
      await page.keyboard.type("plan.newera", { delay: 30 });
    }, async () => !await lit(140, 824, 25)(), "the name typed");
    saving = await page.screenshot();
    await page.keyboard.press("Enter");
    await idle();
    const frames = await page.evaluate(() => __dolly.gpu.stats.frames);

    // The page has no window manager: Ctrl+Alt+W is the window's close button. Unsaved, the editor
    // would ask first.
    await page.keyboard.press("Control+Alt+w");
    await page.waitForFunction(() => !__dolly.gpu.active, null, { polling: 250, timeout: 60_000 });
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    const run = async command => {
      if (await page.evaluate(line => __dolly.submit(line), command) === 0) return;
      await page.evaluate(() => __dolly.submit("ls -la /home/dolly"));
      assert.fail(`${command}\n${await page.evaluate(() => __dolly.visibleTerminalText())}`);
    };
    const call = (id, name, args) => `'${JSON.stringify({ jsonrpc: "2.0", id, method: "tools/call", params: { name, arguments: args } })}'`;
    await run(`printf '%s\\n' '${JSON.stringify({ jsonrpc: "2.0", id: 1, method: "initialize",
      params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "test", version: "1" } } })}' ` +
      `'{"jsonrpc":"2.0","method":"notifications/initialized"}' ${call(2, "home", { detail: "summary" })} ` +
      `${call(3, "home", { kinds: ["walls", "furniture"], ndjson: true })} | newera mcp --standalone /home/dolly/plan.newera > /tmp/home.ndjson`);
    await run("download /tmp/home.ndjson");
    const saved = page.waitForEvent("download");
    await page.click("#downloads li button");
    const answers = new Map((await readFile(await (await saved).path(), "utf8")).trim().split("\n")
      .map(line => JSON.parse(line)).map(answer => [answer.id, answer.result.structuredContent]));

    const { counts, rooms: [[, , area]] } = answers.get(2);
    assert.deepEqual([counts.walls, counts.rooms, counts.furniture], [4, 1, 2], JSON.stringify(counts));
    assert.ok(area > 9 && area < 13, `the room is 4 by 3 m less the walls: ${area} m²`);
    const rows = answers.get(3).lines.slice(1);
    const walls = rows.filter(row => row.k === "walls");
    for (const [index, wall] of walls.entries()) {
      assert.deepEqual(wall.b, walls[(index + 1) % walls.length].a, `the walls close: ${JSON.stringify(walls)}`);
    }
    const xs = walls.flatMap(wall => [wall.a[0], wall.b[0]]), middle = (Math.min(...xs) + Math.max(...xs)) / 2;
    const bed = rows.find(row => row.cat === "bed-single"), chair = rows.find(row => row.cat === "imported");
    assert.ok(bed.at[0] > middle && bed.at[0] < Math.max(...xs), `the bed was dragged into the right half: ${JSON.stringify(bed)}`);
    assert.match(chair.model, /\/chair-damask-purplegold\.glb$/, JSON.stringify(chair));
    assert.ok(chair.at[0] < middle && chair.at[0] > Math.min(...xs), `the chair was dragged into the left half: ${JSON.stringify(chair)}`);
    assert.deepEqual(chair.wdh.map(Math.round), [83, 57, 69], "the chair keeps its size in the GLB");

    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
    assert.deepEqual(outside, [], `${name}: nothing leaves the page's origin`);
    console.log(`newera-gpu: ${name} passed (shown in ${shown.toFixed(1)} s, ${frames} frames; ` +
      `bed at ${bed.at}, chair at ${chair.at}, room ${area} m², again: ${again.join(", ") || "none"})`);
  } catch (error) {
    await browser.contexts()[0]?.pages()[0]?.screenshot({ path: `build/newera-failed-${name}.png` }).catch(() => {});
    if (saving) await writeFile(`build/newera-failed-${name}-saving.png`, saving);
    throw error;
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
