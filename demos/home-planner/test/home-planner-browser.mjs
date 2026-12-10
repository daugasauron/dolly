// The home planner on gpu@0, on a real adapter, on the private X display DISPLAY names: Chrome
// on Vulkan, or the installed Firefox (docs/gpu.md). The app fills the page: the agent on the
// left, the plan above the 3D view on the right. The model is this test's: the page relays
// OpenRouter's origin to this test's server (docs/http.md), so no request leaves. Asked to open the
// plan, the model calls Pi's upload tool, and the plan the test gives the page's dialog is shown.
// Then the person: a drag moves the box in the plan, the right button's palette adds a sofa, a drag
// on the far wall's top in 3D raises it, the pen draws on both views; W moves the 3D view while it
// has the keys, and typing in the agent's field does not. Asked what is in the plan, the model's
// `plan` sees all of it, and the picture that went with the question shows the marks. Asked to fix
// them, it raises a wall, adds a chair and takes the marks away with `plan`, then reads a new
// picture (`plan shot`): the app has reloaded the file.
// Usage: [DOLLY_BROWSER=firefox] node demos/home-planner/test/home-planner-browser.mjs
import assert from "node:assert/strict";
import { chromium } from "playwright-core";
import { launchInstalledFirefox, routeAttributes } from "../../../test/browser.mjs";
import { startBrowserServer } from "../../../test/browser-server.mjs";
import { browsers } from "../../browsers.mjs";

const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
// Keys as a person types them, a little apart: Godot takes each key's text from the page.
async function typeKeys(page, text) {
  for (const character of text) {
    await page.keyboard.type(character);
    await sleep(15);
  }
}

const key = "sk-or-v1-home-planner-test-placeholder";
const OPEN = "Open my plan.", LIST = "What is in the plan?", FIX = "Fix what I marked.";
const plan = {
  name: "Test room",
  walls: [
    { id: "w1", from: [0, 0], to: [400, 0], height: 250, thickness: 10 },
    { id: "w2", from: [400, 0], to: [400, 300], height: 250, thickness: 10 },
    { id: "w3", from: [400, 300], to: [0, 300], height: 250, thickness: 10 },
    { id: "w4", from: [0, 300], to: [0, 0], height: 250, thickness: 10 },
  ],
  openings: [{ id: "o1", type: "door", wall: "w4", at: 150, width: 80, height: 205, sill: 0 }],
  rooms: [{ id: "r1", name: "Room", points: [[0, 0], [400, 0], [400, 300], [0, 300]] }],
  items: [{ id: "i1", name: "Box", at: [200, 150], size: [80, 80, 80], rotation: 0 }],
  notes: [], marks: [],
};

const textOf = content => typeof content === "string" ? content : content.map(part => part.text ?? "").join("");
const imagesOf = content => typeof content === "string" ? [] : content.filter(part => part.type === "image_url").map(part => part.image_url.url);
const lastPrompt = payload => payload.messages.findLastIndex(message => message.role === "user" &&
  [OPEN, LIST, FIX].some(said => textOf(message.content).startsWith(said)));
const lastSaid = payload => textOf(payload.messages[lastPrompt(payload)]?.content ?? "");
const toolResults = payload => payload.messages.slice(lastPrompt(payload) + 1).filter(message => message.role === "tool").map(message => textOf(message.content));

