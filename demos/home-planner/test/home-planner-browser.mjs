// The home planner on gpu@0, on a real adapter, in Chrome on the private X display DISPLAY names
// (docs/gpu.md): Pi in its own terminal on the left, the plan above the 3D view on the right. In Pi,
// /login openrouter takes the key, pasted as a person pastes it, and /model's picker chooses Claude
// from Pi's own catalog, though OpenRouter would list no model for the key (as it did for the
// owner's); the model is this test's: the page relays OpenRouter's origin to this test's server
// (docs/http.md), so no request leaves, and the test answers as OpenRouter's chat completions do.
// - Asked to open the plan, the model calls Pi's upload tool, and the plan the test gives the page's
//   dialog is shown.
// - The person moves the box in the plan, shuts a door with a click and marks both views with the
//   pen; the model's `plan` sees all of it, and the picture that went with the question shows the
//   marks. "undo" takes the next edit back. The left button moves the box in 3D.
// - Asked to fix the marks, the model sees the box where it went, raises a wall, adds a chair and
//   takes the marks away with `plan`, then reads a new picture (`plan shot`): the app has reloaded
//   the file.
// - A real model, from a catalog's server (the test's), shows in 3D; a shop's, Draco and WebP, is
//   made plain. Files saves the plan as it is by then.
// - `plan render` brings Blender into the session and covers the 3D view with its picture, the 3D
//   view's frames going on meanwhile; Back to 3D shows the view, which the right button turns.
// Usage: node demos/home-planner/test/home-planner-browser.mjs
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { routeAttributes } from "../../../test/browser.mjs";
import { acceptDownload, delay as sleep, demoTest } from "../../browser.mjs";

// Keys as a person types them, a little apart: Godot takes each key's text from the page.
async function typeKeys(page, text) {
  for (const character of text) {
    await page.keyboard.type(character);
    await sleep(15);
  }
}

const key = "sk-or-v1-home-planner-test-placeholder";
const OPEN = "Open my plan.", LIST = "What is in the plan?", FIX = "Fix what I marked.", REAL = "Show a real model.",
  SHOP = "Bring the shop's chair.", OUTSIDE = "Show the house from outside.";

