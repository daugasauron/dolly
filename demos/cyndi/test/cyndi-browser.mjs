// cyndi on the page (checks drawn as squares, window.mjs):
// - In a session of system and cyndi, as amy installs it, on a page that admits no PyPI: the
//   kernel over its pipes, with no window (kernel-check.py), pip refused among its checks; then
//   `cyndi FILE`, whose Stop ends the cells sent, also while Python starts, whose variable lives through an interrupt of a computing cell, whose pip line
//   installs a wheel of a fixture index that imports with no restart and joins the file's PEP 723
//   block, whose upload a cell reads, whose figure saves as a PNG the browser downloads, whose
//   editor takes keys typed as fast as they come, whose vim keys type and change a cell, and
//   whose download offers the file.
// - cyndi-sales, its own page: it opens with the figure of the run its image was built with; cleared,
//   run all draws the monthly revenue again; the
//   wheel scrolls the transcript, over its tables too, which stay still once it stops, and a table
//   turns a page; the pip line installs SciPy, amy's package, which imports in the same session; after
//   a save and a reload, run all imports it again; opened anew, two Stops while Python starts leave it alive.
// The console and Pi in it: cyndi-console-browser.mjs.
// Usage: [DOLLY_BROWSER=firefox] node demos/cyndi/test/cyndi-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { acceptDownload, answerable, delay, demoTest, framePoint, installProbe, shellQuote } from "../../browser.mjs";
import { block, blue, chord, click, code, filesButton, firstLine, green, install, lineHeight, red, seen, shows, square, toolbar, type, until } from "./window.mjs";

// The first of the colours the kernel gives Matplotlib.
const firstColour = [0xbe, 0x99, 0x1a];
// Where the window's other controls are, in its pixels.
// The files panel's upload button, and the first file it lists under its filter.
const uploadButton = [890, 120], firstFile = [900, 232];
// The first table's next-page arrow, the transcript scrolled to its top, in cyndi-sales.
const nextPage = [698, 462];

// A file written forty lines a command: the terminal submits each line apart.
async function put(run, path, text) {
  const lines = text.replace(/\n$/, "").split("\n");
  await run(`: > ${path}`);
  for (let start = 0; start < lines.length; start += 40) {
    await run(`printf '%s\\n' ${lines.slice(start, start + 40).map(shellQuote).join(" ")} >> ${path}`);
  }
}

// Pixels of the frame as one number: its rows from top to bottom, from the fraction left across.
const digest = (page, top, bottom, left) => page.evaluate(async ([top, bottom, left]) => {
  const { width, height, data } = await __dolly.frame();
  let value = 0;
  for (let y = top; y < Math.min(bottom, height); y++) {
    for (let x = Math.floor(width * left); x < width; x++) value = (value * 31 + data[(y * width + x) * 4] + 7 * data[(y * width + x) * 4 + 1]) >>> 0;
  }
  return value;
}, [top, bottom, left]);
const transcript = page => digest(page, 0, Infinity, 0.5);
const toolbarRows = page => digest(page, 0, 40, 0);

const cells = `x = 41
# %%
while True: pass
# %%
import matplotlib.pyplot as plt
plt.figure(figsize=(1, 1)).add_axes((0, 0, 1, 1), facecolor="#ff0000")
plt.show()
while True: pass
# %%
${square("x == 41")}
# %%
import cyndiwheel
${square(`cyndiwheel.VALUE == 7 and "cyndiwheel" in ${block}`)}
# %%
import pandas as pd
${square("pd.read_csv('counts.csv')['n'].sum() == 6")}
`;
const wheel = `import zipfile
with zipfile.ZipFile("/tmp/wheels/cyndiwheel-1.0-py3-none-any.whl", "w") as archive:
    archive.writestr("cyndiwheel/__init__.py", "VALUE = 7\\n")
    for name, text in (("METADATA", "Metadata-Version: 2.1\\nName: cyndiwheel\\nVersion: 1.0\\n"),
                       ("WHEEL", "Wheel-Version: 1.0\\nGenerator: check\\nRoot-Is-Purelib: true\\nTag: py3-none-any\\n"), ("RECORD", "")):
        archive.writestr(f"cyndiwheel-1.0.dist-info/{name}", text)`;