// The model's next call for what the person said last, one after another, then a word.
function next(payload) {
  const said = lastSaid(payload), results = toolResults(payload);
  const steps = said.startsWith(OPEN) ? [["upload", { reason: "Your plan", path: "test-plan.json" }]]
    : said.startsWith(LIST) ? [["bash", { command: "plan" }]]
    : [["bash", { command: "plan set w2 height=300 && plan rm marks && plan add chair at=330,60" }], ["bash", { command: "plan shot" }],
      ["read", { path: results[1]?.match(/(\S+\.png)/)?.[1] ?? "" }]];
  return steps[results.length];
}
function answer(payload) {
  const call = next(payload);
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "chatcmpl-home", object: "chat.completion.chunk",
    created: 0, model: "anthropic/claude-sonnet-5.5", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  return (call
    ? chunk({ role: "assistant", tool_calls: [{ index: 0, id: `call_${payload.messages.length}`, type: "function",
      function: { name: call[0], arguments: JSON.stringify(call[1]) } }] }) + chunk({}, "tool_calls")
    : chunk({ role: "assistant", content: "Done." }) + chunk({}, "stop")) + "data: [DONE]\n\n";
}

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const requests = [], others = [];
  let uploaded;
  const planUploaded = new Promise(resolve => { uploaded = resolve; });
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "home-planner", {
    async handle(request, response, path, headers) {
      if (path.startsWith("/fixture/") && path !== "/fixture/openrouter/openrouter.ai/api/v1/chat/completions") {
        others.push(`${request.method} ${path}`);
        response.writeHead(404, headers);
        response.end();
        return true;
      }
      if (path !== "/fixture/openrouter/openrouter.ai/api/v1/chat/completions" || request.method !== "POST") return false;
      const chunks = [];
      for await (const chunk of request) chunks.push(chunk);
      const body = Buffer.concat(chunks).toString();
      const payload = JSON.parse(body);
      requests.push({ authorization: request.headers.authorization, body, payload });
      // The upload's dialog is modal: the model asks for the plan once the test is ready to give it.
      if (next(payload)?.[0] === "upload") await planUploaded;
      response.writeHead(200, { ...headers, "content-type": "text/event-stream; charset=utf-8" });
      response.end(answer(payload));
      return true;
    },
  });
  const browser = name === "firefox"
    ? await launchInstalledFirefox({ "dom.webgpu.allow-present-without-readback": false })
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 600_000);
  const said = []; // the page's console, printed when the test fails
  try {
    const context = await browser.newContext({ viewport: { width: 1600, height: 900 } });
    const outside = [], errors = [];
    const page = await context.newPage();
    // The test's own pixel work runs in a page of its own, whose busy main thread is not the app's.
    const lab = await browser.newPage();
    await routeAttributes(page, { relays: [
      { origin: "https://openrouter.ai", through: `${server.origin}/fixture/openrouter/`, credentialHeaders: ["authorization"] },
      { origin: "https://pi.dev", through: `${server.origin}/fixture/pi/` },
    ] });
    page.setDefaultTimeout(0);
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", message => {
      said.push(message.text());
      if (message.text().startsWith("Dolly GPU:")) errors.push(message.text());
    });
    page.on("request", request => {
      const url = new URL(request.url());
      if (!["blob:", "data:"].includes(url.protocol) && url.origin !== server.origin) outside.push(request.url());
    });
    const until = async (predicate, what, timeout = 180_000) => {
      for (const end = Date.now() + timeout; !await predicate();) {
        if (Date.now() > end) throw new Error(`${name}: ${what} never came`);
        await sleep(250);
      }
    };
    // Pixels of a part of the page (or of an image's data URL) that a test of their colour picks.
    async function count(source, test, clip) {
      const url = typeof source === "string" ? source : `data:image/png;base64,${(await page.screenshot({ clip: source })).toString("base64")}`;
      return lab.evaluate(async ([url, test, clip]) => {
        const image = new Image();
        image.src = url;
        await image.decode();
        const canvas = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
        const context = canvas.getContext("2d", { willReadFrequently: true });
        context.drawImage(image, 0, 0);
        const data = context.getImageData(0, 0, image.width, image.height).data;
        const picks = new Function("r", "g", "b", `return ${test};`);
        let found = 0;
        for (let i = 0; i < data.length; i += 4) if (picks(data[i], data[i + 1], data[i + 2])) found++;
        return { found, share: found / (data.length / 4), width: image.width, height: image.height };
      }, [url, test, clip]);
    }
    // The pen's red, the walls' light colour, and anything but the ground.
    const RED = "r > 200 && g < 110 && b < 90", WALL = "r > 215 && g > 210 && b > 195", SOMETHING = "Math.abs(r - 38) + Math.abs(g - 38) + Math.abs(b - 38) > 60";

    const started = Date.now();
    await page.goto(server.origin + "/home-planner/");
    await page.waitForFunction(() => window.__dolly?.gpu?.active && __dolly.gpu.stats.frames > 60, null, { polling: 250, timeout: 400_000 });
    await sleep(3000);
    const shown = (Date.now() - started) / 1000;
    // The three panes: the agent's dark panel on the left, the example plan's walls on the right
    // above, its 3D view under it.
    const left = await count({ x: 20, y: 200, width: 380, height: 500 }, "r < 40 && g < 40 && b < 40");
    assert.ok(left.share > 0.9, `the agent's pane on the left: ${JSON.stringify(left)}`);
    const above = await count({ x: 520, y: 20, width: 1060, height: 400 }, WALL);
    assert.ok(above.found > 500, `the plan's walls above on the right: ${JSON.stringify(above)}`);
    const below = await count({ x: 520, y: 480, width: 1060, height: 380 }, SOMETHING);
    assert.ok(below.share > 0.05, `the 3D view below on the right: ${JSON.stringify(below)}`);
    await page.screenshot({ path: `build/home-planner-${name}-start.png` });

    // The key, at the field the app opens with, and the person's words after it.
    const say = async text => {
      await page.mouse.click(200, 872);
      await sleep(300);
      await typeKeys(page, text);
      await page.keyboard.press("Enter");
    };
    await say(key);
    const prompt = async (text, calls) => {
      const before = requests.length;
      await say(text);
      await until(async () => requests.length >= before + calls + 1, `the model's last request after "${text}"`);
      const first = requests[before].payload;
      assert.ok(lastSaid(first).startsWith(text), `the person's words reach the model whole: ${lastSaid(first)}`);
      const pictures = imagesOf(first.messages[lastPrompt(first)].content);
      assert.equal(pictures.length, 1, "a picture of both views goes with the words");
      await sleep(1500);
      return { picture: pictures[0], results: toolResults(requests.at(-1).payload), last: requests.at(-1).payload };
    };

    // The plan, by Pi's upload tool and the page's dialog.
    const before = requests.length;
    await say(OPEN);
    uploaded();
    await page.locator("#file-upload[open]").waitFor({ timeout: 180_000 });
    await page.locator("#file-upload input").setInputFiles({ name: "test-plan.json", mimeType: "application/json",
      buffer: Buffer.from(JSON.stringify(plan, null, 2)) });
    await until(async () => requests.length >= before + 2, "the model's request after the upload");
    assert.match(toolResults(requests.at(-1).payload)[0], /test-plan\.json/, "the plan is uploaded");
    // The test room's walls, framed in the plan's pane: their box on the screen, the same twice
    // (the example's, 715 by 515, has nearly its shape).
    let room, last;
    await until(async () => {
      last = room;
      room = await lab.evaluate(async png => {
        const image = new Image();
        image.src = `data:image/png;base64,${png}`;
        await image.decode();
        const canvas = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
        const context = canvas.getContext("2d", { willReadFrequently: true });
        context.drawImage(image, 0, 0);
        const data = context.getImageData(0, 0, image.width, image.height).data;
        let left = Infinity, right = -1, top = Infinity, bottom = -1;
        for (let y = 0; y < image.height; y++) for (let x = 0; x < image.width; x++) {
          const i = (y * image.width + x) * 4;
          if (data[i] > 215 && data[i + 1] > 210 && data[i + 2] > 195) {
            left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y);
          }
        }
        return { left: left + 500, right: right + 500, top, bottom };
      }, (await page.screenshot({ clip: { x: 500, y: 0, width: 1100, height: 440 } })).toString("base64"));
      // 410 by 310 centimetres, the walls' outer edges.
      return room.right > room.left && Math.abs((room.right - room.left) / (room.bottom - room.top) - 410 / 310) < 0.03 &&
        JSON.stringify(room) === JSON.stringify(last);
    }, "the uploaded plan in the plan's pane", 30_000);
    const perCm = (room.right - room.left) / 410;
    const middle = { x: (room.left + room.right) / 2, y: (room.top + room.bottom) / 2 };

    // The box, dragged 120 pixels to the right.
    await page.mouse.move(middle.x, middle.y);
    await page.mouse.down();
    for (let step = 1; step <= 12; step++) {
      await page.mouse.move(middle.x + step * 10, middle.y);
      await sleep(30);
    }
    await page.mouse.up();
    await sleep(800);

    // A sofa from the palette the right button opens on the floor: its first choice, of eight
    // 84-pixel boxes centred over the point.
    const spot = { x: room.left + (room.right - room.left) * 0.27, y: room.top + (room.bottom - room.top) * 0.74 };
    await page.mouse.click(spot.x, spot.y, { button: "right" });
    await sleep(500);
    await page.mouse.click(spot.x - 336 + 40, spot.y - 106 + 20);
    await sleep(800);

    // The far wall's top in 3D: the highest of what the 3D view shows above its middle, dragged up.
    const column = { x: Math.round(middle.x), y: 456, width: 1, height: 430 };
    const shades = await lab.evaluate(async png => {
      const image = new Image();
      image.src = `data:image/png;base64,${png}`;
      await image.decode();
      const canvas = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
      const context = canvas.getContext("2d", { willReadFrequently: true });
      context.drawImage(image, 0, 0);
      return Array.from(context.getImageData(0, 0, 1, image.height).data);
    }, (await page.screenshot({ clip: column })).toString("base64"));
    let wallTop = -1;
    for (let y = 0; y < shades.length / 4; y++) {
      const [r, g, b] = shades.slice(y * 4, y * 4 + 3);
      if (Math.abs(r - 38) + Math.abs(g - 38) + Math.abs(b - 38) > 60) { wallTop = column.y + y; break; }
    }
    assert.ok(wallTop > 0, "the far wall shows in 3D");
    await page.mouse.move(column.x, wallTop + 4);
    await sleep(300);
    await page.mouse.down();
    for (let step = 1; step <= 8; step++) {
      await page.mouse.move(column.x, wallTop + 4 - step * 6);
      await sleep(40);
    }
    await page.mouse.up();
    await sleep(800);

    // The pen: a ring round the plan's top left corner, a stroke over the 3D view.
    const pen = { x: 1600 - 12 - 36, y: 12 + 20 };
    await page.mouse.click(pen.x, pen.y);
    await sleep(300);
    const corner = { x: room.left, y: room.top };
    await page.mouse.move(corner.x + 30, corner.y);
    await page.mouse.down();
    for (let step = 1; step <= 24; step++) {
      await page.mouse.move(corner.x + 30 * Math.cos(step / 24 * 2 * Math.PI), corner.y + 30 * Math.sin(step / 24 * 2 * Math.PI));
      await sleep(20);
    }
    await page.mouse.up();
    await page.mouse.move(middle.x - 60, 700);
    await page.mouse.down();
    for (let step = 1; step <= 12; step++) {
      await page.mouse.move(middle.x - 60 + step * 10, 700 + (step % 2) * 14);
      await sleep(20);
    }
    await page.mouse.up();
    await page.mouse.click(pen.x, pen.y);
    await sleep(800);
    const marked = await count({ x: 480, y: 0, width: 1120, height: 900 }, RED);
    assert.ok(marked.found > 100, `the marks show: ${JSON.stringify(marked)}`);
    await page.screenshot({ path: `build/home-planner-${name}-marked.png` });

    // What the model's `plan` sees: the box moved, the wall raised, both marks; and the picture.
    const listed = await prompt(LIST, 1);
    const shown3 = await count(listed.picture, RED);
    assert.ok(shown3.found > 100, `the picture with the question shows the marks: ${JSON.stringify(shown3)}`);
    const listing = listed.results[0];
    assert.match(listing, /test-plan\.json \(Test room\)/, listing);
    const boxAt = Number(listing.match(/i1 {2}Box {2}at (-?\d+),150/)?.[1]);
    const moved = 120 / perCm;
    assert.ok(Math.abs(boxAt - (200 + moved)) < moved * 0.3, `the box moved some ${moved.toFixed(0)} cm: ${listing}`);
    const raised = Number(listing.match(/w1 {2}0,0 -> 400,0 {2}400 long, (\d+) high/)?.[1]);
    assert.ok(raised > 260, `the far wall raised: ${listing}`);
    assert.match(listing, /m\d+ {2}plan, \d+ points/, listing);
    assert.match(listing, /m\d+ {2}3d, \d+ points/, listing);
    assert.match(listing, /i2 {2}Sofa {2}at \d+,\d+ {2}210 x 90 x 80 {2}rotation 0 kind="sofa"/, listing);

    // The fix through `plan`, and the new picture the model reads: no marks, the file reloaded.
    const fixed = await prompt(FIX, 3);
    assert.ok((await count(fixed.picture, RED)).found > 100, "the picture with the request shows the marks");
    assert.match(fixed.results[0], /w2: .*"height": 300/, fixed.results[0]);
    assert.match(fixed.results[0], /removed m\d+ m\d+/, fixed.results[0]);
    assert.match(fixed.results[0], /i3: \{"id": "i3", "name": "Chair", "kind": "chair"/, fixed.results[0]);
    const read = JSON.stringify(fixed.last.messages.slice(-2));
    const after = read.match(/data:image\/png;base64,[A-Za-z0-9+/=]+/)?.[0];
    assert.ok(after, `the new picture goes to the model as an image: ${read.slice(0, 300)}`);
    const unmarked = await count(after, RED);
    assert.ok(unmarked.found < 20, `the app reloaded the file: no marks in the new picture (${JSON.stringify(unmarked)})`);
    await page.screenshot({ path: `build/home-planner-${name}-fixed.png` });

    // W moves the 3D view while it has the keys; typed into the agent's field, it does not.
    const view = { x: 500, y: 470, width: 1080, height: 400 };
    const look = async () => `data:image/png;base64,${(await page.screenshot({ clip: view })).toString("base64")}`;
    // The share of pixels that two looks differ in.
    const changed = (a, b) => lab.evaluate(async ([a, b]) => {
      const pixels = async url => {
        const image = new Image();
        image.src = url;
        await image.decode();
        const canvas = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
        const context = canvas.getContext("2d", { willReadFrequently: true });
        context.drawImage(image, 0, 0);
        return context.getImageData(0, 0, image.width, image.height).data;
      };
      const [one, two] = await Promise.all([pixels(a), pixels(b)]);
      let differ = 0;
      for (let i = 0; i < one.length; i += 4) {
        if (Math.abs(one[i] - two[i]) + Math.abs(one[i + 1] - two[i + 1]) + Math.abs(one[i + 2] - two[i + 2]) > 40) differ++;
      }
      return differ / (one.length / 4);
    }, [a, b]);
    // The view once it has eased to a stop.
    const settled = async () => {
      let last = await look();
      for (let tries = 0; tries < 20; tries++) {
        await sleep(500);
        const now = await look();
        if (await changed(last, now) < 0.002) return now;
        last = now;
      }
      throw new Error("the 3D view never came to rest");
    };
    await page.mouse.click(1560, 880);
    const still = await settled();
    await page.keyboard.down("w");
    await sleep(900);
    await page.keyboard.up("w");
    const walked = await settled();
    const moved3d = await changed(still, walked);
    assert.ok(moved3d > 0.05, `W moves the 3D view: ${moved3d}`);
    await page.mouse.click(200, 872);
    const field = await settled();
    await page.keyboard.down("w");
    await sleep(900);
    await page.keyboard.up("w");
    await typeKeys(page, "asd");
    const kept = await changed(field, await settled());
    assert.ok(kept < 0.01, `keys typed into the agent's field leave the 3D view: ${kept}`);

    for (const { authorization, body } of requests) {
      assert.equal(authorization, `Bearer ${key}`);
      assert.ok(!body.includes(key), "no request's body holds the key");
    }
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
    assert.deepEqual(outside, [], `${name}: nothing leaves the page's origin`);
    console.log(`home-planner: ${name} passed (the app in ${shown.toFixed(1)} s; ${requests.length} model requests; ` +
      `the box moved to x ${boxAt}, the wall raised to ${raised} cm; W changed ${(moved3d * 100).toFixed(0)}% of the 3D view, ` +
      `typing ${(kept * 100).toFixed(1)}%; ${others.length} others: ${others.join(", ")})`);
  } catch (error) {
    await browser.contexts()[0]?.pages()[0]?.screenshot({ path: `build/home-planner-failed-${name}.png` }).catch(() => {});
    const state = await browser.contexts()[0]?.pages()[0]?.evaluate(() => ({ status: document.documentElement.dataset.dollyStatus,
      boot: document.querySelector("#bootstrap-log")?.textContent.slice(-600), gpu: window.__dolly?.gpu && { active: __dolly.gpu.active, ...__dolly.gpu.stats } })).catch(() => null);
    console.log(`${name}: the page ${JSON.stringify(state)}; its last words:\n${said.slice(-30).join("\n")}`);
    throw error;
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
