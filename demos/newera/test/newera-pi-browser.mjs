// 3D New Era AI's editor beside Pi, on gpu@0 on a real adapter, on the private X display DISPLAY
// names: Chrome on Vulkan, or the installed Firefox (docs/gpu.md). newera-pi opens an X desktop
// with the editor on the right and Pi on the left, whose newera extension attaches to the open
// editor through `newera mcp`. The model is this test's: the page relays OpenRouter's origin to
// this test's server (docs/http.md), so no request leaves. Asked for a room, the model calls the editor's create tool, whose
// answer names the walls and the room it made; the person's Ctrl+Z in the editor undoes them, and
// the model's next read of the home through the same tools finds none: one project, one history.
// Then a walkthrough video, as Pi's walkthrough skill turns one into a plan: ffmpeg's test pattern,
// made in the session and downloaded, comes back through the page's upload; ffmpeg cuts its frames
// in the session and Pi's read tool sends one to the model as an image.
// Usage: [DOLLY_BROWSER=firefox] node demos/newera/test/newera-pi-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, routeAttributes, shownShades } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
// Keys as a person types them: Shift held for capitals and shifted symbols (a US layout), which
// type() sends without and the X server then reads unshifted.
const shifted = { "~": "`", "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
  "_": "-", "+": "=", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/" };
async function typeKeys(page, text) {
  for (const character of text) {
    const base = shifted[character] ?? (/[A-Z]/.test(character) ? character.toLowerCase() : null);
    if (!base) await page.keyboard.type(character);
    else {
      await page.keyboard.down("Shift");
      await page.keyboard.press(base);
      await page.keyboard.up("Shift");
    }
    await sleep(20);
  }
}
const key = "sk-or-v1-dolly-test-placeholder";
const draw = "Draw a 4 by 3 m room called Studio.", ask = "What is in the plan now?", walk = "Make a plan from my walkthrough video.";
const room = { walls: [{ pts: [[0, 0], [400, 0], [400, 300], [0, 300]], closed: true }], rooms: [{ name: "Studio", at: [200, 150] }] };

// The video's steps, one tool call each: the test pattern made and offered to the browser, the
// person's upload of it, its frames, the first frame read.
const video = [
  ["bash", { command: "ffmpeg -v error -f lavfi -i testsrc=duration=2:size=320x240:rate=4 -pix_fmt yuv420p /tmp/made.mp4" }],
  ["download", { path: "/tmp/made.mp4" }],
  ["upload", { reason: "Your walkthrough video", path: "walk.mp4" }],
  ["bash", { command: "mkdir -p frames && ffmpeg -v error -i walk.mp4 -vf fps=2,scale=160:-2 frames/f%03d.jpg && ls frames" }],
  ["read", { path: "frames/f001.jpg" }],
];

const textOf = content => typeof content === "string" ? content : content.map(part => part.text ?? "").join("");
// Where the person's last words are in a request to the model (Pi adds a user message of its own
// for a tool's image), and what they were.
const lastPrompt = payload => payload.messages.findLastIndex(message => message.role === "user" &&
  [draw, ask, walk].includes(textOf(message.content)));
const lastSaid = payload => textOf(payload.messages[lastPrompt(payload)]?.content ?? "");

// The model's next call: one for each request of the person's (the video's, one after another), then
// a word once the tools have answered.
function next(payload) {
  const said = lastSaid(payload);
  const answered = payload.messages.slice(lastPrompt(payload) + 1).filter(message => message.role === "tool").length;
  return (said === walk ? video : [said === draw ? ["create", room] : ["home", { detail: "summary" }]])[answered];
}
function answer(payload) {
  const call = next(payload);
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "chatcmpl-newera", object: "chat.completion.chunk",
    created: 0, model: "anthropic/claude-sonnet-5.5", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  return (call
    ? chunk({ role: "assistant", tool_calls: [{ index: 0, id: `call_${payload.messages.length}`, type: "function",
      function: { name: call[0], arguments: JSON.stringify(call[1]) } }] }) + chunk({}, "tool_calls")
    : chunk({ role: "assistant", content: "Done." }) + chunk({}, "stop")) + "data: [DONE]\n\n";
}

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const requests = [];
  // The upload's dialog is modal: the model asks for the video once the person has saved it.
  let saved;
  const videoSaved = new Promise(resolve => { saved = resolve; });
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "newera-pi", {
    async handle(request, response, path, headers) {
      if (path !== "/fixture/openrouter/openrouter.ai/api/v1/chat/completions" || request.method !== "POST") return false;
      const chunks = [];
      for await (const chunk of request) chunks.push(chunk);
      const body = Buffer.concat(chunks).toString();
      const payload = JSON.parse(body);
      requests.push({ authorization: request.headers.authorization, body, payload });
      if (next(payload)?.[0] === "upload") await videoSaved;
      response.writeHead(200, { ...headers, "content-type": "text/event-stream; charset=utf-8" });
      response.end(answer(payload));
      return true;
    },
  });
  // Firefox hands WebGPU's frames to its compositor without reading them back, which a display
  // without a GPU, as Xvfb is, does not show: read back, its screenshots have them too.
  const browser = name === "firefox"
    ? await launchInstalledFirefox({ "dom.webgpu.allow-present-without-readback": false })
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 600_000);
  try {
    const context = await browser.newContext({ viewport: { width: 1600, height: 900 }, acceptDownloads: true });
    const outside = [], errors = [];
    const page = await context.newPage();
    await routeAttributes(page, { relays: [{ origin: "https://openrouter.ai", through: `${server.origin}/fixture/openrouter/`,
      credentialHeaders: ["authorization"] }] });
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    page.on("request", request => {
      const url = new URL(request.url());
      if (!["blob:", "data:"].includes(url.protocol) && url.origin !== server.origin) outside.push(request.url());
    });
    const started = Date.now();
    await page.goto(server.origin + "/newera-pi/");
    assert.equal(await page.locator("footer.credits a").getAttribute("href"), "https://3dneweraai.com");

    const until = async (predicate, what, timeout = 180_000) => {
      for (const end = Date.now() + timeout; !await predicate();) {
        if (Date.now() > end) throw new Error(`${name}: ${what} never came`);
        await sleep(250);
      }
    };
    // Pi's terminal along the left edge: its first line, the key's prompt, then Pi's yellow header.
    const terminal = { x: 30, y: 52, width: 400, height: 24 };
    await until(async () => (await shownShades(page, terminal)).light > 0.002, "the key's prompt", 300_000);
    const shown = (Date.now() - started) / 1000;
    // Pi's header, in Dolly's yellow, on the line under the prompt (the cursor is yellow too).
    const header = async () => {
      const png = (await page.screenshot({ clip: { x: 30, y: 76, width: 120, height: 16 } })).toString("base64");
      return page.evaluate(async png => {
        const image = new Image();
        image.src = `data:image/png;base64,${png}`;
        await image.decode();
        const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height })
          .getContext("2d", { willReadFrequently: true });
        context.drawImage(image, 0, 0);
        const data = context.getImageData(0, 0, image.width, image.height).data;
        for (let i = 0; i < data.length; i += 4) if (data[i] > 200 && data[i + 1] > 170 && data[i + 2] < 140) return true;
        return false;
      }, png);
    };
    // The key, once the terminal has had its first seconds: keys typed as it starts are lost. A key
    // that did not start Pi is typed again, the line cleared with Ctrl+U (the passed line counts it).
    let again = 0;
    await sleep(10_000);
    for (let tries = 0; ; tries++) {
      await page.mouse.click(250, 400);
      await sleep(500);
      await typeKeys(page, key);
      await page.keyboard.press("Enter");
      try {
        await until(header, "Pi's header", 60_000);
        break;
      } catch (error) {
        if (tries === 2) throw error;
        again++;
        await page.keyboard.press("Control+u");
      }
    }
    // Then its footer, the model's name in a muted grey, once its input is drawn.
    await until(async () => (await shownShades(page, { x: 340, y: 316, width: 183, height: 14 })).dark < 0.95, "Pi's footer");
    await sleep(3000);
    const prompt = async (text, { first = false } = {}) => {
      const before = requests.length;
      // Pi drops the keys that come while it starts: the first request is typed again, the line
      // cleared with Ctrl+U, until it shows in Pi's input row (and the passed line counts it).
      for (let tries = 0; ; tries++) {
        // A click that moves the focus to Pi's window loses the keys right after it (the first letter, in
        // a live session).
        await page.mouse.click(250, 600);
        await sleep(500);
        await typeKeys(page, text);
        await sleep(1000);
        if (!first || (await shownShades(page, { x: 45, y: 261, width: 450, height: 14 })).light > 0.005) break;
        assert.ok(tries < 3, `Pi never took "${text}"`);
        again++;
        await page.keyboard.press("Control+u");
        await sleep(3000);
      }
      await page.keyboard.press("Enter");
      await until(async () => requests.length >= before + 2, `the model's second request after "${text}"`);
      await sleep(1500);
      assert.equal(lastSaid(requests[before].payload), text, "the person's words reach the model whole");
      const result = requests.at(-1).payload.messages.at(-1);
      assert.equal(result.role, "tool", JSON.stringify(result));
      return textOf(result.content);
    };

    // The room, by the model's call of the editor's create tool.
    const created = await prompt(draw, { first: true });
    assert.match(created, /\bw\d+\b/, `the walls it made: ${created}`);
    assert.match(created, /\br\d+\b/, `the room it made: ${created}`);
    await page.screenshot({ path: `build/newera-pi-${name}.png` });
    // The person, in the editor: its title bar takes the keys, Escape closes the dialog that
    // shows Pi connected, and Ctrl+Z undoes Pi's step.
    await page.mouse.click(1100, 39);
    await sleep(500);
    await page.keyboard.press("Escape");
    await sleep(500);
    await page.keyboard.press("Control+z");
    await sleep(1500);
    const read = await prompt(ask);
    assert.match(read, /"walls":0/, `the home after the person's undo: ${read}`);
    assert.match(read, /"rooms":0/, `the home after the person's undo: ${read}`);

    // The video: offered by Pi's download, saved by the person, uploaded back through the page.
    const before = requests.length;
    await page.mouse.click(250, 600);
    await sleep(500);
    await typeKeys(page, walk);
    await page.keyboard.press("Enter");
    const offered = page.locator("#downloads li", { hasText: "made.mp4" });
    await offered.waitFor({ timeout: 180_000 });
    const download = page.waitForEvent("download");
    await offered.locator("button").first().click();
    const made = await readFile(await (await download).path());
    saved();
    await page.locator("#file-upload[open]").waitFor({ timeout: 180_000 });
    await page.locator("#file-upload input").setInputFiles({ name: "walk.mp4", mimeType: "video/mp4", buffer: made });
    await until(async () => requests.length >= before + video.length + 1, "the model's request after the frame");
    assert.equal(lastSaid(requests[before].payload), walk, "the person's words reach the model whole");
    const results = requests.at(-1).payload.messages.filter(message => message.role === "tool").slice(-video.length).map(message => textOf(message.content));
    assert.match(results[2], /"size":\d+/, `the uploaded video: ${results[2]}`);
    assert.match(results[3], /f001\.jpg[\s\S]*f004\.jpg/, `ffmpeg's frames: ${results[3]}`);
    assert.match(JSON.stringify(requests.at(-1).payload.messages.slice(-2)), /data:image\/jpeg;base64,\/9j\//,
      "the frame goes to the model as an image");

    const tools = requests[0].payload.tools.map(tool => tool.function.name);
    for (const tool of ["create", "home", "place", "move", "catalog", "layout", "upload", "download", "read", "bash"]) assert.ok(tools.includes(tool), `Pi has ${tool}: ${tools}`);
    assert.match(JSON.stringify(requests[0].payload.messages[0]), /# 3D New Era AI/, "the server's guide is in the system prompt");
    for (const { authorization, body } of requests) {
      assert.equal(authorization, `Bearer ${key}`);
      assert.ok(!body.includes(key), "no request's body holds the key");
    }
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
    assert.deepEqual(outside, [], `${name}: nothing leaves the page's origin`);
    console.log(`newera-pi: ${name} passed (Pi's prompt in ${shown.toFixed(1)} s; ${tools.length} tools, ` +
      `${requests[0].body.length} bytes in the first request, typed again ${again} times; a ${made.length} byte video, its frame read)`);
  } catch (error) {
    await browser.contexts()[0]?.pages()[0]?.screenshot({ path: `build/newera-pi-failed-${name}.png` }).catch(() => {});
    throw error;
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
