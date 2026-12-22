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
    ...await workbench(["aretha", "gpu", "clipboard", "touch", "threads", "html"], ["cher-build", "padu"], { files: { "/home/dolly/models.json": models,
      "/home/dolly/settings.json": JSON.stringify({ defaultProvider: "scripted", defaultModel: "scripted" }) } }),
    policy: { rules: [{ origin: llm, path: "/v1/chat/completions", methods: ["POST"] }] } });
  const ended = submit("cp ~/models.json ~/settings.json ~/.pi/agent/ && " +
    "mkdir -p /tmp/proj && cd /tmp/proj && git init -q && " +
    "export DOLLY_WINDOWS=/dev/win; HOME=/tmp/cher-home cher & cher=$!; sleep 1; cd /tmp/proj; " +
    `${process.env.BEFORE ?? "true"}; ${app(1)}; ${app(2)}; kill $cher; sleep 1; tail -5 /tmp/app1.out /tmp/app2.out; ` +
    "n=$(grep -c '^frame duration' /tmp/app1.out); grep '^frame duration' /tmp/app1.out | tr -dc '0-9.\\n' | sort -n > /tmp/frames; " +
    "echo \"FRAMES $n, median $(sed -n $((n / 2))p /tmp/frames) ms, 95% under $(sed -n $((n * 95 / 100))p /tmp/frames) ms\"; " +
    "echo \"SIZES $(cat low.txt) $(cat tall.txt)\"; echo \"TERMINAL $(cat pty.txt)\"; echo \"TOOL $(cat made.txt)\"");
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
    const shown = adapter ? !canvas.parentElement.hidden && __dolly.gpu.stats?.frames > 2 : __dolly.transport.graphicsActive();
    return shown && [adapter ? __dolly.gpu.width : canvas.width, adapter ? __dolly.gpu.height : canvas.height];
  }, adapter));
  const at = (x, y) => page.evaluate(([x, y, width, height, adapter]) => {
    const canvas = document.querySelector(adapter ? "#gpu-display" : "#display");
    const bounds = (adapter ? canvas.parentElement : canvas).getBoundingClientRect();
    const scale = Math.min(bounds.width / width, bounds.height / height);
    return [bounds.left + (bounds.width - width * scale) / 2 + x * scale, bounds.top + (bounds.height - height * scale) / 2 + y * scale];
  }, [x, y, width, height, adapter]);
  const asked = text => until(`the model asked for ${text}`, 90, () => requests.some(request => request.text.includes(text)));

  await sleep(8000);
  await settled();
  await shot("1-tour");
  await press("ArrowRight", "ArrowRight", "Enter", "Control+o");
  await settled();
  await shot("2-folder");
  await press("Enter");
  await sleep(2500);
  await page.keyboard.type("Make the file, please");
  await settled();
  await shot("3-typed");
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
  const end = await transcript();
  await page.mouse.move(...await at(700, 350));
  await page.mouse.wheel(0, -600);
  await until("the answer scrolled", 10, async () => await transcript() !== end);
  await shot("5-scrolled");
  // Padu's terminal knows its height, and the greater one of a maximized window.
  await press("Alt+t");
  await sleep(2500);
  await page.keyboard.type("janis -e 'console.log(process.stderr.rows)' > low.txt; echo $((6*7)) > pty.txt");
  await press("Enter");
  await settled();
  await shot("6-terminal");
  await page.mouse.click(...await at(1091, 51));
  await sleep(2000);
  await page.keyboard.type("janis -e 'console.log(process.stderr.rows)' > tall.txt");
  await press("Enter");
  await settled();
  await shot("7-maximized");
  await page.mouse.click(...await at(width - 70, 12));
  await sleep(1500);
  // cher's frame: 40 pixels in from the corner, a title bar of 24 whose last control, 28 wide, closes.
  const close = async () => page.mouse.click(...await at(1147, 51));
  await close();
  if (process.env.PROBE) return void await (await import(process.env.PROBE)).default({ page, submit, text, until, shot, sleep, ended, adapter, name,
    evidence, answer, press, settled, at, close, width, height, requests: () => requests });
  // The second start: no tour, the project and its task there.
  await sleep(12_000);
  await settled();
  await shot("8-again");
  await close();
  await Promise.race([ended, sleep(60_000).then(() => assert.fail("the session did not end"))]);
  const said = await text();
  console.log(`${name}:\n${said}`);
  for (const expected of ["APP1 0", "NONE-LEFT1", "APP2 0", "NONE-LEFT2", "TERMINAL 42", "TOOL /tmp/proj"]) assert.ok(said.includes(expected), expected);
  const [low, tall] = said.match(/^SIZES (\d+) (\d+)$/m)?.slice(1).map(Number) ?? [];
  assert.ok(tall > low, `the terminal's rows, ${low}, then ${tall} maximized`);
  assert.equal(requests.length, 3, "the tool call, its answer, the long answer");
});
provider.close();