await demoTest("cyndi in a session", { image: "cyndi", browser: process.env.DOLLY_BROWSER, timeout: 1_500_000 }, async ({ open }) => {
  // A policy that admits no PyPI, which the kernel's check sees pip refused.
  const { page, run, start } = await open({ ...await installProbe("cyndi"),
    policy: { rules: [{ origin: "https://example.invalid", pathPrefix: "/", methods: ["GET"] }] } });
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
  // From the first line, each Shift+Enter runs a cell and goes to the next. Stopped at once,
  // most often while Python still starts: x and the loop that waits behind it. Stopped again a second
  // later, when a cell that runs would get a signal: Python, not up yet, must live.
  await click(page, code, firstLine);
  await page.keyboard.press("Shift+Enter");
  await page.keyboard.press("Shift+Enter");
  await chord(page, ".");
  await delay(700);
  await chord(page, ".");
  // x, then the second loop, stopped once its red square says that it runs, then x's square.
  await click(page, code, firstLine);
  await page.keyboard.press("Shift+Enter");
  await click(page, code, firstLine + 4 * lineHeight);
  await page.keyboard.press("Shift+Enter");
  await shows(page, red, "the second loop: the first was stopped");
  await chord(page, ".");
  await page.keyboard.press("Shift+Enter");
  const kept = await shows(page, green, "x kept through the interrupt");
  assert.equal((await seen(page, blue)).count, 0);

  // The square saved as a PNG, which the browser downloads: its button is under it.
  const download = await acceptDownload(page, () => click(page, kept.left + 14, kept.bottom + 18));
  const png = (await readFile(await download.path())).toString("base64");
  assert.deepEqual(await page.evaluate(async png => {
    const image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
    context.drawImage(image, 0, 0);
    // Beside the grid's lines, which cross in the middle.
    return [image.width, image.height, ...context.getImageData(30, 30, 1, 1).data.slice(0, 3)];
  }, png), [100, 100, 0, 255, 0]);

  // The pip line: a wheel of a fixture index, then its cell, which awaits the install.
  await chord(page, "l");
  // The cursor stays in the fifth cell, which Ctrl+Enter runs wherever the keys go.
  await install(page, "--no-index --find-links /tmp/wheels cyndiwheel");
  await until(page, "cyndiwheel, imported and in the file's block");

  // An upload, which keeps its name beside the file, which the next cell reads.
  await chord(page, "l");
  await click(page, filesButton, toolbar);
  await delay(500);
  await click(page, ...uploadButton);
  const picker = page.locator("#file-upload[open]");
  await picker.waitFor({ timeout: 60_000 });
  await answerable(page);
  const [chooser] = await Promise.all([page.waitForEvent("filechooser"), picker.locator("input").click()]);
  await chooser.setFiles({ name: "counts.csv", mimeType: "text/csv", buffer: Buffer.from("n\n1\n2\n3\n") });
  await click(page, code, firstLine);
  await chord(page, "End");
  await until(page, "the upload, read");

  // Typed in bursts: the text exactly (a key's release taken before its press held it down, and
  // it repeated).
  await chord(page, "l");
  const phrase = "the quick brown fox jumps over 13 lazy dogs";
  await type(page, `\n# %%\ntyped = "${phrase}"\n${square(`typed == "${phrase}" and open(__file__).read().count("${phrase}") == 3`)}\n`);
  await until(page, "the text typed fast, exactly");

  // Vim's keys: a cell typed in insert mode and changed in normal mode (cw, dw, x and its
  // repeat; two copies of its line after yy, p, p, u, u and Ctrl-R) and visual mode, saved
  // with :w.
  await chord(page, "l");
  await click(page, code, firstLine);
  // By the leader: v.
  await page.keyboard.type("`v");
  await page.keyboard.type("Go# %%");
  await page.keyboard.press("Escape");
  await page.keyboard.type('ov = "one two three"  #xx');
  await page.keyboard.press("Escape");
  await page.keyboard.type("0wwwcw1");
  await page.keyboard.press("Escape");
  await page.keyboard.type("wdw$x.yyppuu");
  await chord(page, "r");
  // Visual mode: v, e, e and c change two words; V and > indent a line, V, y and p put a copy.
  await type(page, 'ow = "alpha beta gamma"');
  await page.keyboard.press("Escape");
  await page.keyboard.type("0wwwveecdelta");
  await page.keyboard.press("Escape");
  for (const line of ["u = [", "1,", "]"]) {
    await page.keyboard.type(`o${line}`);
    await page.keyboard.press("Escape");
  }
  await page.keyboard.type("kV>Vypj");
  const lines = "open(__file__).read().splitlines()";
  await type(page, `o${square(`v == "1 three" and ${lines}.count('v = "1 three"  #') == 2 and \
w == "delta gamma" and u == [1, 1] and ${lines}.count("    1,") == 2`)}`);
  await page.keyboard.press("Escape");
  await page.keyboard.type(":w");
  await page.keyboard.press("Enter");
  await until(page, "a cell vim's keys typed and changed");

  // download: the file itself, picked from the files of HOME and its folder, as saved.
  await click(page, filesButton, toolbar);
  await delay(1000);
  await page.keyboard.type("check.py");
  await delay(1000);
  const file = await acceptDownload(page, () => click(page, ...firstFile));
  assert.ok((await readFile(await file.path(), "utf8")).includes('v = "1 three"  #'));
});

