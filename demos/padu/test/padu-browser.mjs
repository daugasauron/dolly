// Padu in a window under cher, with a scripted model on an origin of its own: from the tour's first
// page by keys alone, a project opened by its path, a prompt typed, the model's tool call run in the
// project and its answer streamed; a prompt copied and pasted; the wheel over a long answer; a command
// typed into Padu's terminal, whose height follows the window's; a second start that finds the project
// and its task again (SQLite); and closed by its title bar, no process of it left.
// On gpu@0 with a real adapter, and on the CPU (DOLLY_PADU_PATH=gpu or cpu for one of them).
// Usage: [DOLLY_BROWSER=firefox] node demos/padu/test/padu-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { mkdir } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

// Seconds a step may take on a busy computer.
const slow = 120;
// The least and the most of red, green and blue.
const colours = { accent: [[201, 111, 0], [255, 199, 79]], white: [[215, 215, 215], [255, 255, 255]], yellow: [[220, 190, 0], [255, 235, 140]],
  magenta: [[240, 0, 240], [255, 40, 255]], cyan: [[0, 240, 240], [40, 255, 255]] };
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
// Its clipboard testing pref lets Firefox's page read a paste without a prompt.
const clipboard = { "dom.events.testing.asyncClipboard": true };
const evidence = new URL("../../../build/evidence/padu/", import.meta.url).pathname;
await mkdir(evidence, { recursive: true });
const answer = "The file is made, 日本語, and it holds one line.";

let pageOrigin, requests = [];
const provider = createServer(async (request, response) => {
  const cors = { "access-control-allow-origin": pageOrigin, vary: "origin", "access-control-allow-methods": "POST",
    "access-control-allow-headers": request.headers["access-control-request-headers"] ?? "" };
  if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { messages } = JSON.parse(Buffer.concat(chunks).toString()), last = messages.at(-1);
  const text = JSON.stringify(last.content);
  requests.push({ role: last.role, text });
  response.writeHead(200, { ...cors, "content-type": "text/event-stream; charset=utf-8" });
  const send = (delta, finish_reason = null) => response.write(`data: ${JSON.stringify({ id: "scripted", object: "chat.completion.chunk",
    created: 0, model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`);
  if (last.role === "tool") {
    for (const word of answer.split(/(?<=\s)/)) { send({ content: word }); await sleep(30); }
    send({}, "stop");
  } else if (text.includes("Again")) {
    send({ content: Array.from({ length: 80 }, (_, line) => `Paragraph ${line + 1} of a long answer.`).join("\n\n") });
    send({}, "stop");
  } else {
    send({ role: "assistant", tool_calls: [{ index: 0, id: "call_1", type: "function",
      function: { name: "bash", arguments: JSON.stringify({ command: "pwd > made.txt && echo TOOL-RAN" }) } }] });
    send({}, "tool_calls");
  }
  response.end("data: [DONE]\n\n");
});
await new Promise(resolve => provider.listen(0, "127.0.0.1", resolve));
const llm = `http://127.0.0.1:${provider.address().port}`;
const models = JSON.stringify({ providers: { scripted: { baseUrl: `${llm}/v1`, api: "openai-completions", apiKey: "scripted",
  models: [{ id: "scripted", name: "Scripted", reasoning: false, input: ["text"], contextWindow: 32_000, maxTokens: 4_096,
    cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }] } } });
// What a terminal sends for each key, and the program that reads it there: hexadecimal, a dot after each key.
const bytes = { "Control+u": "15", "Control+l": "0c", "Control+d": "04", "Control+r": "12", "Control+w": "17", "Control+k": "0b",
  "Control+a": "01", "Control+e": "05", "Control+c": "03", "Control+q": "11", "Control+n": "0e", "Control+p": "10", Escape: "1b", Tab: "09",
  "Shift+Tab": "1b5b5a", "Alt+n": "1b6e", "Alt+w": "1b77", F1: "1b4f50", F5: "1b5b31357e" };
