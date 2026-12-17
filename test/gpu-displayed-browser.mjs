// A program presenting gpu@0 frames while its page does not display the canvas (display:none,
// visibility:hidden, opacity:0, a box of no size, as an embedding may hide Dolly's element): no frame goes to the
// canvas, as Firefox's parent process keeps every frame presented to a canvas its compositor does
// not show (300 MB a second, 16 December 2026), and the program's frames go on. Displayed again,
// the canvas is presented frames again.
// Usage: node test/gpu-displayed-browser.mjs [chromium|firefox], with DISPLAY naming a display with
// a hardware adapter.
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, routeAttributes, workbench } from "./browser.mjs";
import { startBrowserServer } from "./browser-server.mjs";

const firefox = process.argv[2] === "firefox";
const server = await startBrowserServer(new URL("..", import.meta.url).pathname, "system",
  { fixtures: { "gpu-present.c": "test/fixtures/gpu-present.c" } });
const browser = firefox ? await launchInstalledFirefox() : await chromium.launch({ channel: "chrome", headless: false,
  args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
const deadline = setTimeout(() => void browser.close(), 300_000);
try {
  const page = await browser.newPage();
  await routeAttributes(page, { policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  const image = await workbench(["gpu"], ["libdolly-gpu"]);
  await image.setup(page);
  await page.goto(server.origin + image.path);
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
  assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
  const submit = command => page.evaluate(text => __dolly.submit(text), command);
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/gpu-present.c -o /tmp/gpu-present.c && ` +
    "cc -O2 /tmp/gpu-present.c -ldolly-gpu -o /tmp/gpu-present"), 0);
  await page.evaluate(() => { void __dolly.submit("/tmp/gpu-present"); });
  const stats = () => page.evaluate(() => __dolly.gpu.stats ?? {});
  await page.waitForFunction(() => __dolly.gpu.stats?.presents > 30, null, { timeout: 60_000 });
  // Each way of hiding: the style given to the canvas, or to its box.
  const hidings = [["canvas", { display: "none" }], ["canvas", { visibility: "hidden" }], ["canvas", { opacity: "0" }],
    ["box", { width: "0px", height: "0px" }]];
  const restyle = ([which, style], hidden) => page.evaluate(([which, style, hidden]) => {
    const canvas = document.querySelector("#gpu-display");
    for (const [property, value] of Object.entries(style)) (which === "box" ? canvas.parentElement : canvas).style[property] = hidden ? value : "";
  }, [which, style, hidden]);
  for (const hiding of hidings) {
    await restyle(hiding, true);
    // 30 frames in a row with no present: the Worker has stopped presenting to the hidden canvas.
    await page.waitForFunction(() => {
      const { frames, presents } = __dolly.gpu.stats;
      if (presents !== globalThis.lastPresents) Object.assign(globalThis, { lastPresents: presents, framesThen: frames });
      return frames - globalThis.framesThen >= 30;
    }, null, { timeout: 20_000 }).catch(async () => assert.fail(`${JSON.stringify(hiding)}: presents went on: ${JSON.stringify(await stats())}`));
    const hidden = await stats();
    await restyle(hiding, false);
    await page.waitForFunction(presents => __dolly.gpu.stats.presents > presents + 30, hidden.presents, { timeout: 20_000 });
  }
  console.log(`gpu displayed: ${firefox ? "firefox" : "chromium"}: no present while hidden by display, visibility, opacity or size, ` +
    `${JSON.stringify(await stats())}`);
} finally {
  clearTimeout(deadline);
  await browser.close();
  await server.close();
}