// A real model as a catalog's server has one: a glTF cube 80 cm wide standing on the floor, its
// texture a magenta JPEG, each file pinned in the catalog by its SHA-256 (which the app checks).
function cubeModel() {
  const positions = [], normals = [], uvs = [], indices = [];
  for (const normal of [[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]]) {
    const u = normal[1] === 0 ? [normal[2], 0, -normal[0]] : [1, 0, 0];
    const v = [normal[1] * u[2] - normal[2] * u[1], normal[2] * u[0] - normal[0] * u[2], normal[0] * u[1] - normal[1] * u[0]];
    const first = positions.length / 3;
    for (const [a, b] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
      positions.push(...[0, 1, 2].map(axis => 0.4 * (normal[axis] + a * u[axis] + b * v[axis]) + (axis === 1 ? 0.4 : 0)));
      normals.push(...normal);
      uvs.push((a + 1) / 2, (b + 1) / 2);
    }
    indices.push(first, first + 1, first + 2, first, first + 2, first + 3);
  }
  const parts = [new Float32Array(positions), new Float32Array(normals), new Float32Array(uvs), new Uint16Array(indices)];
  const bin = Buffer.concat(parts.map(part => Buffer.from(part.buffer)));
  let offset = 0;
  const views = parts.map(part => { const view = { buffer: 0, byteOffset: offset, byteLength: part.byteLength }; offset += part.byteLength; return view; });
  const gltf = JSON.stringify({ asset: { version: "2.0" }, scene: 0, scenes: [{ nodes: [0] }], nodes: [{ mesh: 0, name: "Cube" }],
    meshes: [{ primitives: [{ attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices: 3, material: 0 }] }],
    materials: [{ pbrMetallicRoughness: { baseColorTexture: { index: 0 }, metallicFactor: 0 }, doubleSided: true }],
    textures: [{ source: 0 }], images: [{ uri: "textures/cube.jpg", mimeType: "image/jpeg" }],
    buffers: [{ uri: "cube.bin", byteLength: bin.length }], bufferViews: views,
    accessors: [{ bufferView: 0, componentType: 5126, count: 24, type: "VEC3", min: [-0.4, 0, -0.4], max: [0.4, 0.8, 0.4] },
      { bufferView: 1, componentType: 5126, count: 24, type: "VEC3" }, { bufferView: 2, componentType: 5126, count: 24, type: "VEC2" },
      { bufferView: 3, componentType: 5123, count: 36, type: "SCALAR" }] });
  const jpeg = Buffer.from("/9j/4AAQSkZJRgABAgAAAQABAAD//gARTGF2YzU4LjEzNC4xMDAA/9sAQwAIBAQEBAQFBQUFBQUGBgYGBgYGBgYGBgYGBwcHCAgIBwcHBgYHBwgICAgJCQkICAgICQkKCgoMDAsLDg4OEREU/8QASwABAQAAAAAAAAAAAAAAAAAAAAUBAQAAAAAAAAAAAAAAAAAAAAcQAQAAAAAAAAAAAAAAAAAAAAARAQAAAAAAAAAAAAAAAAAAAAD/wAARCAAIAAgDASIAAhEAAxEA/9oADAMBAAIRAxEAPwCQAVDW/9k=", "base64");
  const files = new Map([["cube.gltf", Buffer.from(gltf)], ["cube.bin", bin], ["textures/cube.jpg", jpeg]]);
  const pinned = ([path, bytes]) => ({ path, url: `https://dl.polyhaven.org/file/test/${path}`,
    sha256: createHash("sha256").update(bytes).digest("hex"), bytes: bytes.length });
  // A shop's model as IKEA's are: a cube whose mesh Draco compressed, its texture a green WebP.
  const shop = Buffer.from("Z2xURgIAAADcBQAA2AQAAEpTT057ImFzc2V0Ijp7InZlcnNpb24iOiIyLjAiLCJnZW5lcmF0b3IiOiJkcmFjb19kZWNvZGVyIn0sInNjZW5lcyI6W3sibm9kZXMiOlswXX1dLCJzY2VuZSI6MCwibm9kZXMiOlt7Im5hbWUiOiJDdWJlIiwibWVzaCI6MH1dLCJtZXNoZXMiOlt7Im5hbWUiOiJDdWJlIiwicHJpbWl0aXZlcyI6W3siYXR0cmlidXRlcyI6eyJOT1JNQUwiOjIsIlBPU0lUSU9OIjoxLCJURVhDT09SRF8wIjozfSwiaW5kaWNlcyI6MCwibW9kZSI6NCwibWF0ZXJpYWwiOjAsImV4dGVuc2lvbnMiOnsiS0hSX2RyYWNvX21lc2hfY29tcHJlc3Npb24iOnsiYnVmZmVyVmlldyI6MCwiYXR0cmlidXRlcyI6eyJOT1JNQUwiOjAsIlBPU0lUSU9OIjoxLCJURVhDT09SRF8wIjoyfX19fV19XSwiYWNjZXNzb3JzIjpbeyJjb21wb25lbnRUeXBlIjo1MTIxLCJjb3VudCI6MzYsInR5cGUiOiJTQ0FMQVIifSx7ImNvbXBvbmVudFR5cGUiOjUxMjYsImNvdW50IjoyNCwibWF4IjpbMC4yNSwwLjI1LDAuMjVdLCJtaW4iOlstMC4yNSwtMC4yNSwtMC4yNV0sInR5cGUiOiJWRUMzIn0seyJjb21wb25lbnRUeXBlIjo1MTI2LCJjb3VudCI6MjQsInR5cGUiOiJWRUMzIn0seyJjb21wb25lbnRUeXBlIjo1MTI2LCJjb3VudCI6MjQsInR5cGUiOiJWRUMyIn1dLCJtYXRlcmlhbHMiOlt7InBick1ldGFsbGljUm91Z2huZXNzIjp7ImJhc2VDb2xvckZhY3RvciI6WzEsMSwxLDFdLCJtZXRhbGxpY0ZhY3RvciI6MCwicm91Z2huZXNzRmFjdG9yIjowLjUsImJhc2VDb2xvclRleHR1cmUiOnsiaW5kZXgiOjB9fSwiZW1pc3NpdmVGYWN0b3IiOlswLDAsMF0sImFscGhhTW9kZSI6Ik9QQVFVRSIsIm5hbWUiOiJHcmVlbiIsImRvdWJsZVNpZGVkIjp0cnVlfV0sImJ1ZmZlclZpZXdzIjpbeyJidWZmZXIiOjAsImJ5dGVPZmZzZXQiOjAsImJ5dGVMZW5ndGgiOjE5Mn0seyJidWZmZXIiOjAsImJ5dGVPZmZzZXQiOjE5MiwiYnl0ZUxlbmd0aCI6Mzh9XSwiYnVmZmVycyI6W3siYnl0ZUxlbmd0aCI6MjMyfV0sImV4dGVuc2lvbnNSZXF1aXJlZCI6WyJLSFJfZHJhY29fbWVzaF9jb21wcmVzc2lvbiIsIkVYVF90ZXh0dXJlX3dlYnAiXSwiZXh0ZW5zaW9uc1VzZWQiOlsiS0hSX2RyYWNvX21lc2hfY29tcHJlc3Npb24iLCJFWFRfdGV4dHVyZV93ZWJwIl0sImltYWdlcyI6W3siYnVmZmVyVmlldyI6MSwibWltZVR5cGUiOiJpbWFnZS93ZWJwIn1dLCJ0ZXh0dXJlcyI6W3siZXh0ZW5zaW9ucyI6eyJFWFRfdGV4dHVyZV93ZWJwIjp7InNvdXJjZSI6MH19fV196AAAAEJJTgBEUkFDTwICAQEAAAAIDAILAAADb7UUAQEQVQTXU/ZGnAQEedhZA/8AAAEBAAABAAEACQMAAQIBAwkCAAICAQEJAwAAAwEBAQADAwEYASgDAMCyMSKEAkAAAAAA/wcAAAAAgL4AAIC+AACAvgAAAD8LBQEBAAsDuS0lCRslCQTdsB+8AP4P4H8AECoADAAAAAECwEAAAAAA/wMAAAAAAD4AAAAAAACAPwoGAwEBAQEBQAEA/wAAAH8AAAD/AqFBCABSSUZGHgAAAFdFQlBWUDhMEQAAAC8HwAEAB1DggvSn/4GI6H8AAAAA", "base64");
  const catalog = JSON.stringify({ models: [{ id: "test_cube", name: "Test cube", category: "box", size: [80, 80, 80],
    licence: "CC0-1.0", author: "The test", source: "https://dl.polyhaven.org/file/test/", files: [...files].map(pinned) },
  { id: "test_shop", name: "Test shop chair", category: "chair", size: [50, 50, 50], licence: "CC0-1.0", author: "The test",
    source: "https://dl.polyhaven.org/file/test/", files: [pinned(["shop.glb", shop])] }] });
  return { files, catalog, served: new Map([...files, ["shop.glb", shop]]) };
}
const MODEL = cubeModel();

