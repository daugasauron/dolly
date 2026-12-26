// Pi GPUI (demos/pi-gpui) in a window under cher, with a scripted model on an origin of its own: a
// typed prompt reaches the model, its tool call runs in the project and the answer streams in; the
// answer, selected with the pointer, copied and pasted, is the next prompt; the wheel scrolls; the
// title bar's control makes the window the screen's size; closed and started again, it
// shows the conversation it had; the projects' + makes folders that were not there, each with a
// session that runs in it; quit, it leaves no process.
// On gpu@0 with a real adapter, and on the CPU.
// Usage: [DOLLY_BROWSER=firefox] node demos/pi-gpui/test/pi-gpui-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const evidence = new URL("../../../build/evidence/pi-gpui/", import.meta.url).pathname;
await mkdir(evidence, { recursive: true });
const answer = "Two files are in this project, and the first of them holds one short sentence.";
const paragraphs = Array.from({ length: 150 }, (_, line) => `Paragraph ${line + 1} of a long answer, with **words** and \`code\` in it, as a full line of text has.`).join("\n\n");

let pageOrigin;
// What the user's last message and the last tool result of each request say.
let requests = [];
// What the session's shell says of the programs it runs: "NAME started PID", "NAME PID ended STATUS".
let reports = [];
const provider = createServer(async (request, response) => {
  const cors = { "access-control-allow-origin": pageOrigin, vary: "origin", "access-control-allow-methods": "POST",
    "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" };
  if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  if (request.url === "/report") {
    reports.push(Buffer.concat(chunks).toString());
    return response.writeHead(200, cors).end();
  }
  const { messages } = JSON.parse(Buffer.concat(chunks).toString());
  const text = message => typeof message?.content === "string" ? message.content : (message?.content ?? []).map(part => part.text ?? "").join("");
  const last = messages.at(-1), user = text(messages.findLast(({ role }) => role === "user"));
  requests.push({ role: last.role, user, last: text(last) });
  response.writeHead(200, { ...cors, "content-type": "text/event-stream; charset=utf-8" });
  const send = (delta, finish_reason = null) => response.write(`data: ${JSON.stringify({ id: "scripted", object: "chat.completion.chunk",
    created: 0, model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`);
  const command = { "What is here?": "ls && echo TOOL-RAN", "Where is this?": "pwd" }[user.trim()];
  if (last.role === "user" && command) {
    send({ role: "assistant", tool_calls: [{ index: 0, id: "call_1", type: "function",
      function: { name: "bash", arguments: JSON.stringify({ command }) } }] });
    send({}, "tool_calls");
  } else {
    for (const word of (command ? answer.split(/(?<= )/) : paragraphs.split(/(?<=\n\n)/))) {
      send({ content: word });
      await sleep(10);
    }
    send({}, "stop");
  }
  response.end("data: [DONE]\n\n");
});
await new Promise(resolve => provider.listen(0, "127.0.0.1", resolve));
const llm = `http://127.0.0.1:${provider.address().port}`;
const models = JSON.stringify({ providers: { scripted: { baseUrl: `${llm}/v1`, api: "openai-completions", apiKey: "scripted",
  models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text"], contextWindow: 32_000, maxTokens: 4_096,
    cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } });

// Screenshots show gpu@0's canvas in Firefox only without its present without readback; its clipboard
// testing pref lets the page read a paste without a prompt.
const clipboard = { "dom.events.testing.asyncClipboard": true };
const launch = { chromium: [], firefox: { "dom.webgpu.allow-present-without-readback": false, ...clipboard } };

for (const browser of browsers) for (const adapter of process.env.ONLY === "cpu" ? [false] : process.env.ONLY === "gpu" ? [true] : [true, false]) await demoTest(adapter ? "pi-gpui" : "pi-gpui on the CPU",
  { image: "system", webgpu: adapter && "window", browser, launch: adapter ? launch[browser] : browser === "firefox" ? clipboard : undefined,
    timeout: 600_000 }, async ({ server, open }) => {
  pageOrigin = server.origin;
  requests = [];
  reports = [];
  const name = `${browser}-${adapter ? "gpu" : "cpu"}`;
  const { page, submit, text } = await open({ viewport: { width: 1280, height: 940 },
    ...await workbench(["aretha", "gpu", "clipboard", "touch", "threads", "html"], ["cher-build", "pi-gpui"],
      { files: { "/etc/pi-gpui-test/models.json": models } }),
    policy: { rules: ["/v1/chat/completions", "/report"].map(path => ({ origin: llm, path, methods: ["POST"] })) } });
  const start = Date.now();
  const ended = submit("cp /etc/pi-gpui-test/models.json ~/.pi/agent/models.json && " +
`sed 's/^{/{ "defaultProvider": "scripted", "defaultModel": "scripted",/' ~/.pi/agent/settings.json > /tmp/settings && ` +
    "cp /tmp/settings ~/.pi/agent/settings.json && " +
    "mkdir -p /tmp/proj && cd /tmp/proj && git init -q && echo one sentence > first.txt && echo two > second.txt && " +
    "export DOLLY_WINDOWS=/dev/win; HOME=/tmp/cher-home cher & cher=$!; sleep 1; " +
    // cher keeps the terminal, from which it takes Ctrl+C for its windows.
    `report() { curl -sS -d "$*" ${llm}/report; }; ` +
    "run() { ZED_MEASUREMENTS=1 pi-gpui /tmp/proj > /tmp/$1.out 2>&1 & app=$!; report $1 started $app; wait $app; report $1 $app ended $?; }; " +
    "run app; run again; sleep 1; cat /proc/processes > /tmp/ps.out; cat /tmp/ps.out; kill $cher; wait; " +
    // GPUI's own timer: a frame laid out, painted and presented.
    "sed -n 's/^frame duration: \\([0-9.]*\\)ms$/\\1/p' /tmp/app.out | sort -n > /tmp/frames; n=$(grep -c . /tmp/frames); " +
    "echo \"FRAMES $n, median $(sed -n $((n / 2))p /tmp/frames) ms, 95% under $(sed -n $((n * 95 / 100))p /tmp/frames) ms, most $(tail -1 /tmp/frames) ms\"; " +
    "href --help > /dev/null 2>&1 || echo NO-HREF; tail -5 /tmp/again.out; grep -E '[ /](pi|pi-gpui)( |$)' /tmp/ps.out && echo LEFT || echo NONE-LEFT");
  ended.catch(() => {});
  let over = false;
  ended.then(() => { over = true; }, () => { over = true; });
  const until = async (what, seconds, holds) => {
    for (const deadline = Date.now() + seconds * 1000; ; await sleep(200)) {
      const value = await holds();
      if (value) return value;
      if (over || Date.now() > deadline) {
        await page.screenshot({ path: `${evidence}${name}-failed.png` });
        assert.fail(`${what}, not after ${seconds} s${over ? " (the session ended)" : ""}: ${JSON.stringify([requests, reports])}${over ? `\n${await text()}` : ""}`);
      }
    }
  };
  await page.waitForFunction(adapter => adapter ? !document.querySelector("#gpu-display").parentElement.hidden && __dolly.gpu.stats?.frames > 2
    : __dolly.transport.graphicsActive() && Number(document.documentElement.dataset.frameSequence) > 2, adapter, { timeout: 180_000, polling: 100 });
  // A point of the frame on the page.
  const at = (x, y) => page.evaluate(([x, y, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const { width, height } = adapter ? __dolly.gpu : canvas, scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, adapter]);
  // Of a part of the frame: how many pixels of each row are near a colour, and whether all are one. Counted in
  // the page: Firefox took 22 s to hand over the transcript's pixels.
  const look = async ([x, y, width, height], colour = [0, 0, 0]) => {
    const [left, top] = await at(x, y);
    const png = (await page.screenshot({ clip: { x: left, y: top, width, height } })).toString("base64");
    return page.evaluate(async ([png, [r, g, b]]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data, width, height } = context.getImageData(0, 0, image.width, image.height);
      const rows = Array.from({ length: height }, (_, row) => {
        let count = 0;
        for (let at = row * width * 4; at < (row + 1) * width * 4; at += 4)
          if (Math.abs(data[at] - r) + Math.abs(data[at + 1] - g) + Math.abs(data[at + 2] - b) < 24) count++;
        return count;
      });
      return { rows, uniform: data.every((value, at) => value === data[at % 4]) };
    }, [png, colour]);
  };
  const near = async (part, colour) => (await look(part, colour)).rows.reduce((sum, count) => sum + count, 0);
  const ink = [0xe8, 0xe3, 0xd7], accentBorder = [0x7e, 0x71, 0x3b];
  const shot = step => page.screenshot({ path: `${evidence}${name}-${step}.png` });
  // The window's frame under cher (desk.mojo): 24 pixels of title bar over its pixels, whose controls
  // are 28 wide each: minimize, maximize, fullscreen and close.
  const [width, height] = await page.evaluate(adapter => adapter ? [__dolly.gpu.width, __dolly.gpu.height]
    : [document.querySelector("#display").width, document.querySelector("#display").height], adapter);
  // Pi is ready once the message field takes text: the app draws first, then starts pi.
  if (process.env.PROBE) return void await (await import(process.env.PROBE)).default({ sleep, page, at, look, near, until, name, evidence,
    requests: () => requests, submit, text, ended, adapter, width, height, shot, ink, answer });
  // The window as cher places it, and in it the transcript and the message field.
  const own = { x: 40, y: 64, width: 1180, height: 800 };
  const field = [own.x + 720, own.y + 732], transcript = [own.x + 316, own.y + 80, 820, 610];
  const plus = [own.x + 252, own.y + 60];
  // The message field's border, which is Dolly's yellow while it has the keys.
  const composer = [0, height * 0.7, width, height * 0.22];
  await until("the message field", 120, async () => await near(composer, accentBorder) > 400);
  console.log(`${name}: ready after ${((Date.now() - start) / 1000).toFixed(1)} s`);
  await page.keyboard.type("What is here?");
  await page.keyboard.press("Enter");
  const result = await until("the tool's result", 60, () => requests.find(({ role }) => role === "tool"));
  assert.match(result.last, /first\.txt\s+second\.txt\s+TOOL-RAN/);
  // The answer, the lowest line of the transcript once it stands still.
  let line = 0;
  await until("the answer", 30, async () => {
    const written = transcript[1] + (await look(transcript, ink)).rows.findLastIndex(count => count > 20);
    const still = written >= transcript[1] && line === written;
    line = written;
    return still;
  });
  await shot("answer");
  // Selected with the pointer, copied, pasted in the field and sent: the next prompt.
  await page.mouse.move(...await at(transcript[0] + 1, line - 4));
  await page.mouse.down();
  await page.mouse.move(...await at(transcript[0] + 300, line - 4), { steps: 5 });
  await page.mouse.move(...await at(transcript[0] + 800, line - 4), { steps: 5 });
  await page.mouse.up();
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await page.keyboard.press("Control+c");
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied", null, { timeout: 10_000 });
  await page.mouse.click(...await at(...field));
  await page.keyboard.press("Control+v");
  await sleep(500);
  await page.keyboard.press("Enter");
  await until("the answer as the next prompt", 30, () => requests.some(({ role, user }) => role === "user" && user.trim() === answer));
  // A long answer, scrolled: up shows other rows, and the frames keep coming.
  await sleep(8000);
  const frames = () => page.evaluate(adapter => adapter ? __dolly.gpu.stats.frames : Number(document.documentElement.dataset.frameSequence), adapter);
  const { rows: before } = await look(transcript, ink);
  await page.mouse.move(...await at(760, 400));
  const [from, since] = [await frames(), Date.now()];
  for (let notch = 0; notch < 100; notch++) {
    await page.mouse.wheel(0, -30);
    await sleep(16);
  }
  console.log(`${name}: ${((await frames() - from) / ((Date.now() - since) / 1000)).toFixed(0)} frames a second while scrolling`);
  await sleep(500);
  assert.notDeepEqual((await look(transcript, ink)).rows, before, "the wheel scrolls the transcript");
  await shot("scrolled");
  // Maximized, it reaches the screen's right edge; closed, it is gone with its pi.
  const corner = [width - 50, 28, 48, 30];
  assert.ok((await look(corner)).uniform, "the desktop beside the window");
  await page.mouse.click(...await at(own.x + own.width + 1 - 70, own.y - 12));
  await until("the window maximized", 20, async () => !(await look(corner)).uniform);
  await sleep(500);
  await shot("maximized");
  await page.mouse.click(...await at(width - 1 - 14, 12));
  // Started again on the folder, it shows the same conversation before anything is asked of the model.
  const asked = requests.length;
  const started = name => reports.map(report => report.match(`^${name} started (\\d+)$`)?.[1]).find(Boolean);
  const first = started("app");
  await until("the first app's end, with status 0", 30, () => reports.includes(`app ${first} ended 0`));
  const second = await until("the second app's start", 30, () => started("again"));
  assert.notEqual(second, first);
  await until("the maximized window gone", 30, async () => (await look(corner)).uniform);
  await until("the message field again", 60, async () => await near(composer, accentBorder) > 400);
  await until("the conversation again", 30, async () => await near(transcript, ink) > 1500);
  assert.equal(requests.length, asked, "no request to the model");
  await shot("again");
  // The + makes a folder of the name typed, one with spaces too, and the session in it is ready to type in.
  for (const name of ["my first project", "second"]) {
    await page.mouse.click(...await at(...plus));
    await sleep(500);
    await page.keyboard.type(name);
    await shot(`project-${name.split(" ")[0]}`);
    await page.keyboard.press("Enter");
    await until("the new session", 60, async () => await near(composer, accentBorder) > 400);
    requests = [];
    await page.keyboard.type("Where is this?");
    await page.keyboard.press("Enter");
    const result = await until("the folder", 60, () => requests.find(({ role }) => role === "tool"));
    assert.equal(result.last.trim(), `/tmp/proj/${name}`);
  }
  await shot("projects");
  await page.keyboard.press("Control+q");
  await ended;
  const last = await text();
  assert.deepEqual(reports, [`app started ${first}`, `app ${first} ended 0`, `again started ${second}`, `again ${second} ended 0`]);
  assert.match(last, /^NONE-LEFT$/m, last);
  assert.doesNotMatch(last, /^NO-HREF$/m, "the package brings what its links open with");
  console.log(`${name}: ${last.match(/FRAMES \d.*/)?.[0]}`);
});
provider.close();