await demoTest("cyndi-sales", { image: "cyndi-sales", browser: process.env.DOLLY_BROWSER, timeout: 1_500_000 }, async ({ server, open }) => {
  const { page } = await open({ prompt: null });
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
  await delay(3000);
  await shows(page, firstColour, "the last run's figure", { least: 300 });
  await click(page, code, firstLine);
  await chord(page, "l");
  assert.equal((await seen(page, firstColour)).count, 0);
  await chord(page, "Shift+Enter");
  await shows(page, firstColour, "the monthly revenue", { least: 300 });

  // The page fits its window, and the wheel over the toolbar leaves cyndi's window where it is
  // (it scrolled a few pixels: its rows were a little taller than the window).
  assert.ok(await page.evaluate(() => document.scrollingElement.scrollHeight <= innerHeight &&
    document.scrollingElement.scrollWidth <= innerWidth), "the page scrolls");
  // Over the title, which no hover changes.
  await page.mouse.move(...await framePoint(page, 20, toolbar));
  await delay(1000);
  const bar = await toolbarRows(page);
  for (let step = 0; step < 5; step++) { await page.mouse.wheel(0, 300); await delay(80); }
  await delay(1500);
  assert.equal(await toolbarRows(page), bar, "the wheel moved cyndi's window");

  // The wheel over a table moves the transcript, and a still transcript is the same frame after
  // frame: a table's text flickered as it asked for rows it had, over and over.
  await delay(3000);
  const end = await transcript(page);
  await page.mouse.move(...await framePoint(page, 950, 300));
  for (let step = 0; step < 12; step++) { await page.mouse.wheel(0, -100); await delay(50); }
  await delay(1500);
  const still = [];
  for (let frame = 0; frame < 6; frame++) { still.push(await transcript(page)); await delay(150); }
  assert.notEqual(still[0], end, "the wheel did not move the transcript");
  assert.equal(new Set(still).size, 1, "a still transcript changed from frame to frame");
  // At the top, the first table's next page (its arrow beside "rows 1-12 of 6000"): its rows
  // change, then hold still.
  for (let step = 0; step < 40; step++) { await page.mouse.wheel(0, -200); await delay(30); }
  await delay(1500);
  const first = await transcript(page);
  await click(page, nextPage[0], nextPage[1]);
  await delay(1500);
  const turned = [await transcript(page), await transcript(page)];
  assert.ok(turned[0] !== first && turned[0] === turned[1], "the table's next page did not show, or flickered");
  // Back at the end, which the transcript follows again.
  for (let step = 0; step < 40; step++) { await page.mouse.wheel(0, 200); await delay(30); }

  // SciPy by the pip line: amy's package, which pip then finds installed; then a cell of its own at
  // the file's end.
  await install(page, "scipy");
  await click(page, code, firstLine);
  await chord(page, "End");
  await type(page, `\n# %%\nimport scipy.linalg, scipy.optimize, scipy.stats\n${square(
    `__import__("numpy").allclose(scipy.linalg.solve([[3, 1], [1, 2]], [9, 8]), [2, 3]) and \
abs(scipy.optimize.brentq(lambda x: x * x - 2, 0, 2) - 2 ** 0.5) < 1e-9 and scipy.stats.norm.cdf(0) == 0.5 and \
"scipy" in ${block}`)}\n`);
  await until(page, "SciPy from amy: a solve, a root, a distribution");

  // Saved and reloaded: files and packages are there, the kernel's variables are not.
  const name = "cyndi";
  assert.equal(await page.evaluate(name => __dolly.saveSession(name), name), name);
  await page.goto(`${server.origin}/session/?name=${name}`);
  await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 180_000 });
  await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
  await delay(3000);
  assert.equal((await seen(page, green)).count, 0);
  await click(page, code, firstLine);
  await chord(page, "Shift+Enter");
  await shows(page, green, "SciPy imported after the reload", { timeout: 300_000 });

  // Opened anew with its last run, a cell stopped twice, more than a second apart, while Python starts: Python lives.
  // One that ended and was started again has a later number, so its figure, as wide as that number is above cyndi's,
  // is wider than the one of a Python nobody stopped.
  const widths = [];
  for (const stops of [2, 0]) {
    await page.goto(`${server.origin}/cyndi-sales/`);
    await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 180_000 });
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await click(page, code, firstLine);
    await page.keyboard.press("Shift+Enter");
    for (let stop = 0; stop < stops; stop++) {
      if (stop) await delay(1100);
      await chord(page, ".");
    }
    await click(page, code, firstLine);
    await chord(page, "End");
    await type(page, `\n# %%\nimport os\nimport matplotlib.pyplot as plt
plt.figure(figsize=((os.getpid() - os.getppid()) / 4, 1)).add_axes((0, 0, 1, 1), facecolor="#00ff00")\n`);
    await chord(page, "Enter");
    const figure = await shows(page, green, "Python's number", { least: 1000 });
    widths.push(figure.right - figure.left);
  }
  assert.equal(widths[0], widths[1], "two Stops while Python started ended it");
});
