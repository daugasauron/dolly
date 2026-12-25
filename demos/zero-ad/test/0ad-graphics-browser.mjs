// 0 A.D. on gpu@0, on a real adapter, on the private X display DISPLAY names, in Chrome and the
// installed Firefox: from the main menu, high textures and 16x filtering are saved and a skirmish
// as the Britons starts; then, from the shell, the combat demo is played: units selected by a drag
// walk at a right click, a quicksave is loaded, its sound reaches the page, and the engine's own
// screenshot (F2) has the game's HUD and no pixel that would show the terminal through it.
// Usage: [DOLLY_BROWSER=firefox] node demos/zero-ad/test/0ad-graphics-browser.mjs
import assert from "node:assert/strict";
import { mkdir, readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { acceptDownload, delay, demoTest, meterAudio, shellPrompt } from "../../browser.mjs";

const output = new URL("../../../build/0ad/", import.meta.url).pathname;
await mkdir(output, { recursive: true });
// The food icon's light outline marks the game's HUD, which the loading screen has not.
const hasGameHud = (page, png) => page.evaluate(async encoded => {
  const bitmap = await createImageBitmap(new Blob([Uint8Array.from(atob(encoded), letter => letter.charCodeAt(0))], { type: "image/png" }));
  const context = new OffscreenCanvas(24, 20).getContext("2d");
  context.drawImage(bitmap, -8, -5);
  const pixels = context.getImageData(0, 0, 24, 20).data;
  let bright = 0;
  for (let i = 0; i < pixels.length; i += 4) bright += pixels[i] > 170 && pixels[i + 1] > 170 && pixels[i + 2] > 170;
  return bright > 32;
}, png.toString("base64"));

for (const browser of browsers) await demoTest("0ad graphics", { image: "zero-ad", timeout: 300_000, browser, webgpu: "window" }, async ({ open }) => {
  const errors = [];
  const { page, run, start, prompt } = await open({ prompt: null, viewport: { width: 1024, height: 768 }, setup: async page => {
    page.on("pageerror", error => errors.push(error.message));
    await page.addInitScript(meterAudio);
  } });
  const stats = name => page.evaluate(name => __dolly.gpu.stats?.[name] ?? 0, name);
  // The frames drawn once the game has read the input it was given.
  const advance = async count => {
    await page.waitForFunction(() => __dolly.inputTransport.inputIdle());
    await page.waitForFunction(target => __dolly.gpu.stats?.frames >= target, await stats("frames") + count);
  };
  const click = async (x, y, options) => { await page.mouse.click(x, y, options); await advance(3); await delay(200); };
  // Skinning runs in compute shaders once a match shows its units; the menu and the loading screen
  // dispatch none. Firefox under Xvfb shows no WebGPU canvas, so only Chrome's page is looked at.
  const inMatch = async (dispatches, name) => {
    await page.waitForFunction(dispatches => __dolly.gpu.stats?.dispatches > dispatches, dispatches, { timeout: 90_000 });
    await advance(20);
    if (browser === "chromium") assert.ok(await hasGameHud(page, await page.screenshot({ path: `${output}${name}.png` })), `${name} shows its HUD`);
  };
  const download = async (path, encoding = "utf8") => {
    const file = await acceptDownload(page, () => run(`download ${path}`));
    return readFile(await file.path(), encoding);
  };
  const cleanLog = async () => assert.doesNotMatch(await download("/opt/0ad/logs/interestinglog.html"), /class="error"|class="warning"/);

  await page.waitForFunction(() => __dolly.gpu.stats?.frames >= 90);
  assert.equal(await page.evaluate(() => __dolly.gpu.isFallbackAdapter), false);
  await click(363, 578); // Upstream's first-run welcome.
  await click(180, 286); await click(410, 285); // Settings, Options.
  await click(200, 123); // Advanced graphics.
  for (const row of [184, 212]) { await click(800, row); await page.keyboard.press("End"); await page.keyboard.press("Enter"); }
  await click(598, 728); await click(770, 728); // Save high textures and 16x filtering, and leave.
  await click(180, 222); await click(412, 221); // Single player, Skirmish.
  await click(430, 92); await click(408, 178); // Britons, outside the original Athens-only bundle.
  let dispatches = await stats("dispatches");
  await page.mouse.click(929, 730);
  await inMatch(dispatches, "skirmish");
  await page.keyboard.press("Control+F10");
  await prompt(shellPrompt);
  await cleanLog();
  // The saved 16x filtering reached the samplers the game asked gpu@0 for.
  assert.match(await download("/opt/0ad/logs/mainlog.html"), /Dolly GPU: samplers filter at 16x anisotropy/);
  await run("grep -qx 'textures.quality = \"2\"' /opt/0ad/data/config/user.cfg && grep -qx 'textures.maxanisotropy = \"16\"' /opt/0ad/data/config/user.cfg");
  await run("cat $(find /opt/0ad/data/replays -name commands.txt) > /tmp/skirmish.txt && rm -r /opt/0ad/data/replays/*");
  const { map, settings } = JSON.parse((await download("/tmp/skirmish.txt")).match(/^start (.*)$/m)[1]);
  assert.deepEqual([map, settings.PlayerData.find(Boolean).Civ], ["maps/skirmishes/acropolis_bay_2p", "brit"]);

  await page.evaluate(() => { audioMeters.length = 0; });
  dispatches = await stats("dispatches");
  const demo = start("zero-ad -autostart=scenarios/combat_demo");
  await inMatch(dispatches, "combat");
  await page.keyboard.press("F10"); await advance(2); await delay(600);
  await page.keyboard.press("F10"); await advance(2); await delay(600);
  await page.mouse.move(535, 350); await page.mouse.down();
  await page.mouse.move(595, 610, { steps: 5 }); await page.mouse.up(); await advance(2);
  await page.mouse.click(360, 390, { button: "right" }); await advance(8);
  await page.keyboard.press("Shift+F5"); await advance(2); await delay(600);
  await page.keyboard.press("Shift+F8"); await advance(4);
  await page.waitForFunction(() => audioMeters.some(peak => Math.max(...peak) > 1e-4));
  await page.keyboard.press("F2"); await advance(4);
  assert.equal(demo.status, null);
  await page.keyboard.press("Control+c");
  assert.ok([0, 130].includes(await demo.done));
  await page.waitForFunction(() => !__dolly.graphicsActive && __dolly.audio.activeScopes === 0 && __dolly.audio.queuedFrames === 0);
  await cleanLog();
  assert.ok(await hasGameHud(page, await download("/opt/0ad/data/screenshots/screenshot0001.png", null)), "the engine's screenshot has the game's HUD");
  assert.match(await download("/opt/0ad/logs/mainlog.html"), /Dolly GPU: frame readback [1-9]\d*x\d+, 0 non-opaque pixels/,
    "the game's window must not show the terminal through the scene's alpha");
  await run("cat $(find /opt/0ad/data/replays -name commands.txt) > /tmp/combat.txt");
  const replay = await download("/tmp/combat.txt");
  assert.ok(replay.split("\n").filter(line => line.startsWith("cmd 1 ")).map(line => JSON.parse(line.slice(6)))
    .some(command => command.type === "walk" && command.entities.length), "the drag's selection walks at the right click");
  const turns = [...replay.matchAll(/^turn (\d+) /gm)].map(match => Number(match[1]));
  assert.ok(turns.some((turn, index) => index > 0 && turn < turns[index - 1]), "the quickload restores an earlier turn");
  assert.deepEqual(errors, []);
});