const reader = `import { writeFileSync } from "node:fs";
let read = "";
process.stdin.setRawMode(true);
process.stdout.write("\\x1b[48;2;255;0;255m        \\x1b[0m");
process.stdin.on("data", data => {
  read += data.toString("hex");
  writeFileSync("raw.txt", read);
  if (read.endsWith("71")) { process.stdin.setRawMode(false); process.exit(0); }
});`;
const hex = `import { readFileSync } from "node:fs";
console.log(readFileSync("keys.txt").toString("hex"));`;
// Padu's window, its end, and what then runs: [p]adu, since the search is a process too.
// In the background: cher keeps the terminal, from which it takes Ctrl+C for its windows.
// GPUI's own timer says what each frame took, laid out, painted and presented.
const app = run => `ZED_MEASUREMENTS=1 padu > /tmp/app${run}.out 2>&1 & wait $!; echo "APP${run} $?"; sleep 2; cat /proc/processes > /tmp/ps${run}.out; ` +
  `grep -E '[p]adu|[m]ode rpc' /tmp/ps${run}.out && echo LEFT${run} || echo NONE-LEFT${run}`;
const paths = { gpu: true, cpu: false };

for (const browser of browsers) for (const path of process.env.DOLLY_PADU_PATH?.split(",") ?? Object.keys(paths)) await demoTest(`padu on the ${path}`,
  { image: "system", webgpu: paths[path] && "window", browser, timeout: 600_000,
    launch: browser === "firefox" ? { "dom.webgpu.allow-present-without-readback": false, ...clipboard } : undefined }, async ({ server, open }) => {
  const adapter = paths[path], name = `${browser}-${path}`;
  pageOrigin = server.origin;
  requests = [];
  const { page, submit, text } = await open({ viewport: { width: 1280, height: 860 },
    ...await workbench(["aretha", "gpu", "clipboard", "touch", "threads", "html"], ["cher-build", "padu"], { files: { "/home/dolly/models.json": models, "/home/dolly/keys.mjs": reader, "/home/dolly/hex.mjs": hex,
      "/home/dolly/settings.json": JSON.stringify({ defaultProvider: "scripted", defaultModel: "scripted" }) } }),
    policy: { rules: [{ origin: llm, path: "/v1/chat/completions", methods: ["POST"] }] } });
  const ended = submit("cp ~/models.json ~/settings.json ~/.pi/agent/ && " +
    "mkdir -p /tmp/proj && cd /tmp/proj && git init -q && " +
    "export DOLLY_WINDOWS=/dev/win; HOME=/tmp/cher-home cher & cher=$!; sleep 1; cd /tmp/proj; " +
    `${process.env.BEFORE ?? "true"}; ${app(1)}; ${app(2)}; kill $cher; sleep 1; tail -5 /tmp/app1.out /tmp/app2.out; ` +
    "n=$(grep -c '^frame duration' /tmp/app1.out); grep '^frame duration' /tmp/app1.out | tr -dc '0-9.\\n' | sort -n > /tmp/frames; " +
    "echo \"FRAMES $n, median $(sed -n $((n / 2))p /tmp/frames) ms, 95% under $(sed -n $((n * 95 / 100))p /tmp/frames) ms\"; " +
    "echo \"SIZES $(cat low.txt) $(cat tall.txt)\"; echo \"RAW $(cat raw.txt)\"; echo \"LINE $(janis ~/hex.mjs 2> /dev/null)\"; " +
    "echo \"SHELL $(cat after.txt back.txt click.txt | tr '\\n' ' ')\"; echo \"TERMINAL $(cat pty.txt)\"; echo \"TOOL $(cat made.txt)\"");
  let over = false;
  ended.then(() => { over = true; }, () => { over = true; });
  const shot = step => page.screenshot({ path: `${evidence}${name}-${step}.png` });
  const until = async (what, seconds, holds) => {
    for (const deadline = Date.now() + seconds * 1000; ; await sleep(200)) {
      const value = await holds();
      if (value) return value;
      if (over || Date.now() > deadline) {
        await shot("failed");
        assert.fail(`${what}, not after ${seconds} s${over ? " (the session ended)" : ""}: ${JSON.stringify(requests)}`);
      }
    }
  };
  const press = async (...keys) => { for (const key of keys) { await page.keyboard.press(key); await sleep(150); } };
  // The frame shown, as the page has it: it changes when Padu draws.
  const frames = () => page.evaluate(adapter => adapter ? __dolly.gpu.stats?.frames ?? 0
    : Number(document.documentElement.dataset.frameSequence ?? 0), adapter);
  const settled = async () => {
    // A caret blinks for ever: five seconds at most.
    for (let last = -1, now, tries = 0; (now = await frames()) !== last && tries < 7; last = now, tries++) await sleep(700);
  };
  const [width, height] = await until("cher's screen", 180, () => page.evaluate(adapter => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const shown = adapter ? !canvas.parentElement.hidden : __dolly.transport.graphicsActive();
    return shown && [adapter ? __dolly.gpu.width : canvas.width, adapter ? __dolly.gpu.height : canvas.height];
  }, adapter));
  const at = (x, y) => page.evaluate(([x, y, width, height, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, width, height, adapter]);
  const asked = text => until(`the model asked for ${text}`, slow, () => requests.some(request => request.text.includes(text)));
  // How many pixels of one of the colours lie in a box of cher's screen: what Padu shows, it shows only there.
  const pixels = async (colour, x, y, width, height) => {
    const [left, top] = await at(x, y);
    const png = (await page.screenshot({ clip: { x: left, y: top, width, height } })).toString("base64");
    return page.evaluate(async ([png, [low, high]]) => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height }).getContext("2d");
      context.drawImage(image, 0, 0);
      const { data } = context.getImageData(0, 0, image.width, image.height);
      let count = 0;
      for (let at = 0; at < data.length; at += 4) if (low.every((least, part) => data[at + part] >= least && data[at + part] <= high[part])) count++;
      return count;
    }, [png, colours[colour]]);
  };
  const shown = (what, least, ...box) => until(what, slow, async () => await pixels(...box) > least);
  const titleBar = ["yellow", 400, 44, 100, 14], folderButton = ["white", 634, 347, 177, 30];

  await shown("Padu's tour", 100, "accent", 560, 305, 80, 70);
  await settled();
  await shot("1-tour");
  // Three dashes say which page of the tour is shown: its own is long and has the accent.
  const lastPage = () => pixels("accent", 390, 268, 16, 10);
  for (let turn = 1; turn <= 2 && !await lastPage(); turn++) {
    await press("ArrowRight");
    await settled();
    await shot(`1-tour-${turn}`);
  }
  await until("the tour's last page", slow, lastPage);
  await press("Enter");
  await shown("Padu's window without the tour", 2000, ...folderButton);
  // Padu's shortcuts work from the frame after that one (keep_focus_on_screen in config/padu.patch).
  await settled();
  await press("Control+o");
  await shown("the folder offered", 100, "white", 325, 218, 211, 16);
  await settled();
  await shot("2-folder");
  await press("Enter");
  await shown("the project opened", 150, "white", 549, 303, 347, 24);
  // The prompt takes keys only once it has the focus, later than the project's picture: a click gives it.
  await page.mouse.click(...await at(700, 655));
  await settled();
  await page.keyboard.type("Make the file, please");
  await shown("the prompt ready to be sent", 100, "white", 1050, 680, 18, 18);
  await settled();
  await shot("3-typed");
  // Padu starts Pi with the first prompt and gives it 10 s to answer (RPC_TIMEOUT in its driver/pi.rs).
  await press("Enter");
  await asked("Make the file, please");
  await asked("TOOL-RAN");
  await settled();
  await shot("4-answer");
  // A click puts the caret back in the prompt; the word typed there, copied and pasted, is sent.
  await page.mouse.click(...await at(700, 655));
  await page.keyboard.type("Again ");
  await page.evaluate(() => { delete document.documentElement.dataset.clipboardCopy; });
  await press("Control+a", "Control+c");
  await page.waitForFunction(() => document.documentElement.dataset.clipboardCopy === "copied", null, { timeout: 10_000 });
  await press("End", "Control+v", "Enter");
  await asked("Again Again");
  await settled();
  // The wheel moves the long answer, and back.
  const transcript = async () => {
    const [x, y] = await at(360, 130);
    return (await page.screenshot({ clip: { x, y, width: 720, height: 440 } })).toString("base64");
  };
  // The accent in the terminal's left border, which is drawn in it while the terminal has the keys.
  const focusBorder = () => pixels("accent", 699, 200, 8, 200);
  const end = await transcript();
  await page.mouse.move(...await at(700, 350));
  await page.mouse.wheel(0, -600);
  await until("the answer scrolled", slow, async () => await transcript() !== end);
  await shot("5-scrolled");
  // Padu's terminal gets the keys a native one does. First as bytes, read raw, a dot after each key: a
  // key Padu keeps for itself is missing before its dot, or takes the rest with it.
  const turns = requests.length;
  await press("Alt+t");
  await until("the terminal shown focused", slow, async () => await focusBorder() > 100);
  await page.keyboard.type("janis ~/keys.mjs; printf '\\033[48;2;0;255;255m        \\033[0m\\n'");
  await press("Enter");
  await shown("the reader of raw keys ready", 100, "magenta", 706, 90, 480, 700);
  await press(".");
  for (const key of Object.keys(bytes)) await press(key, ".");
  await page.keyboard.type("q");
  await shown("the reader of raw keys ended", 100, "cyan", 706, 90, 480, 700);
  // Then as the shell and the terminal's line discipline take them: a line cleared, a file ended, and a
  // command typed after Control+l the shell's still.
  await page.keyboard.type("cat > keys.txt");
  await press("Enter");
  await page.keyboard.type("junk");
  await press("Control+u");
  await page.keyboard.type("typed");
  await press("Escape", "Enter", "Control+d", "Control+l");
  await page.keyboard.type("echo shell > after.txt");
  await press("Enter");
  // Alt+T is the way out and back, and so is a click; the border says who has the keys.
  await press("Alt+t");
  await until("the terminal hidden", slow, async () => await focusBorder() === 0);
  await page.keyboard.type("draft");
  await press("Control+a", "Backspace", "Alt+t");
  await sleep(1500);
  await page.keyboard.type("echo back > back.txt");
  await press("Enter");
  await page.mouse.click(...await at(480, 655));
  await until("the terminal shown without the keys", slow, async () => await focusBorder() === 0);
  await page.mouse.click(...await at(900, 500));
  await until("the terminal focused by a click", slow, async () => await focusBorder() > 100);
  await page.keyboard.type("echo click > click.txt");
  await press("Enter");
  await sleep(1000);
  assert.equal(requests.length, turns, "no key typed in the terminal reached the model");
  // It knows its height, and the greater one of a maximized window.
  await page.keyboard.type("janis -e 'console.log(process.stderr.rows)' > low.txt; echo $((6*7)) > pty.txt");
  await press("Enter");
  await settled();
  await shot("6-terminal");
  await page.mouse.click(...await at(1091, 51));
  await shown("the window maximized", 700, "yellow", 400, 4, 100, 14);
  await settled();
  await page.keyboard.type("janis -e 'console.log(process.stderr.rows)' > tall.txt");
  await press("Enter");
  await settled();
  await shot("7-maximized");
  await page.mouse.click(...await at(width - 70, 12));
  await shown("the window as it was", 700, ...titleBar);
  // cher's frame: 40 pixels in from the corner, a title bar of 24 whose last control, 28 wide, closes.
  const close = async () => page.mouse.click(...await at(1147, 51));
  await close();
  if (process.env.PROBE) return void await (await import(process.env.PROBE)).default({ page, submit, text, until, shot, sleep, ended, adapter, name,
    evidence, answer, press, settled, at, close, width, height, requests: () => requests });
  // The second start: no tour, the project and its task there.
  await until("the first window gone", slow, async () => await pixels(...titleBar) === 0);
  await shown("the second start's window", 700, ...titleBar);
  await settled();
  await shot("8-again");
  await close();
  await Promise.race([ended, sleep(slow * 1000).then(() => assert.fail("the session did not end"))]);
  const said = await text();
  console.log(`${name}:\n${said}`);
  // The terminal wraps a long line: RAW's goes on to LINE.
  const [ran, ...raw] = said.match(/^RAW([^]*?)^LINE/m)?.[1].replace(/\s/g, "").split("2e") ?? [];
  assert.ok(ran === "" && raw.length, "the reader of raw keys ran");
  for (const [at, [key, sent]] of Object.entries(bytes).entries()) assert.equal(raw[at], sent, `what ${key} sends to Padu's terminal`);
  assert.equal(raw.at(-1), "71", "nothing after the last key");
  assert.equal(said.match(/^LINE (\w*)$/m)?.[1], "74797065641b0a", "typed after Control+u, Escape, Enter, ended by Control+d");
  for (const expected of ["SHELL shell back click", "APP1 0", "NONE-LEFT1", "APP2 0", "NONE-LEFT2", "TERMINAL 42", "TOOL /tmp/proj"]) assert.ok(said.includes(expected), expected);
  const [low, tall] = said.match(/^SIZES (\d+) (\d+)$/m)?.slice(1).map(Number) ?? [];
  assert.ok(tall > low, `the terminal's rows, ${low}, then ${tall} maximized`);
  assert.equal(requests.length, 3, "the tool call, its answer, the long answer");
});
provider.close();
