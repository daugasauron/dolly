// cyndi in Chrome and Firefox. The transcript is pixels, so each check is a figure a cell draws: a
// square, green when the check holds and blue when it does not, awaited where it was absent.
// - In a session of system and cyndi, as amy installs it: the kernel over its pipes, with no
//   window (kernel-check.py); then `cyndi FILE`, whose variable lives through an interrupt of a
//   computing cell, whose pip line installs a wheel of a fixture index that imports with no
//   restart and joins the file's PEP 723 block, whose upload a cell reads, and whose figure saves
//   as a PNG the browser downloads.
// - cyndi-sales, its own page: run all draws the monthly revenue in Matplotlib's first colour; pip
//   installs humanize from PyPI, which imports in the same session; after a save and a reload, run
//   all imports it again.
// Usage: [DOLLY_BROWSER=firefox] node demos/cyndi/test/cyndi-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { acceptDownload, delay, demoTest, framePoint, installProbe, shellQuote, waitForDisplay } from "../../browser.mjs";

const green = [0, 255, 0], blue = [0, 0, 255], firstColour = [0x1f, 0x77, 0xb4];
// Where the window's controls are, in its pixels (the toolbar's row, the editor's first line).
const toolbar = 19, firstLine = 55, uploadButton = 549, pipLine = 1000;

// A file written forty lines a command: the terminal submits each line apart.
async function put(run, path, text) {
  const lines = text.replace(/\n$/, "").split("\n");
  await run(`: > ${path}`);
  for (let start = 0; start < lines.length; start += 40) {
    await run(`printf '%s\\n' ${lines.slice(start, start + 40).map(shellQuote).join(" ")} >> ${path}`);
  }
}

// The box of the transcript's pixels (its right half) within 40 of colour: { count, left, top, right, bottom }.
function find(colour) {
  const { width, height } = displaySnapshot, data = displaySnapshot.getContext("2d").getImageData(0, 0, width, height).data;
  const box = { count: 0, left: width, top: height, right: 0, bottom: 0 };
  for (let y = 0; y < height; y++) {
    for (let x = width >> 1; x < width; x++) {
      const at = (y * width + x) * 4;
      if (Math.abs(data[at] - colour[0]) + Math.abs(data[at + 1] - colour[1]) + Math.abs(data[at + 2] - colour[2]) >= 40) continue;
      Object.assign(box, { count: box.count + 1, left: Math.min(box.left, x), top: Math.min(box.top, y),
        right: Math.max(box.right, x), bottom: Math.max(box.bottom, y) });
    }
  }
  return box;
}
const seen = async (page, colour) => { await waitForDisplay(page, () => true); return page.evaluate(find, colour); };
async function shows(page, colour, what, timeout = 180_000) {
  for (const deadline = Date.now() + timeout; ;) {
    const box = await seen(page, colour);
    if (box.count > 2000) return box;
    if (Date.now() > deadline) throw new Error(`cyndi never showed ${what}`);
    await delay(500);
  }
}

// A cell drawing the check's square.
const square = check => `import matplotlib.pyplot as plt
plt.figure(figsize=(1, 1), facecolor="#00ff00" if ${check} else "#0000ff")`;
const cells = `x = 41
# %%
while True: pass
# %%
${square("x == 41")}
# %%
import cyndiwheel
${square(`cyndiwheel.VALUE == 7 and '"cyndiwheel"' in open(__file__).read()`)}
# %%
import pandas as pd
${square("pd.read_csv('uploaded.csv')['n'].sum() == 6")}
`;
const wheel = `import zipfile
with zipfile.ZipFile("/tmp/wheels/cyndiwheel-1.0-py3-none-any.whl", "w") as archive:
    archive.writestr("cyndiwheel/__init__.py", "VALUE = 7\\n")
    for name, text in (("METADATA", "Metadata-Version: 2.1\\nName: cyndiwheel\\nVersion: 1.0\\n"),
                       ("WHEEL", "Wheel-Version: 1.0\\nGenerator: check\\nRoot-Is-Purelib: true\\nTag: py3-none-any\\n"), ("RECORD", "")):
        archive.writestr(f"cyndiwheel-1.0.dist-info/{name}", text)`;

const click = async (page, x, y) => page.mouse.click(...await framePoint(page, x, y));
// Runs the cell under the cursor until it draws a green square: a package pip still installs
// fails its import.
async function until(page, what) {
  for (let tries = 0; tries < 30; tries++) {
    await page.keyboard.press("Control+Enter");
    try { return await shows(page, green, what, 10_000); } catch {}
  }
  throw new Error(`cyndi never showed ${what}`);
}

