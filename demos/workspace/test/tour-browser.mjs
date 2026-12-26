// The programs a team uses, each opened by the agent on a file of its own making, looked at and closed,
// with the seconds and the memory each took: a page it built in Ladybird, a table in GridCraft, a
// document in WordCraft, a PDF, a picture, code in mariah, Neovim and Geany, the files, a terminal. Each look has to show
// something: a window of one colour fails. Where the browser has no WebGPU (Firefox headless) the Craft
// programs' files are shown as a copy to read. Usage: node demos/workspace/test/tour-browser.mjs
// [chromium|firefox ...]; WORKSPACE_PROGRAMS="ladybird evince" opens those alone, WORKSPACE_SHOTS=DIR
// keeps the pictures.
import assert from "node:assert/strict";
import { browserTest } from "../../../test/browser.mjs";
import { firstFrame, mebibytes, seconds, shell } from "../../landing/test/landing.mjs";
import { agentReady, ask, clickField, scriptedModel, windows, windowsWhen, workspaceWith } from "./workspace.mjs";

const stream = "BT /F1 24 Tf 40 120 Td (Quote for Corp: 1,200.00) Tj ET";
const pdf = `%PDF-1.4
1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj
2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj
3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 420 240]/Contents 4 0 R/Resources<</Font<</F1 5 0 R>>>>>>endobj
4 0 obj<</Length ${stream.length}>>stream
${stream}
endstream endobj
5 0 obj<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>endobj
trailer<</Root 1 0 R>>
`;
const write = (path, content) => ["write", { path: `/workspace/${path}`, content }];
const tour = {
  ladybird: { file: "shop.html", prepare: [write("shop.html", "<!doctype html><title>Shop</title><body style='background:#f2d45c;font:40px sans-serif'><h1>Our prices</h1><p>Lamp 24.00</p>")] },
  gridcraft: { file: "prices.csv", prepare: [write("prices.csv", "item,price\nlamp,24.00\nkettle,31.50\n")] },
  wordcraft: { file: "letter.docx", prepare: [["install_program", { program: "wordcraft" }],
    write("letter.html", "<!doctype html><body style='font-family: Source Sans 3'><h1>Quote</h1><p>Dear supplier,</p><p>please send a <b>new</b> quote.</p>"),
    ["bash", { command: "cd /workspace && wordcraft-cli convert letter.html letter.docx" }]] },
  evince: { file: "quote.pdf", prepare: [write("quote.pdf", pdf)] },
  gpicview: { file: "logo.png", prepare: [["bash", { command: "cp /usr/share/amy-categories/icons/python.png /workspace/logo.png" }]] },
  mariah: { file: "cart.py", prepare: [write("cart.py", "def total(lines):\n    return sum(line.price for line in lines)\n")] },
  geany: { file: "cart.py", prepare: [write("cart.py", "def total(lines):\n    return sum(line.price for line in lines)\n")] },
  nvim: { file: "cart.py", prepare: [write("cart.py", "def total(lines):\n    return sum(line.price for line in lines)\n")] },
  adele: { prepare: [] },
  terminal: { prepare: [] },
};
const asked = (process.env.WORKSPACE_PROGRAMS ?? Object.keys(tour).join(" ")).split(" ");
const id = results => results.join("\n").match(/, window (\d+)[.;]/)?.[1] ?? "none";
const shots = process.env.WORKSPACE_SHOTS;

// The picture's colours, at 16 levels a channel, each with its share.
const colours = (page, url) => page.evaluate(async url => {
  const image = new Image();
  image.src = url;
  await image.decode();
  const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
  context.drawImage(image, 0, 0);
  const { data } = context.getImageData(0, 0, image.width, image.height), counts = new Map();
  for (let i = 0; i < data.length; i += 4) {
    const colour = (data[i] >> 4) << 8 | (data[i + 1] >> 4) << 4 | data[i + 2] >> 4;
    counts.set(colour, (counts.get(colour) ?? 0) + 1);
  }
  return [...counts.values()].map(count => count / (data.length / 4)).sort((left, right) => right - left);
}, url);

await browserTest("the workspace's programs", { image: "workspace", timeout: 1_800_000 }, async ({ name: browser, server, open }) => {
  const model = await scriptedModel(asked.flatMap(name => [
    { says: `open ${name} now`, answer: `${name} is open.`, calls: [...tour[name].prepare,
      ["open_program", { name, ...tour[name].file && { file: tour[name].file } }],
      // What a program draws after its window comes: a person looks a moment later too.
      ["bash", { command: "sleep 3" }], results => ["look_at_window", { id: id(results) }]] },
  ]));
  model.pageOrigin = server.origin;
  const { page } = await open({ prompt: null, context: { viewport: { width: 1280, height: 800 } }, ...await workspaceWith(model) });
  await firstFrame(page);
  await agentReady(page);
  const failures = [];
  for (const name of asked) {
    const started = Date.now();
    try {
      const results = await ask(page, model, `Please open ${name} now`, 400_000);
      const opened = results.find(result => /is open, window|is open instead/.test(result)) ?? results.join(" | ");
      if (shots) await page.screenshot({ path: `${shots}/${browser}-${name}.png` });
      const picture = model.turns.at(-1).images.at(-1), shares = picture ? await colours(page, picture) : [];
      const kernel = Number(/^kernel (\d+)/m.exec((await shell(page, "cat /proc/memory")).output)?.[1] ?? 0);
      console.log(`${browser} ${name}: ${seconds(Date.now() - started - 3000)} s; ${opened} ${shares.length} colours, the first ${(100 * (shares[0] ?? 1)).toFixed(0)} %; kernel ${mebibytes(kernel)} MiB`);
      assert.match(opened, /, window \d+[.;]/);
      assert.ok(shares.length > 3 && shares[0] < 0.995, "the window shows one colour");
      await shell(page, `cherctl close ${id(results)}`);
      await windowsWhen(page, `${name} closed, the agent's window whole`, open => open.length === 1 && open[0].width === 1280, 30_000);
    } catch (error) {
      failures.push(name);
      console.log(`${browser} ${name}: FAILED ${error.message}\n${(await shell(page, `tail -n 5 /tmp/cher/log/${name}; cherctl list`)).output}`);
      for (const window of (await windows(page)).filter(window => window.name !== "Agent")) await shell(page, `cherctl close ${window.id}`);
    }
    await clickField(page);
  }
  model.close();
  assert.deepEqual(failures, []);
});