const plan = {
  name: "Test room",
  walls: [
    { id: "w1", from: [0, 0], to: [400, 0], height: 250, thickness: 10 },
    { id: "w2", from: [400, 0], to: [400, 300], height: 250, thickness: 10 },
    { id: "w3", from: [400, 300], to: [0, 300], height: 250, thickness: 10 },
    { id: "w4", from: [0, 300], to: [0, 0], height: 250, thickness: 10 },
  ],
  openings: [{ id: "o1", type: "door", wall: "w4", at: 150, width: 80, height: 205, sill: 0 },
    { id: "o2", type: "window", wall: "w2", at: 150, width: 120, height: 120, sill: 90 },
    { id: "o3", type: "door", wall: "w1", at: 280, width: 150, height: 205, sill: 0, sliding: true, leaves: 3, open: false }],
  rooms: [{ id: "r1", name: "Room", points: [[0, 0], [400, 0], [400, 300], [0, 300]] }],
  items: [{ id: "i1", name: "Box", at: [200, 150], size: [80, 80, 80], rotation: 0 }],
  notes: [], marks: [],
};

// Requests and answers as OpenRouter's chat completions have them.
const CHAT = "/fixture/openrouter/openrouter.ai/api/v1/chat/completions";
const parts = content => typeof content === "string" ? [{ type: "text", text: content }] : content ?? [];
const textOf = content => parts(content).map(part => part.text ?? "").join("");
const imagesOf = content => parts(content).filter(part => part.type === "image_url").map(part => part.image_url.url);
const lastPrompt = payload => payload.messages.findLastIndex(message => message.role === "user" &&
  [OPEN, LIST, FIX, REAL, SHOP, OUTSIDE].some(said => textOf(message.content).startsWith(said)));
const lastSaid = payload => textOf(payload.messages[lastPrompt(payload)]?.content ?? "");
const toolResults = payload => payload.messages.slice(lastPrompt(payload) + 1).filter(message => message.role === "tool").map(message => textOf(message.content));