for (const browser of browsers) {
  await demoTest("cyndi in a session", { image: "cyndi", browser, timeout: 1_500_000 }, async ({ open }) => {
    const { page, run, start } = await open(await installProbe("cyndi"));
    await put(run, "/tmp/kernel-check.py", await readFile(new URL("kernel-check.py", import.meta.url), "utf8"));
    await run("python3 /tmp/kernel-check.py /usr/lib/cyndi/kernel.py");

    await run("mkdir -p /tmp/wheels /tmp/work");
    await put(run, "/tmp/wheel.py", wheel);
    await run("python3 /tmp/wheel.py");
    await put(run, "/tmp/work/check.py", cells);
    start("cyndi /tmp/work/check.py");
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);
    assert.equal((await seen(page, green)).count, 0);
    // From the first line, each Shift+Enter runs a cell and goes to the next: x, then the loop,
    // interrupted, then x's square.
    await click(page, 40, firstLine);
    await page.keyboard.press("Shift+Enter");
    await page.keyboard.press("Shift+Enter");
    await delay(3000);
    await page.keyboard.press("Control+.");
    await page.keyboard.press("Shift+Enter");
    const kept = await shows(page, green, "x kept through the interrupt");
    assert.equal((await seen(page, blue)).count, 0);

    // The square saved as a PNG, which the browser downloads: its button is under it.
    const download = await acceptDownload(page, () => click(page, kept.left + 30, kept.bottom + 14));
    const png = (await readFile(await download.path())).toString("base64");
    assert.deepEqual(await page.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      return [image.width, image.height, ...context.getImageData(50, 50, 1, 1).data.slice(0, 3)];
    }, png), [100, 100, 0, 255, 0]);

    // The pip line: a wheel of a fixture index, then its cell, which awaits the install.
    await page.keyboard.press("Control+l");
    // The cursor stays in the fourth cell, which Ctrl+Enter runs wherever the keys go.
    await click(page, pipLine, toolbar);
    await page.keyboard.type("--no-index --find-links /tmp/wheels cyndiwheel");
    await page.keyboard.press("Enter");
    await until(page, "cyndiwheel, imported and in the file's block");

    // An upload, saved under the name the popup takes, which the next cell reads.
    await page.keyboard.press("Control+l");
    await click(page, uploadButton, toolbar);
    await page.keyboard.press("Control+a");
    await page.keyboard.type("uploaded.csv");
    await page.keyboard.press("Enter");
    const picker = page.locator("#file-upload[open]");
    await picker.waitFor({ timeout: 60_000 });
    const [chooser] = await Promise.all([page.waitForEvent("filechooser"), picker.locator("input").click()]);
    await chooser.setFiles({ name: "counts.csv", mimeType: "text/csv", buffer: Buffer.from("n\n1\n2\n3\n") });
    await click(page, 40, firstLine);
    await page.keyboard.press("Control+End");
    await until(page, "the upload, read");
  });

  await demoTest("cyndi-sales", { image: "cyndi-sales", browser, timeout: 1_500_000 }, async ({ server, open }) => {
    const { page } = await open({ prompt: null });
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);
    assert.equal((await seen(page, firstColour)).count, 0);
    await click(page, 40, firstLine);
    await page.keyboard.press("Control+Shift+Enter");
    await shows(page, firstColour, "the monthly revenue");

    // From PyPI, then a cell of its own at the file's end.
    await click(page, pipLine, toolbar);
    await page.keyboard.type("humanize");
    await page.keyboard.press("Enter");
    await click(page, 40, firstLine);
    await page.keyboard.press("Control+End");
    await page.keyboard.type(`\n# %%\nimport humanize\n${square(`humanize.intcomma(1234567) == "1,234,567"`)}\n`);
    await until(page, "humanize from PyPI, imported");

    // Saved and reloaded: files and packages are there, the kernel's variables are not.
    const name = `cyndi-${browser}`;
    assert.equal(await page.evaluate(name => __dolly.saveSession(name), name), name);
    await page.goto(`${server.origin}/session/?name=${name}`);
    await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 180_000 });
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);
    assert.equal((await seen(page, green)).count, 0);
    await click(page, 40, firstLine);
    await page.keyboard.press("Control+Shift+Enter");
    await shows(page, green, "humanize imported after the reload");
  });
}
