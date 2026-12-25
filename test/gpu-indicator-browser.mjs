import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { chromium, firefox } from "playwright-core";
import { composed } from "./browser.mjs";
import { gpuAdapterMocks, startBrowserServer } from "./browser-server.mjs";

// The page names the adapter gpu@0 programs get, or why they have none.
//   chromium  headless Chrome as the core tests run it (SwiftShader): software;
//             the GPU Worker's adapter mocked away (no browser setup gives the
//             page an adapter and a Worker none): unavailable once a program opens;
//             Chrome without WebGPU flags: unavailable, said once a program opens;
//             its software adapter named as a card's (gpu-card.mjs): hardware
//   firefox   Firefox as it ships, without navigator.gpu: the same
//   hardware  Chrome with Vulkan WebGPU, needs a display and a GPU: hardware
// Unavailable, the image boots without a word of it, a program's OPEN fails, and the note says why. For a card the
// page has one word, for three seconds at each program's opening it. The sentence for a software adapter, or none,
// stays longer, and a tap anywhere puts it away for good. No tap ends in either: a program's button lies below.
// Ctrl+Shift+F shows each with its details.
const names = process.argv.slice(2);
if (!names.length) names.push("chromium", "firefox");
assert.ok(names.every(name => ["chromium", "firefox", "hardware"].includes(name)),
  "usage: node test/gpu-indicator-browser.mjs [chromium|firefox|hardware ...]");
const chrome = (headless, args) => () => chromium.launch({ channel: "chrome", headless, args: ["--no-sandbox", ...args] });
const cases = {
  chromium: [
    ["software", chrome(true, ["--disable-gpu", "--enable-unsafe-webgpu"])],
    ["software", chrome(true, ["--disable-gpu", "--enable-unsafe-webgpu"]), { workerAdapter: false }],
    ["unavailable", chrome(true, [])],
    ["hardware", chrome(true, ["--disable-gpu", "--enable-unsafe-webgpu"]), { card: true }],
  ],
  firefox: [["unavailable", () => firefox.launch({ headless: true, firefoxUserPrefs: { "dom.webgpu.enabled": false } })]],
  hardware: [["hardware", chrome(false, ["--ozone-platform=x11", "--enable-unsafe-webgpu",
    "--enable-features=Vulkan", "--use-angle=vulkan"])]],
};
const program = "printf '%s\\n' '#include <dolly/gpu.h>' " +
  "'int main(void) { static dolly_gpu g; return dolly_gpu_open(&g, 0, 0) < 0; }' > /tmp/open.c";