// The model's next call for what the person said last, one after another, then a word.
function next(payload) {
  const said = lastSaid(payload), results = toolResults(payload);
  const steps = said.startsWith(OPEN) ? [["upload", { reason: "Your plan", path: "test-plan.json" }]]
    : said.startsWith(LIST) ? [["bash", { command: "plan" }]]
    : said.startsWith(REAL) ? [["write", { path: "/home/dolly/items/catalog.json", content: MODEL.catalog }],
      ["bash", { command: "plan add item model=test_cube at=200,150" }]]
    : said.startsWith(SHOP) ? [["bash", { command: "models get test_shop; grep -c KHR_draco_mesh_compression /home/dolly/.cache/models/test_shop/shop.glb; grep -c EXT_texture_webp /home/dolly/.cache/models/test_shop/shop.glb; models get ikea_rosentorp; grep -c KHR_draco_mesh_compression /home/dolly/.cache/models/ikea_rosentorp/ikea/80569998-mini.glb" }]]
    : said.startsWith(OUTSIDE) ? [["bash", { command: "plan set w4 finish=#2060e0 && plan render from=620,150,150 to=200,150,120 quality=draft" }]]
    : [["bash", { command: "plan | grep Box && plan set w2 height=300 && plan rm marks && plan add chair at=330,60" }], ["bash", { command: "plan shot" }],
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

const requests = [], others = [];
let uploaded;
const planUploaded = new Promise(resolve => { uploaded = resolve; });
const server = {
  async handle(request, response, path, headers) {
    if (path.startsWith("/fixture/") && path !== CHAT) {
      others.push(`${request.method} ${path}`);
      // The models a key may use, as OpenRouter lists them for the owner's key on 11 December:
      // none of Pi's. Pi narrowing its catalog to this list leaves no model at all.
      if (path === "/fixture/openrouter/openrouter.ai/api/v1/models/user") {
        response.writeHead(200, { ...headers, "content-type": "application/json" });
        response.end(JSON.stringify({ data: [] }));
        return true;
      }
      const modelFile = MODEL.served.get(path.replace("/fixture/models/dl.polyhaven.org/file/test/", ""));
      if (modelFile) {
        response.writeHead(200, { ...headers, "content-type": "application/octet-stream" });
        response.end(modelFile);
        return true;
      }
      response.writeHead(404, headers);
      response.end();
      return true;
    }
    if (path !== CHAT || request.method !== "POST") return false;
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
};

await demoTest("home-planner", { image: "home-planner", webgpu: "window", timeout: 600_000, server }, async ({ server, open }) => {
  const outside = [], errors = [];
  let lab; // the test's own pixel work runs in a page of its own, whose busy main thread is not the app's
  const { page } = await open({ prompt: null, viewport: { width: 1600, height: 900 }, setup: async page => {
    lab = await page.context().browser().newPage();
    await routeAttributes(page, { relays: [
      { origin: "https://openrouter.ai", through: `${server.origin}/fixture/openrouter/`, credentialHeaders: ["authorization"] },
      { origin: "https://pi.dev", through: `${server.origin}/fixture/pi/` },
      { origin: "https://dl.polyhaven.org", through: `${server.origin}/fixture/models/` },
    ] });
    page.on("pageerror", error => errors.push(error.message));
    page.on("console", message => { if (message.text().startsWith("Dolly GPU:")) errors.push(message.text()); });
    page.on("request", request => {
      const url = new URL(request.url());
      if (!["blob:", "data:"].includes(url.protocol) && url.origin !== server.origin) outside.push(request.url());
    });
  } });
  const until = async (predicate, what, timeout = 180_000) => {
    for (const end = Date.now() + timeout; !await predicate();) {
      if (Date.now() > end) {
        await page.screenshot({ path: "build/home-planner-failed.png" });
        throw new Error(`${what} never came (build/home-planner-failed.png)`);
      }
      await sleep(250);
    }
  };
  // Pixels of a part of the page (or of an image's data URL) that a test of their colour picks.
  async function count(source, test) {
    const url = typeof source === "string" ? source : `data:image/png;base64,${(await page.screenshot({ clip: source })).toString("base64")}`;
    return lab.evaluate(async ([url, test]) => {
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
    }, [url, test]);
  }
  // The pen's red, the walls' light colour, the cube's magenta, and anything but the ground.
  const RED = "r > 200 && g < 110 && b < 90", WALL = "r > 215 && g > 210 && b > 195", MAGENTA = "r > 110 && g < 80 && b > 110 && Math.abs(r - b) < 70",
    SOMETHING = "Math.abs(r - 38) + Math.abs(g - 38) + Math.abs(b - 38) > 60";

  await page.waitForFunction(() => window.__dolly?.gpu?.active, null, { polling: 250, timeout: 180_000 });
  // The three panes: Pi's terminal on the left, its words on Dolly's ground, the example plan's
  // walls on the right above, its 3D view under it.
  const left = { x: 20, y: 20, width: 380, height: 860 };
  await until(async () => (await count(left, "r > 150 && g > 140 && b > 120")).found > 200, "Pi's words in its pane");
  assert.ok((await count(left, "r < 40 && g < 40 && b < 40")).share > 0.8, "Pi's pane on the left");
  await until(async () => (await count({ x: 520, y: 20, width: 1060, height: 400 }, WALL)).found > 500, "the plan's walls above on the right");
  await until(async () => (await count({ x: 520, y: 480, width: 1060, height: 380 }, SOMETHING)).share > 0.05, "the 3D view below on the right");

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
  // Pi's pane once it has drawn what a key brought: the same for a second and a half (a loaded
  // machine is slow to draw Pi's choices).
  const paneLook = async () => `data:image/png;base64,${(await page.screenshot({ clip: { x: 0, y: 0, width: 460, height: 900 } })).toString("base64")}`;
  const paneSettled = async () => {
    await sleep(1500);
    let last = await paneLook(), same = 0;
    for (let tries = 0; tries < 60 && same < 3; tries++) {
      await sleep(500);
      const now = await paneLook();
      same = await changed(last, now) < 0.0005 ? same + 1 : 0;
      last = now;
    }
  };
  // The person's words into Pi's pane, which a click gives the keys; Pi's own /login and /model.
  const pane = { x: 220, y: 450 };
  const say = async text => {
    await page.mouse.click(pane.x, pane.y);
    await sleep(300);
    await typeKeys(page, text);
    await sleep(500);
    // A command's completions close first, so that Enter sends what was typed.
    if (text.startsWith("/")) {
      await page.keyboard.press("Escape");
      await sleep(300);
    }
    await page.keyboard.press("Enter");
  };
  // The person's paste: the key on the clipboard, then
  // Ctrl+Shift+V, which the browser makes a paste event for the page.
  const paste = async text => {
    await page.mouse.click(pane.x, pane.y);
    await page.evaluate(text => navigator.clipboard.writeText(text), text);
    await page.keyboard.press("Control+Shift+V");
  };
  await say("/login openrouter");
  await paneSettled();
  // Its methods: OpenRouter's sign-in, then an API key, pasted.
  await page.keyboard.press("ArrowDown");
  await sleep(300);
  await page.keyboard.press("Enter");
  await paneSettled();
  await paste(key);
  await sleep(500);
  await page.keyboard.press("Enter");
  await paneSettled();
  // /model's picker lists the models of the providers signed in to: Sonnet 5.5 among them.
  await say("/model");
  await paneSettled();
  await typeKeys(page, "sonnet-5.5");
  await paneSettled();
  await page.keyboard.press("Enter");
  await paneSettled();
  // Pi keeps its own catalog, whatever OpenRouter lists for a key: it never asks.
  assert.ok(!others.some(line => line.includes("/models/user")), `Pi asks OpenRouter for no key's model list: ${others}`);
  const prompt = async (text, calls, timeout) => {
    const before = requests.length;
    await say(text);
    await until(async () => requests.length >= before + calls + 1, `the model's last request after "${text}"`, timeout);
    const first = requests[before].payload;
    assert.ok(lastSaid(first).startsWith(text), `the person's words reach the model whole: ${lastSaid(first)}`);
    const pictures = imagesOf(first.messages[lastPrompt(first)].content);
    assert.equal(pictures.length, 1, "a picture of both views goes with the words");
    await sleep(1500);
    return { picture: pictures[0], said: lastSaid(first), results: toolResults(requests.at(-1).payload), last: requests.at(-1).payload };
  };

  // The plan, by Pi's upload tool and the page's dialog.
  const before = requests.length;
  await say(OPEN);
  uploaded();
  await page.locator("#file-upload[open]").waitFor({ timeout: 180_000 });
  await page.locator("#file-upload input").setInputFiles({ name: "test-plan.json", mimeType: "application/json",
    buffer: Buffer.from(JSON.stringify(plan, null, 2)) });
  await until(async () => requests.length >= before + 2, "the model's request after the upload");
  assert.equal(requests[before].payload.model, "anthropic/claude-sonnet-5.5", "the model /model chose answers");
  assert.match(toolResults(requests.at(-1).payload)[0], /test-plan\.json/, "the plan is uploaded");
  // The test room's walls, framed in the plan's pane: their box on the screen, the same twice
  // (the example's, 715 by 515, has nearly its shape).
  let room, last;
  const walls = async () => lab.evaluate(async png => {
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
  await until(async () => {
    last = room;
    room = await walls();
    // 410 by 310 centimetres, the walls' outer edges.
    return room.right > room.left && Math.abs((room.right - room.left) / (room.bottom - room.top) - 410 / 310) < 0.03 &&
      JSON.stringify(room) === JSON.stringify(last);
  }, "the uploaded plan in the plan's pane", 30_000);
  const perCm = (room.right - room.left) / 410;
  const middle = { x: (room.left + room.right) / 2, y: (room.top + room.bottom) / 2 };

  // The box, dragged 120 pixels to the right, turned a notch of the wheel while held, nudged.
  await page.mouse.move(middle.x, middle.y);
  await page.mouse.down();
  for (let step = 1; step <= 12; step++) {
    await page.mouse.move(middle.x + step * 10, middle.y);
    await sleep(30);
  }
  await page.mouse.wheel(0, -100);
  await sleep(300);
  await page.mouse.up();
  // Shift and an arrow nudge it ten centimetres down the plan.
  await page.keyboard.press("Shift+ArrowDown");
  await sleep(800);
  // A click on the door (o1, on w4 at 150) shuts it.
  const door = { x: room.left + 5 * perCm, y: room.top + 155 * perCm };
  await page.mouse.click(door.x, door.y);
  await sleep(800);

  // The pen, its first colour red: a ring round the plan's top left corner, a stroke over the 3D view.
  const pen = { x: 1600 - 12 - 40, y: 12 + 20 };
  await page.mouse.click(pen.x, pen.y);
  await sleep(300);
  await page.mouse.move(room.left + 30, room.top);
  await page.mouse.down();
  for (let step = 1; step <= 24; step++) {
    await page.mouse.move(room.left + 30 * Math.cos(step / 24 * 2 * Math.PI), room.top + 30 * Math.sin(step / 24 * 2 * Math.PI));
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

  // What the model's `plan` sees: the box moved, the marks in their colours; and the picture.
  const listed = await prompt(LIST, 1);
  // The words that went with it name the marks by their colours.
  assert.match(listed.said, /my pen marks: m\d+ red, m\d+ red/, listed.said);
  const shown3 = await count(listed.picture, RED);
  assert.ok(shown3.found > 100, `the picture with the question shows the marks: ${JSON.stringify(shown3)}`);
  const listing = listed.results[0];
  assert.match(listing, /test-plan\.json \(Test room\)/, listing);
  const boxAt = Number(listing.match(/i1 {2}Box {2}at (-?\d+),160 {2}80 x 80 x 80 {2}rotation 345/)?.[1]);
  const moved = 120 / perCm;
  assert.ok(Math.abs(boxAt - (200 + moved)) < moved * 0.3, `the box moved some ${moved.toFixed(0)} cm: ${listing}`);
  assert.match(listing, /m\d+ {2}red, plan, \d+ points/, listing);
  assert.match(listing, /m\d+ {2}red, 3d, \d+ points/, listing);
  assert.match(listing, /o1 {2}door on w4 .* open=false/, listing);
  // The door opened by another click, then "undo" said to Pi, as Ctrl+Z would: the plan is what it was.
  await page.mouse.click(door.x, door.y);
  await until(async () => /o1 {2}door on w4 .* open=true/.test((await prompt(LIST, 1)).results[0]), "the door open in the plan", 30_000);
  await say("undo");
  await until(async () => (await prompt(LIST, 1)).results[0] === listing, "the plan as it was before the edit undone", 30_000);

  // The box moved in 3D with the left button: where it is, by what changes when it is chosen in
  // the plan (nothing chosen, then the box); the lower half of that, under its name.
  await page.mouse.click(room.left + (room.right - room.left) * 0.9, room.top + (room.bottom - room.top) * 0.12);
  const plain = await settled();
  await page.mouse.click(middle.x + 120, middle.y);
  const chosen = await settled();
  const box3d = await lab.evaluate(async ([a, b]) => {
    const pixels = async url => {
      const image = new Image();
      image.src = url;
      await image.decode();
      const canvas = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
      const context = canvas.getContext("2d", { willReadFrequently: true });
      context.drawImage(image, 0, 0);
      return [context.getImageData(0, 0, image.width, image.height).data, image.width];
    };
    const [[one, width], [two]] = await Promise.all([pixels(a), pixels(b)]);
    const differ = [];
    for (let i = 0; i < one.length; i += 4) {
      if (Math.abs(one[i] - two[i]) + Math.abs(one[i + 1] - two[i + 1]) + Math.abs(one[i + 2] - two[i + 2]) > 40) differ.push([(i / 4) % width, Math.floor(i / 4 / width)]);
    }
    const ys = differ.map(([, y]) => y);
    const half = (Math.min(...ys) + Math.max(...ys)) / 2;
    const lower = differ.filter(([, y]) => y >= half);
    return { found: differ.length, x: lower.reduce((sum, [x]) => sum + x, 0) / lower.length, y: lower.reduce((sum, [, y]) => sum + y, 0) / lower.length };
  }, [plain, chosen]);
  assert.ok(box3d.found > 200, `the box chosen shows in 3D: ${JSON.stringify(box3d)}`);
  const grab = { x: view.x + box3d.x, y: view.y + box3d.y };
  await page.mouse.move(grab.x, grab.y);
  await sleep(300);
  await page.mouse.down();
  for (let step = 1; step <= 12; step++) {
    await page.mouse.move(grab.x + step * 5, grab.y);
    await sleep(30);
  }
  await page.mouse.up();
  await sleep(800);

  // The fix through `plan`, and the new picture the model reads: no marks, the file reloaded.
  const fixed = await prompt(FIX, 3);
  const box3dAt = Number(fixed.results[0].match(/i1 {2}Box {2}at (-?\d+),/)?.[1]);
  assert.ok(Math.abs(box3dAt - boxAt) > 20, `the box moved in 3D, from ${boxAt}: ${fixed.results[0]}`);
  assert.ok((await count(fixed.picture, RED)).found > 100, "the picture with the request shows the marks");
  assert.match(fixed.results[0], /w2: .*"height": 300/, fixed.results[0]);
  assert.match(fixed.results[0], /removed m\d+ m\d+/, fixed.results[0]);
  assert.match(fixed.results[0], /i2: \{"id": "i2", "name": "Chair", "kind": "chair"/, fixed.results[0]);
  const read = fixed.last.messages.slice(-2);
  const after = read.flatMap(message => message.role === "user" ? imagesOf(message.content) : [])[0];
  assert.ok(after, `the new picture goes to the model as an image: ${JSON.stringify(read).slice(0, 300)}`);
  const unmarked = await count(after, RED);
  assert.ok(unmarked.found < 20, `the app reloaded the file: no marks in the new picture (${JSON.stringify(unmarked)})`);

  // A real model: the model writes the person's own catalog, a piece names its cube, and the app
  // brings the cube's files from the catalog's server, checks them, turns its JPEG into PNG and
  // shows the cube in 3D, magenta as its texture.
  const real = await prompt(REAL, 2);
  assert.match(real.results[1], /"model": "test_cube".*"size": \[80, 80, 80\]/, real.results[1]);
  await until(async () => (await count(view, MAGENTA)).found > 300, "the real model in the 3D view");
  for (const file of MODEL.files.keys()) {
    assert.ok(others.includes(`GET /fixture/models/dl.polyhaven.org/file/test/${file}`), `the app brought ${file}: ${others}`);
  }
  // A shop's model (Draco and WebP, as IKEA's): `models get` brings it, makes its texture PNG and has
  // the draco package, installed then, decode its mesh: neither extension is left in the file. And
  // one of IKEA's, which the package carries, decoded the same way.
  const shopped = await prompt(SHOP, 1, 300_000);
  assert.match(shopped.results[0], /test_shop\/shop\.glb\s+0\s+0\s+\S*ikea_rosentorp\/ikea\/80569998-mini\.glb\s+0\b/, shopped.results[0]);
  assert.ok(others.includes("GET /fixture/models/dl.polyhaven.org/file/test/shop.glb"), `the app brought shop.glb: ${others}`);

  // Files: the plan's line, the newest, under the Upload line; its Save offers the file as it is now.
  await page.mouse.click(1600 - 12 - 80 - 6 - 80 - 6 - 40, 32);
  await sleep(1500);
  const saved = await acceptDownload(page, () => page.mouse.click(1600 - 12 - 80 - 6 - 320 + 8 + 304 - 22, 58 + 6 + 26 + 12));
  const file = JSON.parse(await readFile(await saved.path(), "utf8"));
  assert.deepEqual([file.name, file.items.map(({ name }) => name), file.marks], ["Test room", ["Box", "Chair", "Test cube"], []]);
  assert.equal(file.openings.find(({ id }) => id === "o1").open, false, "the door clicked is shut in the saved plan");
  await page.mouse.click(1600 - 12 - 80 - 6 - 80 - 6 - 40, 32);
  await sleep(800);

  // From outside, under the walls' tops, Blender's picture (a draft, at half the samples): the test
  // room's east wall whole, its outside face plain, and its window a pane of glass in its frame, the
  // far wall (made blue) and the cube seen through it. While it renders, the 3D view draws on: its
  // frames reach the page all along (a background Blender's GPU scope once covered them until it quit).
  const scene = await settled();
  let frames = -1, framed = Date.now(), withoutFrames = 0;
  const rendering = prompt(OUTSIDE, 1, 300_000);
  rendering.catch(() => {}); // awaited below, once the picture shows
  await until(async () => {
    const now = await page.evaluate(() => __dolly.gpu.stats.frames);
    if (now !== frames) { frames = now; framed = Date.now(); }
    withoutFrames = Math.max(withoutFrames, Date.now() - framed);
    return await changed(scene, await look()) > 0.3;
  }, "Blender's picture over the 3D view", 300_000);
  assert.ok(withoutFrames < 5000, `the 3D view's frames stopped for ${(withoutFrames / 1000).toFixed(1)} s while Blender rendered`);
  assert.match((await rendering).results[0], /render: scene in [\d.]+ s, Cycles in [\d.]+ s, 1280x\d+, 32 samples/);
  const WALL_BLUE = "b > 110 && b > r + 50 && b > g + 20";
  const band = (from, to) => ({ x: view.x + view.width * from, y: view.y + view.height * 0.3, width: view.width * (to - from), height: view.height * 0.3 });
  const wallSide = await count(band(0.18, 0.31), WALL_BLUE), windowMiddle = await count(band(0.43, 0.57), WALL_BLUE);
  assert.ok(wallSide.share < 0.1 && windowMiddle.share > 0.3, `from outside the wall stands, its window glass: ${JSON.stringify(wallSide)} ${JSON.stringify(windowMiddle)}`);
  const cube = await count(view, MAGENTA);
  assert.ok(cube.found > 300, `the cube in its texture in Blender's picture: ${JSON.stringify(cube)}`);
  // Back to 3D, at the picture's bottom right; the right button on nothing turns the view.
  await page.mouse.click(1600 - 10 - 30, 900 - 10 - 18);
  await sleep(1500);
  const back = await settled();
  const again = await changed(scene, back); // but for the wall made blue
  assert.ok(again < 0.15, `Back to 3D shows the 3D view again: ${again}`);
  await page.mouse.move(view.x + 20, view.y + 20);
  await page.mouse.down({ button: "right" });
  for (let step = 1; step <= 10; step++) { await page.mouse.move(view.x + 20 + step * 12, view.y + 20); await sleep(30); }
  await page.mouse.up({ button: "right" });
  const turned = await changed(back, await settled());
  assert.ok(turned > 0.05, `the right button turns the 3D view: ${turned}`);
  console.log(`home-planner: the 3D view without a new frame for ${withoutFrames} ms at most while Blender rendered; in its picture blue is ` +
    `${wallSide.share.toFixed(3)} of the wall, ${windowMiddle.share.toFixed(3)} of the window, the cube ${cube.found} pixels; back in 3D ${again.toFixed(3)} differs, turned ${turned.toFixed(3)}`);

  assert.match(JSON.stringify(requests.at(-1).payload.messages[0]), /home-planner[\s\S]*What you can do in the home planner/, "the home-planner skill in Pi's context");
  for (const { authorization, body } of requests) {
    assert.equal(authorization, `Bearer ${key}`);
    assert.ok(!body.includes(key), "no request's body holds the key");
  }
  assert.deepEqual(errors, [], "no WebGPU or page errors");
  assert.deepEqual(outside, [], "nothing leaves the page's origin");
});
