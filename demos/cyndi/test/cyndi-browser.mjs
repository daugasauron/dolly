// cyndi in Chrome and Firefox. The transcript is pixels, so each check is a figure a cell draws: a
// square, green when the check holds and blue when it does not, awaited where it was absent.
// - In a session of system and cyndi, as amy installs it, on a page that admits no PyPI: the
//   kernel over its pipes, with no window (kernel-check.py), pip refused among its checks; then
//   `cyndi FILE`, whose variable lives through an interrupt of a computing cell, whose pip line
//   installs a wheel of a fixture index that imports with no restart and joins the file's PEP 723
//   block, whose upload a cell reads, whose figure saves as a PNG the browser downloads, whose
//   editor takes keys typed as fast as they come, whose vim keys type and change a cell, and
//   whose download offers the file.
// - cyndi-sales, its own page: run all draws the monthly revenue in Matplotlib's first colour; the
//   wheel scrolls the transcript, over its tables too, which stay still once it stops, and a table
//   turns a page; pip installs humanize from PyPI, which imports in the same session, and SciPy,
//   amy's package; after a save and a reload, run all imports them again.
// - The console, in a session of system, cyndi and Pi with Dolly's tools: the cyndi command gives
//   a pip block's header and :w's message; Pi, against a scripted model that has its cyndi skill,
//   adds a cell that draws a square and runs it with the command.
// Usage: [DOLLY_BROWSER=firefox] node demos/cyndi/test/cyndi-browser.mjs
import assert from "node:assert/strict";
import { mkdir, readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { acceptDownload, delay, demoTest, framePoint, installProbe, shellQuote, waitForDisplay } from "../../browser.mjs";

const evidence = new URL("../../../build/evidence/", import.meta.url).pathname;
const green = [0, 255, 0], blue = [0, 0, 255], firstColour = [0x1f, 0x77, 0xb4];
// Where the window's controls are, in its pixels (the toolbar's row, the editor's first line).
const toolbar = 19, firstLine = 55, uploadButton = 549, downloadButton = 611, vimButton = 674, consoleButton = 733, pipLine = 1000;
// A point in the console, under the transcript.
const inConsole = [950, 600];
// The first file download lists, under its filter.
const firstFile = [671, 86];
// The first table's next-page arrow, the transcript scrolled to its top, in cyndi-sales.
const nextPage = [857, 103];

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
const seen = async (page, colour) => { await waitForDisplay(page, () => true); return page.evaluate(find, colour); };
// Awaits more pixels of colour than least: by default a square's, 100 by 100 less its ticks.
async function shows(page, colour, what, { least = 8000, timeout = 180_000 } = {}) {
  for (const deadline = Date.now() + timeout; ;) {
    const box = await seen(page, colour);
    if (box.count > least) return box;
    if (Date.now() > deadline) {
      await mkdir(evidence, { recursive: true });
      const shot = `${evidence}cyndi-failed-${page.context().browser().browserType().name()}.png`;
      await page.screenshot({ path: shot });
      throw new Error(`cyndi never showed ${what} (${shot}, ${box.count} pixels)`);
    }
    await delay(500);
  }
}

// The file's PEP 723 block, as the cell reads it: the text between its first two "# ///".
const block = 'open(__file__).read().split("# ///")[1]';
// A cell drawing the check's square: axes that fill a figure, which shows (one with no axes would not).
const square = check => `import matplotlib.pyplot as plt
plt.figure(figsize=(1, 1)).add_axes((0, 0, 1, 1), facecolor="#00ff00" if ${check} else "#0000ff")`;
const cells = `x = 41
# %%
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

// A model for Pi that asks for one command, then answers: Pi's shell tool adds a cell that draws
// a square and runs it with the cyndi command. What each request held is kept.
const piCommand = `n=$(printf '%s\\n' '# %% From Pi' 'import matplotlib.pyplot as plt' ` +
  `'plt.figure(figsize=(1, 1)).add_axes((0, 0, 1, 1), facecolor="#00ff00")' | cyndi add) && cyndi run "$n"`;
const requests = [];
const provider = createServer(async (request, response) => {
  const cors = { "access-control-allow-origin": request.headers.origin ?? "*", "access-control-allow-headers": "*",
    "access-control-allow-methods": "POST, OPTIONS" };
  if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString());
  const text = ({ content }) => typeof content === "string" ? content : (content ?? []).map(part => part.text ?? "").join("");
  const results = messages.filter(({ role }) => role === "tool").map(text);
  requests.push({ system: text(messages[0]), results });
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "chatcmpl-scripted", object: "chat.completion.chunk",
    created: 0, model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { ...cors, "content-type": "text/event-stream; charset=utf-8" }).end((results.length
    ? chunk({ role: "assistant", content: "The cell drew its square." }) + chunk({}, "stop")
    : chunk({ role: "assistant", tool_calls: [{ index: 0, id: "call_0", type: "function",
        function: { name: "bash", arguments: JSON.stringify({ command: piCommand }) } }] }) + chunk({}, "tool_calls")) + "data: [DONE]\n\n");
});
await new Promise(resolve => provider.listen(0, "127.0.0.1", resolve));
const llm = `http://127.0.0.1:${provider.address().port}`;
const models = JSON.stringify({ providers: { scripted: { baseUrl: `${llm}/v1`, api: "openai-completions", apiKey: "scripted",
  models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text"], contextWindow: 32_000, maxTokens: 4_096,
    cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } });

// A click as a hand makes it: ImGui takes a field's first click only after the pointer is over it.
async function click(page, x, y) {
  await page.mouse.move(...await framePoint(page, x, y));
  await delay(200);
  await page.mouse.down();
  await delay(100);
  await page.mouse.up();
}
// A click and the keys after it in one burst: the keys go where the click sends them (cyndi
// routed them before ImGui took the click, to where they went before it).
async function clickAndType(page, x, y, text) {
  const point = await framePoint(page, x, y);
  await page.mouse.move(...point);
  await page.mouse.down();
  await page.mouse.up();
  await page.keyboard.type(text);
}
// A control chord, which reaches the program by way of the runtime (it decides whether the chord
// is the terminal's interrupt key): keys typed at once after it may come first.
async function chord(page, keys) {
  await page.keyboard.press(`Control+${keys}`);
  await delay(500);
}

// Code typed in bursts of twenty keys, each as fast as keys come (a key's press and release in one
// batch of events), the program idle between them: a longer burst overflows the page's input ring
// (256 records) before the program's next frame reads it, and the rest is dropped.
async function type(page, text) {
  for (let start = 0; start < text.length; start += 20) {
    await page.keyboard.type(text.slice(start, start + 20));
    await delay(300);
  }
}

// Runs the cell under the cursor until it draws a green square: a package pip still installs
// fails its import.
async function until(page, what) {
  for (let tries = 0; tries < 30; tries++) {
    await chord(page, "Enter");
    try { return await shows(page, green, what, { timeout: 10_000 }); } catch {}
  }
  throw new Error(`cyndi never showed ${what}`);
}

for (const browser of browsers) {
  await demoTest("cyndi in a session", { image: "cyndi", browser, timeout: 1_500_000 }, async ({ open }) => {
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
    // From the first line, each Shift+Enter runs a cell and goes to the next: x, then the loop,
    // interrupted, then x's square.
    await click(page, 40, firstLine);
    await page.keyboard.press("Shift+Enter");
    await page.keyboard.press("Shift+Enter");
    await delay(3000);
    await chord(page, ".");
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
    await chord(page, "l");
    // The cursor stays in the fourth cell, which Ctrl+Enter runs wherever the keys go.
    await click(page, pipLine, toolbar);
    await page.keyboard.type("--no-index --find-links /tmp/wheels cyndiwheel");
    await page.keyboard.press("Enter");
    await until(page, "cyndiwheel, imported and in the file's block");

    // An upload, which keeps its name beside the file, which the next cell reads.
    await chord(page, "l");
    await click(page, uploadButton, toolbar);
    const picker = page.locator("#file-upload[open]");
    await picker.waitFor({ timeout: 60_000 });
    const [chooser] = await Promise.all([page.waitForEvent("filechooser"), picker.locator("input").click()]);
    await chooser.setFiles({ name: "counts.csv", mimeType: "text/csv", buffer: Buffer.from("n\n1\n2\n3\n") });
    await click(page, 40, firstLine);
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
    await click(page, vimButton, toolbar);
    await click(page, 40, firstLine);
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
    await click(page, downloadButton, toolbar);
    await delay(1000);
    await page.keyboard.type("check.py");
    await delay(1000);
    const file = await acceptDownload(page, () => click(page, ...firstFile));
    assert.ok((await readFile(await file.path(), "utf8")).includes('v = "1 three"  #'));
  });

  await demoTest("cyndi-sales", { image: "cyndi-sales", browser, timeout: 1_500_000 }, async ({ server, open }) => {
    const { page } = await open({ prompt: null });
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);
    assert.equal((await seen(page, firstColour)).count, 0);
    await click(page, 40, firstLine);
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

    // From PyPI, then a cell of its own at the file's end.
    await click(page, pipLine, toolbar);
    await page.keyboard.type("humanize");
    await page.keyboard.press("Enter");
    await click(page, 40, firstLine);
    await chord(page, "End");
    await type(page, `\n# %%\nimport humanize\n${square(`humanize.intcomma(1234567) == "1,234,567" and "humanize" in ${block}`)}\n`);
    await until(page, "humanize from PyPI, imported");

    // SciPy by the same line: amy's package, which pip then finds installed.
    await chord(page, "l");
    await click(page, pipLine, toolbar);
    await page.keyboard.type("scipy");
    await page.keyboard.press("Enter");
    await click(page, 40, firstLine);
    await chord(page, "End");
    await type(page, `\n# %%\nimport scipy.linalg, scipy.optimize, scipy.stats\n${square(
      `__import__("numpy").allclose(scipy.linalg.solve([[3, 1], [1, 2]], [9, 8]), [2, 3]) and \
abs(scipy.optimize.brentq(lambda x: x * x - 2, 0, 2) - 2 ** 0.5) < 1e-9 and scipy.stats.norm.cdf(0) == 0.5 and \
"scipy" in ${block}`)}\n`);
    await until(page, "SciPy from amy: a solve, a root, a distribution");

    // Saved and reloaded: files and packages are there, the kernel's variables are not.
    const name = `cyndi-${browser}`;
    assert.equal(await page.evaluate(name => __dolly.saveSession(name), name), name);
    await page.goto(`${server.origin}/session/?name=${name}`);
    await page.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 180_000 });
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);
    assert.equal((await seen(page, green)).count, 0);
    await click(page, 40, firstLine);
    await chord(page, "Shift+Enter");
    await shows(page, green, "humanize and SciPy imported after the reload", { least: 16_000, timeout: 300_000 });
  });

  await demoTest("cyndi's console and pi", { image: "cyndi", browser, timeout: 1_500_000 }, async ({ open }) => {
    const { page, run, start } = await open({ ...await installProbe("cyndi", "pi-dolly"),
      policy: { rules: [{ origin: llm, path: "/v1/chat/completions", methods: ["POST"] }] } });
    requests.length = 0;
    await run("mkdir -p /tmp/wheels /tmp/work /home/dolly/.pi/agent");
    await put(run, "/tmp/wheel.py", wheel);
    await run("python3 /tmp/wheel.py");
    await put(run, "/home/dolly/.pi/agent/models.json", models);
    const header = "pip install --no-index --find-links /tmp/wheels cyndiwheel: done";
    await put(run, "/tmp/work/check.py", `x = 41
# %%
${square(`open("pip.txt").readline() == "${header}\\n" and '"check.py" written' in open("cells.txt").read()`)}
`);
    start("cyndi /tmp/work/check.py");
    await page.waitForFunction(() => __dolly.transport.graphicsActive(), null, { timeout: 120_000 });
    await delay(3000);

    // A pip install, then :w in vim; in the console, the cyndi command's view of each, which the
    // cell under them checks: the pip block's header, the status line's message. The editor and
    // the console each take keys sent with the click that chose them.
    await click(page, pipLine, toolbar);
    await page.keyboard.type("--no-index --find-links /tmp/wheels cyndiwheel");
    await page.keyboard.press("Enter");
    await click(page, consoleButton, toolbar);
    await click(page, vimButton, toolbar);
    await clickAndType(page, 40, firstLine, ":w");
    await page.keyboard.press("Enter");
    await clickAndType(page, ...inConsole, "cyndi cells > ");
    await type(page, "cells.txt; until cyndi output | grep -q ': done'; do sleep 1; done; cyndi output > pip.txt\n");
    await delay(5000);
    // Under the text, the file's end: the check, whatever the PEP 723 block the install added.
    await click(page, 40, 400);
    await until(page, "the pip block's header and :w's message, as the cyndi command gives them");

    // Pi in the console: its model asks for the command its skill teaches; the cell it adds runs.
    await chord(page, "l");
    await click(page, ...inConsole);
    await type(page, "pi --offline --no-session --provider scripted --model scripted\n");
    await delay(20_000);
    await type(page, "Add a cell that draws a green square and run it.\n");
    await shows(page, green, "the cell Pi added and ran", { timeout: 300_000 });
    for (let tries = 0; requests.length < 2 && tries < 60; tries++) await delay(1000);
    assert.equal(requests.length, 2, "Pi asked its model twice");
    assert.match(requests[0].system, /cyndi/, "Pi's prompt has the cyndi skill");
    assert.match(requests[1].results.join("\n"), /\[\d+\] From Pi: done\na figure, 100 by 100/);
  });
}
provider.close();