const sourceOverrides = new Map(), noAdapter = await gpuAdapterMocks("gpu-no-adapter.mjs"), namedCard = await gpuAdapterMocks("gpu-card.mjs");
const server = await startBrowserServer(new URL("..", import.meta.url).pathname, "system", { sourceOverrides });
// system with gpu@0 and its client: an image that declares the module.
const image = await composed(["gpu"], ["libdolly-gpu"], { base: "system" });
try {
  for (const [state, launch, { workerAdapter = true, card = false } = {}] of names.flatMap(name => cases[name])) {
    sourceOverrides.clear();
    if (!workerAdapter) sourceOverrides.set(...noAdapter);
    if (card) sourceOverrides.set(...namedCard);
    const browser = await launch(), deadline = setTimeout(() => void browser.close(), 180_000);
    try {
      const page = await browser.newPage({ viewport: { width: 390, height: 844 }, hasTouch: true });
      if (card) await page.addInitScript({ content: await readFile(new URL("./fixtures/gpu-card.mjs", import.meta.url), "utf8") });
      await image.setup(page);
      await page.goto(server.origin + image.path);
      await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 120_000 });
      const indicator = () => page.evaluate(() => {
        const element = document.querySelector("#gpu-status");
        return { gpu: element?.dataset.gpu, link: element?.querySelector("a")?.href ?? null };
      });
      const enableSteps = `${server.origin}/docs/gpu.md#enabling-webgpu`;
      const label = `${browser.version()} ${state}${workerAdapter ? "" : " without a Worker adapter"}`;
      assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready",
        await page.locator("#bootstrap-log").textContent());
      const unavailable = state === "unavailable";
      // The start does not wait for the adapter's name.
      if (!unavailable) await page.waitForFunction(() => document.querySelector("#gpu-status")?.dataset.gpu, null, { timeout: 30_000 });
      assert.deepEqual(await indicator(), { gpu: unavailable ? undefined : state, link: null });
      if (unavailable) assert.doesNotMatch(await page.locator("#session-status").textContent(), /GPU/);
      const note = page.locator("#gpu-status"), said = () => note.evaluate(element => element.innerText.trim());
      // What it says, whether it lies in the upper third, how wide it is, and whether a press on any part of it would end in it.
      await page.evaluate(() => { globalThis.lies = () => {
        const element = document.querySelector("#gpu-status"), { left, top, bottom, width, height } = element.getBoundingClientRect(), takes = [];
        for (let x = 1; x < width; x += 4) for (let y = 1; y < height; y += 4) {
          if (document.elementFromPoint(left + x, top + y)?.closest("#gpu-status")) takes.push([x, y]);
        }
        return { text: element.innerText, top: bottom < innerHeight / 3, width, takes: takes.length > 0 };
      }; });
      // Read as soon as it shows: it stays ten seconds, and a compile may take longer.
      const readAndPutAway = async () => {
        assert.equal(await note.isVisible(), true);
        const sentence = await said(), { top, takes } = await page.evaluate(() => lies());
        assert.ok(top && !takes, `the sentence is in the way: ${JSON.stringify({ top, takes })}`);
        await page.waitForTimeout(4000);
        assert.equal(await note.isVisible(), true, "the sentence went within four seconds");
        const { x, y, width, height } = await note.boundingBox();
        await page.evaluate(() => document.querySelector("#display").addEventListener("pointerdown", () => { globalThis.reached = true; }, { once: true }));
        await page.touchscreen.tap(x + width / 2, y + height / 2);
        assert.equal(await page.evaluate(() => globalThis.reached), true, "the tap did not reach the picture below the note");
        assert.equal(await note.isVisible(), false, "a tap did not put the sentence away");
        return sentence;
      };
      let sentence = state === "software" ? await readAndPutAway() : "";
      await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
      const submit = command => page.evaluate(command => __dolly.submit(command), command);
      assert.equal(await submit(program), 0);
      assert.equal(await submit("cc /tmp/open.c -ldolly-gpu -o /tmp/open"), 0, await page.evaluate(() => __dolly.visibleTerminalText()));
      // The provider reports the adapter of the device it opens, or why it has none.
      const opens = workerAdapter && !unavailable;
      assert.equal(await submit("/tmp/open"), opens ? 0 : 1);
      assert.deepEqual(await indicator(), opens ? { gpu: state, link: null } : { gpu: "unavailable", link: enableSteps });
      if (opens) assert.equal(await page.evaluate(() => __dolly.gpu.isFallbackAdapter), state === "software");
      if (opens && state === "hardware") {
        // Watched in the page: on a slow machine the command may return after the word has gone.
        await note.evaluate(async element => {
          const shown = () => element.checkVisibility({ visibilityProperty: true });
          const until = async wanted => { while (shown() !== wanted) await new Promise(requestAnimationFrame); };
          await until(false);
          globalThis.nextOpening = until(true).then(lies);
        });
        assert.equal(await submit("/tmp/open"), 0);
        const opening = await Promise.race([page.evaluate(() => nextOpening), page.waitForTimeout(5000)]);
        assert.ok(opening, "a program opened the card and the page did not say so");
        const adapter = await page.evaluate(() => __dolly.gpu.adapter);
        const { text, top, width, takes } = opening;
        assert.ok(!text.includes(adapter), "the adapter's name lies over the picture");
        assert.ok(top && width < 60 && !takes, `the word is in the way: ${JSON.stringify({ top, width, takes })}`);
        await note.waitFor({ state: "hidden", timeout: 5000 });
        await page.keyboard.press("Control+Shift+F");
        assert.ok((await said()).includes(adapter), "the chord did not show the adapter's name");
      } else {
        if (!opens) {
          // The chord the sentence names shows the link at once.
          await page.keyboard.press("Control+Shift+F");
          assert.equal(await note.getByRole("link").isVisible(), true, "the chord did not show the link");
          await page.keyboard.press("Control+Shift+F");
          assert.equal(await note.isVisible(), false, "the chord did not hide the note");
          assert.equal(await submit("/tmp/open"), 1);
          sentence = await readAndPutAway();
        }
        assert.equal(await submit("/tmp/open"), opens ? 0 : 1);
        assert.equal(await note.isVisible(), false, "the next program brought it back");
        await page.keyboard.press("Control+Shift+F");
        assert.equal(await note.isVisible(), true, "the chord did not show it again");
        if (opens) assert.ok((await said()).length > sentence.length, "the chord did not show the adapter's name");
      }
      await page.keyboard.press("Control+Shift+F");
      assert.equal(await note.isVisible(), false, "the chord did not hide it");
      console.log(`gpu indicator: ${label} passed`);
    } finally { clearTimeout(deadline); await browser.close(); }
  }
} finally { await server.close(); }
