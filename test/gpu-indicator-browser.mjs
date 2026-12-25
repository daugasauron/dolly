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
// page has one word, for three seconds at each program's opening it, and no touch ends in it. The sentence for a
// software adapter, or none, stays longer, and a tap puts it away for good. Ctrl+Shift+F shows each with its details.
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
      await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
      const submit = command => page.evaluate(command => __dolly.submit(command), command);
      assert.equal(await submit(program), 0);
      assert.equal(await submit("cc /tmp/open.c -ldolly-gpu -o /tmp/open"), 0, await page.evaluate(() => __dolly.visibleTerminalText()));
      // The provider reports the adapter of the device it opens, or why it has none.
      const opens = workerAdapter && !unavailable;
      assert.equal(await submit("/tmp/open"), opens ? 0 : 1);
      assert.deepEqual(await indicator(), opens ? { gpu: state, link: null } : { gpu: "unavailable", link: enableSteps });
      if (opens) assert.equal(await page.evaluate(() => __dolly.gpu.isFallbackAdapter), state === "software");
      const note = page.locator("#gpu-status"), said = () => note.evaluate(element => element.innerText.trim());
      // What it says, whether it lies in the upper third, how wide it is, and whether a press on its first letter would end in it.
      await note.evaluate(element => { globalThis.lies = () => {
        const { bottom, width } = element.getBoundingClientRect(), letter = document.createRange();
        letter.setStart([...element.childNodes].find(node => node.nodeType === Node.TEXT_NODE), 0);
        const { x, y, height } = letter.getClientRects()[0];
        return { text: element.innerText, top: bottom < innerHeight / 3, width, takes: document.elementFromPoint(x + 3, y + height / 2)?.closest("#gpu-status") !== null };
      }; });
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
        assert.equal(await note.isVisible(), true);
        const sentence = await said();
        const { top, takes } = await page.evaluate(() => lies());
        assert.ok(top && !takes, `the sentence is in the way: ${JSON.stringify({ top, takes })}`);
        await page.waitForTimeout(4000);
        assert.equal(await note.isVisible(), true, "the sentence went within four seconds");
        const button = note.getByRole("button"), { width, height } = await button.boundingBox();
        assert.ok(width >= 44 && height >= 44, `a finger's button: ${width}x${height}`);
        await button.tap();
        assert.equal(await note.isVisible(), false, "a tap did not put the sentence away");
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
