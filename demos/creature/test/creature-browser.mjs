// The creature's own page as a visitor meets it, on gpu@0 with a real adapter: one pull changes the address, WALK and it walks; the same
// address opened by somebody else walks too; a wrong one gives the plain creature and says so. At a phone's
// size (Chrome) nothing of the image is fetched before the tap that names how much it is.
// Usage: [SHOTS=DIRECTORY] [DOLLY_BROWSER=firefox] [CREATURE_AT=ADDRESS] node demos/creature/test/creature-browser.mjs
import assert from "node:assert/strict";
import { chromium, devices } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { browsers } from "../../browsers.mjs";
import { delay, gpuWindow } from "../../browser.mjs";

process.env.DOLLY_PORT ??= "0";
const address = process.env.CREATURE_AT ?? `${(await import("../serve.mjs")).server.origin}/play/`;
const [name] = browsers, W = 1280, H = 800;
const button = i => [W / 2 + (i - 2) * 124, H - 40]; // The row of five below the clay (hand.gd).

const browser = await (name === "firefox" ? launchInstalledFirefox() : chromium.launch({ channel: "chrome", headless: false, args: ["--no-sandbox", ...gpuWindow] }));
let page, errors;
const run = command => page.evaluate(async command => {
  const { output } = await own.openConsole({ pipes: true, argv: ["/bin/slop", "-c", command] });
  const reader = output.getReader(), decoder = new TextDecoder();
  let text = "";
  for (let part; !(part = await reader.read()).done;) text += decoder.decode(part.value, { stream: true });
  return text;
}, command);
const said = () => run("cat /tmp/creature.log");
const until = async (what, holds) => {
  for (const end = Date.now() + 120_000; !await holds(); await delay(500)) if (Date.now() > end) throw new Error(`${what} did not come`);
};
const says = word => until(word, async () => new RegExp(`^${word} `, "m").test(await said()));
const shot = async what => { if (process.env.SHOTS) await page.screenshot({ path: `${process.env.SHOTS}/${name}-${what}.png` }); };
const list = () => page.evaluate(() => location.hash.slice(1));
// A visitor of its own each time, so that a link is somebody else's.
async function visit(hash, tap, device = { viewport: { width: W, height: H } }) {
  page = await (await browser.newContext(device)).newPage();
  errors = [];
  page.on("pageerror", error => errors.push(error.message));
  await page.goto(address + hash);
  await tap?.();
  await page.waitForSelector("#cover.gone", { state: "attached", timeout: 120_000 });
}
async function leave(what) {
  await shot(what);
  assert.deepEqual(errors, [], what);
  assert.doesNotMatch(await said(), /SCRIPT ERROR/, what);
  await page.context().close();
}

try {
  await visit("");
  await says("STANDS");
  if (!process.env.CREATURE_AT) assert.match(await run("amy installed"), /creature-church/);
  assert.equal(await list(), "");
  await page.mouse.move(W * 0.42, H * 0.28);
  await page.mouse.down();
  await delay(200);
  await page.mouse.move(W * 0.47, H * 0.03, { steps: 30 });
  await page.mouse.up();
  await until("the pull in the address", async () => (await list()).length > 10);
  assert.ok(await page.isVisible("#copy"));
  await shot("pulled");
  await page.mouse.click(...button(4));
  await says("STEP");
  const link = await list();
  await leave("walks");

  await visit(`#${link}`);
  await says("STEP");
  assert.equal(await list(), link);
  assert.ok(await page.isVisible("#copy"));
  await leave("shared");

  await visit("#AAAAnotacreature");
  await until("the empty address", async () => await list() === "");
  assert.ok(!await page.isVisible("#copy"));
  await says("STANDS");
  await leave("wrong");
  if (name === "chromium") {
    const fetched = [];
    await visit("", async () => {
      page.on("request", request => fetched.push(request.url()));
      await page.reload();
      await page.waitForSelector("#start:not([hidden])");
      await delay(3000);
      assert.deepEqual(fetched.filter(url => /-system[-.]snapshot|\/packs\/|\/dolly\.(wasm|data)|\.pck/.test(url)), [], "fetched before the tap");
      await page.tap("#start");
    }, { ...devices["Pixel 7"], viewport: { width: 390, height: 844 } });
    await says("STANDS");
    await leave("phone");
  }
  console.log(`The creature: ${name} passed`);
} catch (error) {
  await shot("failed");
  console.log(await run("tail -n 40 /tmp/creature.log /tmp/church.log").catch(() => ""));
  throw error;
} finally {
  await browser.close();
}
process.exit(0);
