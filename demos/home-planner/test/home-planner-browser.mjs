// The home planner on gpu@0, on a real adapter, on the private X display DISPLAY names: Chrome
// on Vulkan, or the installed Firefox (docs/gpu.md). The app fills the page: Pi in its own
// terminal on the left, the plan above the 3D view on the right. In Pi, /login openrouter takes
// the key, pasted as a person pastes it, and /model's picker chooses Claude from Pi's own catalog, though OpenRouter would list no model
// for the key (as it did for the owner's); the model is this test's: the page relays OpenRouter's origin
// to this test's server (docs/http.md), so no request leaves, and the test answers as OpenRouter's
// chat completions do, which Pi asks for Claude (the planner's models.json). Asked to open the plan, the model calls Pi's upload tool, and the plan the
// test gives the page's dialog is shown.
// Then the person: a notch of the wheel zooms the plan by about a tenth, a drag moves the box in
// the plan, a sofa dragged from the Objects view lands
// on the floor, the pen draws on both views, fast and slowly, in red and blue. Asked what is in the plan, the
// model's `plan` sees all of it, and the picture that went with the question shows the marks. The
// left button moves the box in 3D. Asked to fix the marks, the model sees the box where it went,
// raises a wall, adds a chair and takes the marks away with `plan`, then reads a new picture
// (`plan shot`): the app has reloaded the file. The eraser takes one of two new strokes, Clear all
// the other. In 3D the left button on nothing leaves the view, the right one turns it, W moves it
// while it has the keys, E and Q raise and lower the eye and back; the person's floor photo from
// the Tiles view laid on the floor shows in 3D; a click on a door shuts it and another opens it;
// typing in Pi's pane does not.
// Files shows another plan and offers one to save; a plant from Objects let go on the 3D view's
// floor is in what `plan` lists. A real model, from a catalog's server (the test's), shows in 3D,
// and clicked in Objects shows its card, turning, whose Add to plan places another; Render
// brings Blender into the session and covers the 3D view with its picture, the busy line showing
// meanwhile; a click leaves the picture, the pen draws on it, and Back to 3D asks before closing
// it; a second render cancelled on the busy line leaves no picture and no Blender running.
// Blender then makes a washing machine to measure. A shop's GLB of a chair, uploaded, becomes one of the person's own
// models at the shop's size, and shows in 3D; a sofa known from photos is made to measure, green.
// Asked for the room as one stands in it, the model renders a camera at eye level at the final
// quality: the picture fills the 3D view, the floor material of the person's own catalog on the
// floor, the blue finish the model gave three walls on them.
// Usage: [DOLLY_BROWSER=firefox] node demos/home-planner/test/home-planner-browser.mjs
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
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
const OPEN = "Open my plan.", LIST = "What is in the plan?", FIX = "Fix what I marked.", REAL = "Show a real model.",
  MADE = "Make a washing machine.", MINE = "Add the chair I may buy.", SEEN = "Make the sofa in my photos.",
  STAND = "Show me the room as I would stand in it.", PROCS = "Which programs run?",
  HOW = "How does the render light a room?", PAINT = "Paint the box green.", NOTCH = "Cut a corner off the box.",
  OUTSIDE = "Show the house from outside.", DRAFT = "Render a quick picture of the living room.", PICK = "What would a click choose at",
  SHOP = "Bring the shop's chair.";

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
  // A floor material in the person's own catalog, which renders lay on floors: a colour photo alone,
  // orange, 1 m across.
  const floor = Buffer.from("/9j/4AAQSkZJRgABAgAAAQABAAD/2wBDAAgEBAQEBAUFBQUFBQYGBgYGBgYGBgYGBgYHBwcICAgHBwcGBgcHCAgICAkJCQgICAgJCQoKCgwMCwsODg4RERT/xABLAAEBAAAAAAAAAAAAAAAAAAAAAQEBAAAAAAAAAAAAAAAAAAAABxABAAAAAAAAAAAAAAAAAAAAABEBAAAAAAAAAAAAAAAAAAAAAP/AABEIAAgACAMBIgACEQADEQD/2gAMAwEAAhEDEQA/AKANi0//2Q==", "base64");
  // A shop's model as IKEA's are: a cube whose mesh Draco compressed, its texture a green WebP.
  const shop = Buffer.from("Z2xURgIAAADcBQAA2AQAAEpTT057ImFzc2V0Ijp7InZlcnNpb24iOiIyLjAiLCJnZW5lcmF0b3IiOiJkcmFjb19kZWNvZGVyIn0sInNjZW5lcyI6W3sibm9kZXMiOlswXX1dLCJzY2VuZSI6MCwibm9kZXMiOlt7Im5hbWUiOiJDdWJlIiwibWVzaCI6MH1dLCJtZXNoZXMiOlt7Im5hbWUiOiJDdWJlIiwicHJpbWl0aXZlcyI6W3siYXR0cmlidXRlcyI6eyJOT1JNQUwiOjIsIlBPU0lUSU9OIjoxLCJURVhDT09SRF8wIjozfSwiaW5kaWNlcyI6MCwibW9kZSI6NCwibWF0ZXJpYWwiOjAsImV4dGVuc2lvbnMiOnsiS0hSX2RyYWNvX21lc2hfY29tcHJlc3Npb24iOnsiYnVmZmVyVmlldyI6MCwiYXR0cmlidXRlcyI6eyJOT1JNQUwiOjAsIlBPU0lUSU9OIjoxLCJURVhDT09SRF8wIjoyfX19fV19XSwiYWNjZXNzb3JzIjpbeyJjb21wb25lbnRUeXBlIjo1MTIxLCJjb3VudCI6MzYsInR5cGUiOiJTQ0FMQVIifSx7ImNvbXBvbmVudFR5cGUiOjUxMjYsImNvdW50IjoyNCwibWF4IjpbMC4yNSwwLjI1LDAuMjVdLCJtaW4iOlstMC4yNSwtMC4yNSwtMC4yNV0sInR5cGUiOiJWRUMzIn0seyJjb21wb25lbnRUeXBlIjo1MTI2LCJjb3VudCI6MjQsInR5cGUiOiJWRUMzIn0seyJjb21wb25lbnRUeXBlIjo1MTI2LCJjb3VudCI6MjQsInR5cGUiOiJWRUMyIn1dLCJtYXRlcmlhbHMiOlt7InBick1ldGFsbGljUm91Z2huZXNzIjp7ImJhc2VDb2xvckZhY3RvciI6WzEsMSwxLDFdLCJtZXRhbGxpY0ZhY3RvciI6MCwicm91Z2huZXNzRmFjdG9yIjowLjUsImJhc2VDb2xvclRleHR1cmUiOnsiaW5kZXgiOjB9fSwiZW1pc3NpdmVGYWN0b3IiOlswLDAsMF0sImFscGhhTW9kZSI6Ik9QQVFVRSIsIm5hbWUiOiJHcmVlbiIsImRvdWJsZVNpZGVkIjp0cnVlfV0sImJ1ZmZlclZpZXdzIjpbeyJidWZmZXIiOjAsImJ5dGVPZmZzZXQiOjAsImJ5dGVMZW5ndGgiOjE5Mn0seyJidWZmZXIiOjAsImJ5dGVPZmZzZXQiOjE5MiwiYnl0ZUxlbmd0aCI6Mzh9XSwiYnVmZmVycyI6W3siYnl0ZUxlbmd0aCI6MjMyfV0sImV4dGVuc2lvbnNSZXF1aXJlZCI6WyJLSFJfZHJhY29fbWVzaF9jb21wcmVzc2lvbiIsIkVYVF90ZXh0dXJlX3dlYnAiXSwiZXh0ZW5zaW9uc1VzZWQiOlsiS0hSX2RyYWNvX21lc2hfY29tcHJlc3Npb24iLCJFWFRfdGV4dHVyZV93ZWJwIl0sImltYWdlcyI6W3siYnVmZmVyVmlldyI6MSwibWltZVR5cGUiOiJpbWFnZS93ZWJwIn1dLCJ0ZXh0dXJlcyI6W3siZXh0ZW5zaW9ucyI6eyJFWFRfdGV4dHVyZV93ZWJwIjp7InNvdXJjZSI6MH19fV196AAAAEJJTgBEUkFDTwICAQEAAAAIDAILAAADb7UUAQEQVQTXU/ZGnAQEedhZA/8AAAEBAAABAAEACQMAAQIBAwkCAAICAQEJAwAAAwEBAQADAwEYASgDAMCyMSKEAkAAAAAA/wcAAAAAgL4AAIC+AACAvgAAAD8LBQEBAAsDuS0lCRslCQTdsB+8AP4P4H8AECoADAAAAAECwEAAAAAA/wMAAAAAAD4AAAAAAACAPwoGAwEBAQEBQAEA/wAAAH8AAAD/AqFBCABSSUZGHgAAAFdFQlBWUDhMEQAAAC8HwAEAB1DggvSn/4GI6H8AAAAA", "base64");
  const catalog = JSON.stringify({ models: [{ id: "test_cube", name: "Test cube", category: "box", size: [80, 80, 80],
    licence: "CC0-1.0", author: "The test", source: "https://dl.polyhaven.org/file/test/", files: [...files].map(pinned) },
  { id: "test_shop", name: "Test shop chair", category: "chair", size: [50, 50, 50], licence: "CC0-1.0", author: "The test",
    source: "https://dl.polyhaven.org/file/test/", files: [pinned(["shop.glb", shop])] },
  { id: "test_floor", name: "Test floor", category: "material", use: "floor", size: [100, 100], licence: "CC0-1.0",
    author: "The test", source: "https://dl.polyhaven.org/file/test/", files: [{ ...pinned(["floor.jpg", floor]), map: "diff" }] }] });
  return { files, catalog, served: new Map([...files, ["floor.jpg", floor], ["shop.glb", shop]]) };
}
const MODEL = cubeModel();

// A shop's model of a chair the person may buy, as they upload it: one GLB, made in centimetres, its
// texture a cyan JPEG inside it; the shop says it is 80 cm each way.
function shopModel() {
  const { files } = MODEL;
  const gltf = JSON.parse(files.get("cube.gltf"));
  const positions = new Float32Array(files.get("cube.bin").buffer.slice(files.get("cube.bin").byteOffset, files.get("cube.bin").byteOffset + 24 * 12)).map(value => value * 100);
  const rest = files.get("cube.bin").subarray(24 * 12);
  const jpeg = Buffer.from("/9j/4AAQSkZJRgABAgAAAQABAAD//gARTGF2YzU4LjEzNC4xMDAA/9sAQwAIBAQEBAQFBQUFBQUGBgYGBgYGBgYGBgYGBwcHCAgIBwcHBgYHBwgICAgJCQkICAgICQkKCgoMDAsLDg4OEREU/8QATAABAQAAAAAAAAAAAAAAAAAAAAUBAQEAAAAAAAAAAAAAAAAAAAYHEAEAAAAAAAAAAAAAAAAAAAAAEQEAAAAAAAAAAAAAAAAAAAAA/8AAEQgACAAIAwEiAAIRAAMRAP/aAAwDAQACEQMRAD8AugEyHv/Z", "base64");
  const geometry = Buffer.concat([Buffer.from(positions.buffer), rest]);
  const padded = Buffer.concat([geometry, Buffer.alloc((4 - geometry.length % 4) % 4)]);
  const bin = Buffer.concat([padded, jpeg, Buffer.alloc((4 - jpeg.length % 4) % 4)]);
  gltf.buffers = [{ byteLength: bin.length }];
  gltf.bufferViews.push({ buffer: 0, byteOffset: padded.length, byteLength: jpeg.length });
  gltf.images = [{ bufferView: gltf.bufferViews.length - 1, mimeType: "image/jpeg" }];
  gltf.accessors[0].min = [-40, 0, -40];
  gltf.accessors[0].max = [40, 80, 40];
  const json = Buffer.from(JSON.stringify(gltf));
  const text = Buffer.concat([json, Buffer.alloc((4 - json.length % 4) % 4, 0x20)]);
  const header = Buffer.alloc(12), jsonHead = Buffer.alloc(8), binHead = Buffer.alloc(8);
  header.writeUInt32LE(0x46546c67, 0);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(12 + 8 + text.length + 8 + bin.length, 8);
  jsonHead.writeUInt32LE(text.length, 0);
  jsonHead.writeUInt32LE(0x4e4f534a, 4);
  binHead.writeUInt32LE(bin.length, 0);
  binHead.writeUInt32LE(0x004e4942, 4);
  return Buffer.concat([header, jsonHead, text, binHead, bin]);
}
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
  [OPEN, LIST, FIX, REAL, MADE, MINE, SEEN, STAND, PROCS, HOW, PAINT, NOTCH, OUTSIDE, DRAFT, PICK, SHOP].some(said => textOf(message.content).startsWith(said)));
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
    : said.startsWith(MADE) ? [["bash", { command: "plan add item model=washing_machine at=330,240 && models get washing_machine 60,60,85 && models get shutters 100,4,120" }]]
    : said.startsWith(MINE) ? [["bash", { command: "models add /home/dolly/plans/shop-chair.glb name=\"Shop chair\" category=chair size=80,80,80 && plan add item model=shop_chair at=90,220" }]]
    : said.startsWith(SEEN) ? [["bash", { command: "models make \"Green sofa\" kind=sofa size=200,90,80 colour=#30b040 material=fabric && plan add item model=green_sofa at=300,240" }]]
    : said.startsWith(STAND) ? [["bash", { command: "plan set w1 finish=#2060e0 && plan set w2 finish=#2060e0 && plan set w3 finish=#2060e0 && plan set w4 finish=#2060e0 && plan set o1 panels=6 && plan render from=40,270 to=330,60,40 quality=draft" }]]
    : said.startsWith(PROCS) ? [["bash", { command: "cat /proc/processes" }]]
    : said.startsWith(HOW) ? [["read", { path: "/usr/share/home-planner/app/render.py" }]]
    : said.startsWith(PAINT) ? [["bash", { command: "plan set i1 finish=#20c040" }]]
    : said.startsWith(NOTCH) ? [["bash", { command: "plan set i1 notch=-40,40" }]]
    : said.startsWith(DRAFT) ? [["bash", { command: "plan render from=60,450 to=400,100,100 quality=draft" }]]
    // "What would a click choose at X,Y,H and X,Y,H?": the app's own pick at each.
    : said.startsWith(PICK) ? [["bash", { command: said.match(/-?\d+,-?\d+,\d+/g).map(point => `plan pick ${point}`).join(" && ") }]]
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

for (const name of browsers) {
  assert.ok(["chromium", "firefox"].includes(name));
  const requests = [], others = [];
  let uploaded;
  const planUploaded = new Promise(resolve => { uploaded = resolve; });
  const server = await startBrowserServer(new URL("../../..", import.meta.url).pathname, "home-planner", {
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
  });
  const browser = name === "firefox"
    ? await launchInstalledFirefox({ "dom.webgpu.allow-present-without-readback": false })
    : await chromium.launch({ channel: "chrome", headless: false,
      args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"] });
  const deadline = setTimeout(() => void browser.close(), 1_800_000);
  const said = []; // the page's console, printed when the test fails
  try {
    const context = await browser.newContext({ viewport: { width: 1600, height: 900 } });
    // The test writes the key to paste on the clipboard; Chrome asks leave for that write.
    if (name !== "firefox") await context.grantPermissions(["clipboard-write"], { origin: server.origin });
    const outside = [], errors = [];
    const page = await context.newPage();
    // The test's own pixel work runs in a page of its own, whose busy main thread is not the app's.
    const lab = await browser.newPage();
    await routeAttributes(page, { relays: [
      { origin: "https://openrouter.ai", through: `${server.origin}/fixture/openrouter/`, credentialHeaders: ["authorization"] },
      { origin: "https://pi.dev", through: `${server.origin}/fixture/pi/` },
      { origin: "https://dl.polyhaven.org", through: `${server.origin}/fixture/models/` },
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
    const RED = "r > 200 && g < 110 && b < 90", BLUE = "r < 110 && g > 110 && g < 175 && b > 220", WALL = "r > 215 && g > 210 && b > 195", SOMETHING = "Math.abs(r - 38) + Math.abs(g - 38) + Math.abs(b - 38) > 60";

    const started = Date.now();
    await page.goto(server.origin + "/home-planner/");
    await page.waitForFunction(() => window.__dolly?.gpu?.active && __dolly.gpu.stats.frames > 60, null, { polling: 250, timeout: 400_000 });
    await sleep(3000);
    const shown = (Date.now() - started) / 1000;
    // The three panes: Pi's terminal on the left, its text on Dolly's ground, the example plan's
    // walls on the right above, its 3D view under it.
    const left = await count({ x: 20, y: 20, width: 380, height: 860 }, "r < 40 && g < 40 && b < 40");
    assert.ok(left.share > 0.8, `Pi's pane on the left: ${JSON.stringify(left)}`);
    // Pi's words, once it has started.
    await until(async () => (await count({ x: 20, y: 20, width: 380, height: 860 }, "r > 150 && g > 140 && b > 120")).found > 200,
      "Pi's words in its pane", 120_000);
    const above = await count({ x: 520, y: 20, width: 1060, height: 400 }, WALL);
    assert.ok(above.found > 500, `the plan's walls above on the right: ${JSON.stringify(above)}`);
    const below = await count({ x: 520, y: 480, width: 1060, height: 380 }, SOMETHING);
    assert.ok(below.share > 0.05, `the 3D view below on the right: ${JSON.stringify(below)}`);
    await page.screenshot({ path: `build/home-planner-${name}-start.png` });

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
    // Where two looks differ: the middle of the differing pixels, of those in the leftmost quarter of
    // their spread, and how many.
    const differing = (a, b) => lab.evaluate(async ([a, b]) => {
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
      const middle = points => ({ x: points.reduce((sum, [x]) => sum + x, 0) / points.length, y: points.reduce((sum, [, y]) => sum + y, 0) / points.length });
      const xs = differ.map(([x]) => x);
      const leftmost = differ.filter(([x]) => x <= Math.min(...xs) + (Math.max(...xs) - Math.min(...xs)) / 4);
      return { found: differ.length, ...middle(differ), left: middle(leftmost) };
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
    // The person's paste: the key on the clipboard (written within a click, as Firefox asks), then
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
    await page.screenshot({ path: `build/home-planner-${name}-model.png` });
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

    // A notch of the wheel zooms the plan out by about a tenth, about the pointer; one back undoes it.
    await page.mouse.move(middle.x, middle.y);
    await page.mouse.wheel(0, 100);
    await sleep(800);
    const zoomed = await walls();
    const notch = (zoomed.right - zoomed.left) / (room.right - room.left);
    assert.ok(notch > 0.85 && notch < 0.95, `a notch of the wheel zooms by about a tenth: ${notch}`);
    // A wheel turned without the pointer moving since does nothing here: a hand moves it a pixel.
    await page.mouse.move(middle.x + 1, middle.y);
    await page.mouse.wheel(0, -100);
    let unzoomed = {};
    for (let tries = 0; tries < 10 && !(Math.abs(unzoomed.left - room.left) <= 2 && Math.abs(unzoomed.right - room.right) <= 2); tries++) {
      await sleep(500);
      unzoomed = await walls();
    }
    assert.ok(Math.abs(unzoomed.left - room.left) <= 2 && Math.abs(unzoomed.right - room.right) <= 2,
      `the notch back undoes it: ${JSON.stringify(room)} then ${JSON.stringify(zoomed)} then ${JSON.stringify(unzoomed)}`);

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

    // A sofa, dragged from the Objects view onto the floor: the view's first tile. The buttons
    // stand at the plan's top right, 80 pixels each and 6 apart: Files, Objects, Pen; the view
    // under them, left of the pen's column, two tiles of 68 by 60 a row, 6 apart.
    const objects = { x: 1600 - 12 - 80 - 6 - 40, y: 32 };
    await page.mouse.click(objects.x, objects.y);
    await sleep(500);
    const shelf = { x: 1600 - 12 - 80 - 6 - (2 * 68 + 3 * 6), y: 58 };
    const spot = { x: room.left + (room.right - room.left) * 0.27, y: room.top + (room.bottom - room.top) * 0.74 };
    await page.mouse.move(shelf.x + 6 + 34, shelf.y + 6 + 30);
    await page.mouse.down();
    for (let step = 1; step <= 16; step++) {
      await page.mouse.move(shelf.x + 40 + (spot.x - shelf.x - 40) * step / 16, shelf.y + 36 + (spot.y - shelf.y - 36) * step / 16);
      await sleep(25);
    }
    await page.mouse.up();
    await sleep(500);
    await page.mouse.click(objects.x, objects.y);
    await sleep(800);

    // The pen: a red ring round the plan's top left corner, drawn fast; a blue line drawn slowly,
    // a pixel at a time; a red stroke over the 3D view.
    // The pen's colours stand under it while it is on: red, blue, green, 28 pixels each, 6 apart.
    const pen = { x: 1600 - 12 - 40, y: 12 + 20 };
    const swatch = index => ({ x: pen.x, y: 12 + 40 + 6 + 14 + index * 34 });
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
    await page.mouse.click(swatch(1).x, swatch(1).y);
    await sleep(300);
    const slow = { x: room.left + (room.right - room.left) * 0.55, y: room.top + (room.bottom - room.top) * 0.25 };
    await page.mouse.move(slow.x, slow.y);
    await page.mouse.down();
    for (let step = 1; step <= 80; step++) {
      await page.mouse.move(slow.x + step, slow.y + Math.round(step / 8));
      await sleep(25);
    }
    await page.mouse.up();
    await page.mouse.click(swatch(0).x, swatch(0).y);
    await sleep(300);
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
    const blue = await count({ x: 480, y: 0, width: 1120, height: 440 }, BLUE);
    assert.ok(blue.found > 100, `the slow blue line shows: ${JSON.stringify(blue)}`);
    await page.screenshot({ path: `build/home-planner-${name}-marked.png` });

    // What the model's `plan` sees: the box moved, the marks in their colours; and the picture.
    const listed = await prompt(LIST, 1);
    // The words that went with it name the marks by their colours.
    assert.match(listed.said, /my pen marks: m\d+ red, m\d+ blue, m\d+ red/, listed.said);
    const shown3 = await count(listed.picture, RED);
    assert.ok(shown3.found > 100, `the picture with the question shows the marks: ${JSON.stringify(shown3)}`);
    const listing = listed.results[0];
    assert.match(listing, /test-plan\.json \(Test room\)/, listing);
    const boxAt = Number(listing.match(/i1 {2}Box {2}at (-?\d+),160 {2}80 x 80 x 80 {2}rotation 345/)?.[1]);
    const moved = 120 / perCm;
    assert.ok(Math.abs(boxAt - (200 + moved)) < moved * 0.3, `the box moved some ${moved.toFixed(0)} cm: ${listing}`);
    assert.match(listing, /m\d+ {2}red, plan, \d+ points/, listing);
    assert.match(listing, /m\d+ {2}red, 3d, \d+ points/, listing);
    const slowPoints = Number(listing.match(/m\d+ {2}blue, plan, (\d+) points/)?.[1]);
    assert.ok(slowPoints >= 10, `the slow line is a mark of its points: ${listing}`);
    assert.match(listing, /i2 {2}Sofa {2}at \d+,\d+ {2}210 x 90 x 80 {2}rotation 0 kind="sofa"/, listing);

    // From over the walls, those between the eye and the room show cut: 15 cm of each standing, the
    // cut's face flat and dark red.
    const CUT = "Math.abs(r - 150) < 16 && Math.abs(g - 86) < 14 && Math.abs(b - 75) < 14";
    await page.screenshot({ path: `build/home-planner-${name}-cut.png` });
    const cutWalls = await count(view, CUT);
    assert.ok(cutWalls.found > 150, `the near walls cut, their cut's face dark red: ${JSON.stringify(cutWalls)}`);
    // A door's leaf is its own target in 3D: the open leaf is where the view changes as the plan
    // shuts the door (the door chosen both ways); its free end, the change's leftmost part out of
    // the room, clicked in 3D shuts the door as the plan's click did.
    const doorAt = { x: room.left + 5 * perCm, y: room.top + 155 * perCm }; // o1, on w4 at 150
    await page.mouse.click(doorAt.x, doorAt.y);
    await page.mouse.click(doorAt.x, doorAt.y);
    const doorOpen = await settled();
    await page.mouse.click(doorAt.x, doorAt.y);
    const doorShut = await settled();
    const leaf = await differing(doorOpen, doorShut);
    assert.ok(leaf.found > 200, `the door's leaf shows in 3D: ${JSON.stringify(leaf)}`);
    await page.mouse.click(doorAt.x, doorAt.y);
    const doorReopened = await settled();
    await page.mouse.click(view.x + leaf.left.x, view.y + leaf.left.y);
    const doorShutIn3d = await settled();
    const shutAlike = await changed(doorShutIn3d, doorShut), openAlike = await changed(doorShutIn3d, doorReopened);
    assert.ok(shutAlike < 0.005 && openAlike > 0.002, `a click on the open leaf in 3D shuts the door: ${shutAlike}, ${openAlike} (${JSON.stringify(leaf)})`);
    await page.mouse.click(doorAt.x, doorAt.y);
    await settled();
    // Turned a quarter round (the right button), the eye west of the room over the walls: the door's
    // wall is cut, and the door with it: shutting it from the plan changes nothing in 3D.
    const turnBy = async by => {
      const from = by > 0 ? view.x + 20 : view.x + view.width - 20; // the drag kept in the page
      await page.mouse.move(from, view.y + 20);
      await page.mouse.down({ button: "right" });
      for (let step = 1; step <= 10; step++) { await page.mouse.move(from + by * step / 10, view.y + 20); await sleep(30); }
      await page.mouse.up({ button: "right" });
    };
    await turnBy(262);
    await sleep(2000); // the eye's height, shown in the corner a moment after a turn, gone
    const westOpen = await settled();
    await page.screenshot({ path: `build/home-planner-${name}-west-open.png` });
    await page.mouse.click(doorAt.x, doorAt.y);
    const westShut = await settled();
    await page.screenshot({ path: `build/home-planner-${name}-west-shut.png` });
    const cutDoor = await changed(westOpen, westShut);
    assert.ok(cutDoor < 0.003, `a door in a cut wall is cut with it: shutting it changed ${cutDoor} of the 3D view`);
    await page.mouse.click(doorAt.x, doorAt.y);
    await turnBy(-262);
    // A sliding door of three leaves: a click on the middle one's place in the plan slides it (the
    // 3D view changes), and the plan keeps where each stands.
    const leavesShut = await settled();
    await page.mouse.click(room.left + 285 * perCm, room.top + 5 * perCm); // o3's middle leaf, on w1 at 280
    const leafSlid = await changed(leavesShut, await settled());
    assert.ok(leafSlid > 0.0005, `a click on a sliding door's leaf slides it: ${leafSlid}`);
    const slidListed = await prompt(LIST, 1);
    assert.match(slidListed.results[0], /o3 {2}door on w1 .*slid=\[true, true, false\]/, slidListed.results[0]);

    // In the room (the plan framed and turned round, then in by the wheel), looking level (the right
    // button, up), the eye stays in front of the wall behind it (the north one, nothing before it):
    // going out with the wheel changes nothing. Then up over the walls, and a double click on nothing
    // frames the plan again.
    const tilt = async by => {
      await page.mouse.move(view.x + 20, view.y + 20);
      await page.mouse.down({ button: "right" });
      for (let step = 1; step <= 10; step++) { await page.mouse.move(view.x + 20, view.y + 20 + by * step / 10); await sleep(30); }
      await page.mouse.up({ button: "right" });
    };
    await page.mouse.dblclick(view.x + 20, view.y + 20);
    await sleep(2000);
    await turnBy(524);
    await settled();
    await page.mouse.move(view.x + view.width / 2, view.y + view.height / 2);
    for (let notch = 0; notch < 16; notch++) { await page.mouse.wheel(0, -100); await sleep(150); }
    await sleep(1000);
    await tilt(-140);
    // The pointer where the wheel turns, before the look: what it is over lights up. Out two notches
    // to the wall behind, then two more.
    await page.mouse.move(view.x + view.width / 2, view.y + view.height / 2);
    for (let notch = 0; notch < 2; notch++) { await page.mouse.wheel(0, 100); await sleep(200); }
    await sleep(2000); // the eye's height, shown in the corner a moment after a turn, gone
    const standing = await settled();
    await page.screenshot({ path: `build/home-planner-${name}-in-room.png` });
    for (let notch = 0; notch < 2; notch++) { await page.mouse.wheel(0, 100); await sleep(200); }
    const backedOff = await changed(standing, await settled());
    await page.screenshot({ path: `build/home-planner-${name}-backed-off.png` });
    assert.ok(backedOff < 0.01, `going out at eye level stops at the wall behind: ${backedOff}`);
    for (let press = 0; press < 80; press++) { await page.keyboard.press("e"); await sleep(40); }
    await turnBy(-524);
    await sleep(1500);
    await page.mouse.dblclick(view.x + 20, view.y + 20);
    await sleep(2000);
    await settled();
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
    assert.match(fixed.results[0], /i3: \{"id": "i3", "name": "Chair", "kind": "chair"/, fixed.results[0]);
    const read = fixed.last.messages.slice(-2);
    const after = read.flatMap(message => message.role === "user" ? imagesOf(message.content) : [])[0];
    assert.ok(after, `the new picture goes to the model as an image: ${JSON.stringify(read).slice(0, 300)}`);
    const unmarked = await count(after, RED);
    assert.ok(unmarked.found < 20, `the app reloaded the file: no marks in the new picture (${JSON.stringify(unmarked)})`);
    await page.screenshot({ path: `build/home-planner-${name}-fixed.png` });

    // The eraser and Clear all: two strokes left of the room, the eraser drawn across one takes it
    // and leaves the other; Clear all takes that one too. The eraser crosses in one jump, as a quick
    // hand's events come on a slow frame: what it sweeps between them counts.
    const strokeA = { x: 520, y: 140, width: 190, height: 20 }, strokeB = { x: 520, y: 300, width: 190, height: 20 };
    await page.mouse.click(pen.x, pen.y);
    await page.mouse.click(swatch(0).x, swatch(0).y);
    for (const stroke of [strokeA, strokeB]) {
      await page.mouse.move(530, stroke.y + 10);
      await page.mouse.down();
      for (let step = 1; step <= 12; step++) { await page.mouse.move(530 + step * 14, stroke.y + 10); await sleep(20); }
      await page.mouse.up();
    }
    await sleep(500);
    assert.ok((await count(strokeA, RED)).found > 50 && (await count(strokeB, RED)).found > 50, "two strokes drawn");
    await page.mouse.click(swatch(3).x, swatch(3).y);
    await page.mouse.move(615, 110);
    await page.mouse.down();
    await sleep(100);
    await page.mouse.move(615, 190);
    await sleep(100);
    await page.mouse.up();
    await sleep(500);
    const erasedA = (await count(strokeA, RED)).found, leftB = (await count(strokeB, RED)).found;
    assert.ok(erasedA < 5 && leftB > 50, `the eraser takes the stroke it crosses, not the other: ${erasedA}, ${leftB}`);
    await page.mouse.click(swatch(4).x, swatch(4).y);
    await sleep(500);
    const cleared = (await count(strokeB, RED)).found;
    assert.ok(cleared < 5, `Clear all takes every mark: ${cleared}`);
    await page.mouse.click(swatch(0).x, swatch(0).y);
    await page.mouse.click(pen.x, pen.y);
    await sleep(300);

    // A real model: the model writes the person's own catalog, a piece names its cube, and the app
    // brings the cube's files from the catalog's server, checks them, turns its JPEG into PNG and
    // shows the cube in 3D, magenta as its texture.
    const real = await prompt(REAL, 2);
    assert.match(real.results[1], /"model": "test_cube".*"size": \[80, 80, 80\]/, real.results[1]);
    await until(async () => (await count(view, "r > 110 && g < 80 && b > 110 && Math.abs(r - b) < 70")).found > 300,
      "the real model in the 3D view");
    for (const file of MODEL.files.keys()) {
      assert.ok(others.includes(`GET /fixture/models/dl.polyhaven.org/file/test/${file}`), `the app brought ${file}: ${others}`);
    }
    await page.screenshot({ path: `build/home-planner-${name}-real.png` });
    // A shop's model (Draco and WebP, as IKEA's): `models get` brings it, makes its texture PNG and has
    // the draco package, installed then, decode its mesh: neither extension is left in the file. And
    // one of IKEA's, which the package carries, decoded the same way.
    const shopped = await prompt(SHOP, 1, 300_000);
    assert.match(shopped.results[0], /test_shop\/shop\.glb\s+0\s+0\s+\S*ikea_rosentorp\/ikea\/80569998-mini\.glb\s+0\b/, shopped.results[0]);
    assert.ok(others.includes("GET /fixture/models/dl.polyhaven.org/file/test/shop.glb"), `the app brought shop.glb: ${others}`);
    // Clicked in the Objects view, the cube (the person's own, listed first) shows its card beside
    // it: the cube turning, magenta; Add to plan, at its top, places another.
    await page.mouse.click(objects.x, objects.y);
    await sleep(500);
    await page.mouse.click(1600 - 12 - 80 - 6 - 390 + 6 + 100, 58 + 6 + 20 + 11);
    const card = { x: 1600 - 12 - 80 - 6 - 390 - 6 - 300, y: 58, width: 300, height: 340 };
    await until(async () => (await count(card, "r > 110 && g < 80 && b > 110 && Math.abs(r - b) < 70")).found > 200,
      "the cube turning in its card");
    await page.screenshot({ path: `build/home-planner-${name}-card.png` });
    await page.mouse.click(card.x + 60, card.y + 27);
    await sleep(800);
    await page.mouse.click(objects.x, objects.y);
    const cubes = await prompt(LIST, 1);
    assert.equal((cubes.results[0].match(/Test cube/g) ?? []).length, 2, `Add to plan placed a second cube: ${cubes.results[0]}`);
    await say("undo");
    await sleep(2500);

    // W moves the 3D view while it has the keys; typed into Pi's pane, it does not.
    // The left button on nothing in 3D leaves the view; the right one turns it.
    const empty = { x: view.x + 20, y: view.y + 20 };
    const before3d = await settled();
    await page.mouse.move(empty.x, empty.y);
    await page.mouse.down();
    for (let step = 1; step <= 10; step++) { await page.mouse.move(empty.x + step * 12, empty.y + step * 4); await sleep(30); }
    await page.mouse.up();
    const leftDrag = await changed(before3d, await settled());
    assert.ok(leftDrag < 0.01, `the left button on nothing does not turn the 3D view: ${leftDrag}`);
    await page.mouse.move(empty.x, empty.y);
    await page.mouse.down({ button: "right" });
    for (let step = 1; step <= 10; step++) { await page.mouse.move(empty.x + step * 12, empty.y); await sleep(30); }
    await page.mouse.up({ button: "right" });
    const rightDrag = await changed(before3d, await settled());
    assert.ok(rightDrag > 0.05, `the right button turns the 3D view: ${rightDrag}`);
    await page.mouse.click(1560, 880);
    const still = await settled();
    await page.keyboard.down("w");
    await sleep(600);
    await page.keyboard.up("w");
    const walked = await settled();
    const moved3d = await changed(still, walked);
    assert.ok(moved3d > 0.05, `W moves the 3D view: ${moved3d}`);
    // E raises the eye 10 cm a press and Q lowers it: five of each, and the view is as it was
    // once the height shown in the corner has gone.
    for (const key of "eeeee") { await page.keyboard.press(key); await sleep(150); }
    const raised = await changed(walked, await settled());
    assert.ok(raised > 0.02, `E raises the eye: ${raised}`);
    for (const key of "qqqqq") { await page.keyboard.press(key); await sleep(150); }
    await sleep(2500);
    const lowered = await changed(walked, await settled());
    assert.ok(lowered < 0.01, `Q lowers it as much again: ${lowered}`);
    // Tiles: the first in the Tiles view (left of Render), the person's own floor photo, laid by a
    // click on the room's floor in the plan: the 3D view brings it and shows it there; undo takes
    // it away.
    const tilesButton = { x: 1600 - 12 - 80 - 6 - 80 - 6 - 80 - 6 - 80 - 6 - 40, y: 32 };
    await page.mouse.click(tilesButton.x, tilesButton.y);
    await sleep(800);
    await page.mouse.click(1600 - 12 - 80 - 6 - 330 + 80, 58 + 10 + 31 + 6 + 31 + 6 + 16);
    await sleep(500);
    await page.mouse.click(room.left + (room.right - room.left) * 0.12, room.top + (room.bottom - room.top) * 0.3);
    await until(async () => (await count(view, "r > 120 && r - g > 50 && r - b > 70")).found > 2000, "the floor photo on the floor in 3D", 60_000);
    await page.screenshot({ path: `build/home-planner-${name}-tiled.png` });
    await page.mouse.click(tilesButton.x, tilesButton.y);
    const tiled = await prompt(LIST, 1);
    assert.match(tiled.results[0], /r1 {2}Room .* floor="test_floor"/, tiled.results[0]);
    await say("undo");
    await sleep(2500);
    // A door: a click on it in the plan shuts it, which the plan keeps; another opens it.
    const door = { x: room.left + 5 * perCm, y: room.top + 155 * perCm }; // o1, on w4 at 150
    await page.mouse.click(door.x, door.y);
    await sleep(800);
    const shut = await prompt(LIST, 1);
    assert.match(shut.results[0], /o1 {2}door on w4 .* open=false/, shut.results[0]);
    await page.mouse.click(door.x, door.y);
    await sleep(800);
    // A piece without a model wears the finish the model gives it (a tile or a colour): the box green.
    await prompt(PAINT, 1);
    const GREEN = "g > 120 && g > r + 50 && g > b + 50";
    await until(async () => (await count(view, GREEN)).found > 500, "the box in its green finish in 3D", 30_000);
    // A piece is picked by its own surfaces: an L cut from the box (its notch, the front's left corner,
    // which stands in the room: the box was moved half through the east wall), the app's own pick
    // (`plan pick`: where a point of the plan shows in 3D, and what a click there chooses) chooses
    // nothing at the cut corner's middle on the floor, the box at what is left of it. The plan framed
    // first (a double click on nothing), its front to the eye.
    await page.mouse.dblclick(view.x + 20, view.y + 20);
    await sleep(2000);
    const whole = await settled();
    const notched = await prompt(NOTCH, 1);
    await until(async () => await changed(whole, await look()) > 0.001, "the box's corner cut in 3D", 30_000);
    await settled();
    const box = JSON.parse(notched.results[0].match(/i1: (\{.*\})/)[1]);
    // The box's own axes on the plan: across it (its right as one faces it) and towards its front.
    const turn = (box.rotation ?? 0) * Math.PI / 180;
    const place = (x, z, h) => [box.at[0] + Math.cos(turn) * x - Math.sin(turn) * z, box.at[1] + Math.sin(turn) * x + Math.cos(turn) * z, h].map(Math.round).join(",");
    const picked = await prompt(`${PICK} ${place(-20, 20, 1)} and ${place(0, -20, 40)}?`, 1);
    assert.match(picked.results[0], /in the 3D view .*: nothing\n[\s\S]*in the 3D view .*: item i1 \(Box\)/, `the cut corner chooses nothing, the rest of the box the box: ${picked.results[0]}`);
    await say("undo");
    await sleep(2500);
    await say("undo");
    // From outside, under the walls' tops, the house's outside: the test room's east wall whole, its
    // outside face plain, and its window a pane of glass in its frame, the far wall (made blue) seen
    // through it.
    const near = await settled();
    const fromOutside = await prompt(OUTSIDE, 1, 300_000);
    assert.match(fromOutside.results[0], /render: scene in [\d.]+ s/, fromOutside.results[0]);
    await until(async () => await changed(near, await look()) > 0.3, "the picture from outside over the 3D view", 60_000);
    await page.screenshot({ path: `build/home-planner-${name}-outside.png` });
    const WALL_BLUE = "b > 110 && b > r + 50 && b > g + 20";
    const band = (from, to) => ({ x: view.x + view.width * from, y: view.y + view.height * 0.3, width: view.width * (to - from), height: view.height * 0.3 });
    const wallSide = await count(band(0.18, 0.31), WALL_BLUE), windowMiddle = await count(band(0.43, 0.57), WALL_BLUE);
    assert.ok(wallSide.share < 0.1 && windowMiddle.share > 0.3, `from outside the wall stands, its window glass: ${JSON.stringify(wallSide)} ${JSON.stringify(windowMiddle)}`);
    await page.mouse.click(1600 - 10 - 30, 900 - 10 - 18); // Back to 3D, at the picture's bottom right
    await sleep(1500);
    await settled();
    await sleep(2500);
    await page.mouse.click(pane.x, pane.y);
    const field = await settled();
    await page.keyboard.down("w");
    await sleep(900);
    await page.keyboard.up("w");
    await typeKeys(page, "asd");
    const kept = await changed(field, await settled());
    assert.ok(kept < 0.01, `keys typed into Pi's pane leave the 3D view: ${kept}`);
    for (const _ of "wasd") await page.keyboard.press("Backspace");

    // Files: the plans in ~/plans, newest first, under the Upload line; the example's line (the
    // second) shows the example again, its bedroom's green floor beside the living room.
    const filesButton = { x: 1600 - 12 - 80 - 6 - 80 - 6 - 40, y: 32 };
    await page.mouse.click(filesButton.x, filesButton.y);
    await sleep(1500);
    await page.mouse.click(1600 - 12 - 80 - 6 - 320 + 100, 58 + 6 + 26 * 2 + 12);
    await sleep(2500);
    const bedroom = await count({ x: 480, y: 0, width: 700, height: 440 }, "Math.abs(r - 47) < 4 && Math.abs(g - 58) < 4 && Math.abs(b - 54) < 4");
    assert.ok(bedroom.found > 1000, `the example's line in Files shows the example: ${JSON.stringify(bedroom)}`);
    // Its Save, on the first line (the example, now the newest): the page offers the file.
    await page.mouse.click(1600 - 12 - 80 - 6 - 320 + 8 + 304 - 22, 58 + 6 + 26 + 12);
    await page.locator("#downloads li").first().waitFor({ timeout: 30_000 });
    await page.mouse.click(filesButton.x, filesButton.y);
    await sleep(800);

    // A plant from the Objects view, let go on the 3D view's floor: `plan` lists it.
    await page.mouse.click(objects.x, objects.y);
    await sleep(500);
    const plantTile = { x: shelf.x + 6 + 68 + 6 + 34, y: shelf.y + 6 + 3 * 66 + 30 };
    const floor = { x: 1040, y: 720 };
    await page.mouse.move(plantTile.x, plantTile.y);
    await page.mouse.down();
    for (let step = 1; step <= 16; step++) {
      await page.mouse.move(plantTile.x + (floor.x - plantTile.x) * step / 16, plantTile.y + (floor.y - plantTile.y) * step / 16);
      await sleep(25);
    }
    await page.mouse.up();
    await sleep(500);
    await page.mouse.click(objects.x, objects.y);
    await sleep(800);
    const relisted = await prompt(LIST, 1);
    assert.match(relisted.results[0], /i\d+ {2}Plant {2}at -?\d+,-?\d+ {2}50 x 50 x 120 {2}rotation 0 kind="plant"/, relisted.results[0]);
    // "undo" said to Pi undoes the plant, as Ctrl+Z would: no model request.
    const plants = listing => (listing.match(/kind="plant"/g) ?? []).length;
    const asked = requests.length;
    await say("undo");
    await sleep(2500);
    assert.equal(requests.length, asked, "undo goes to the app, not the model");
    const undone = await prompt(LIST, 1);
    assert.equal(plants(undone.results[0]), plants(relisted.results[0]) - 1, `undo took the plant away: ${undone.results[0]}`);

    // Render: Blender renders a camera, as Render does the 3D view's (a draft of the example's living
    // room at eye level, which the agent asks for: the same path at half the samples, which comes on a
    // machine loaded by a round, and a picture unlike the 3D view from above); it covers the 3D view
    // until clicked. While it works, the busy line over the 3D view says so (yellow on the panel),
    // until the picture. Render itself is clicked below, and cancelled.
    const scene = await settled();
    const renderAsked = Date.now();
    const renderButton = { x: 1600 - 12 - 80 - 6 - 80 - 6 - 80 - 6 - 40, y: 32 };
    const busyLine = { x: 481, y: 458, width: 1119, height: 42 }, YELLOW = "r > 200 && g > 180 && b < 140";
    const busy = async () => (await count(busyLine, YELLOW)).found > 40;
    // And the 3D view draws on meanwhile: its frames reach the page all along (a background
    // Blender's GPU scope once covered them until it quit).
    let frames = -1, framed = Date.now(), withoutFrames = 0;
    const framing = async () => {
      const now = await page.evaluate(() => window.__dolly.gpu.stats.frames);
      if (now !== frames) { frames = now; framed = Date.now(); }
      withoutFrames = Math.max(withoutFrames, Date.now() - framed);
    };
    const drafted = prompt(DRAFT, 1, 900_000);
    await until(async () => (await framing(), busy()), "the busy line while Blender renders", 60_000);
    await page.screenshot({ path: `build/home-planner-${name}-busy.png` });
    await until(async () => (await framing(), await changed(scene, await look()) > 0.3), "Blender's picture over the 3D view", 900_000);
    const rendered = (Date.now() - renderAsked) / 1000;
    assert.ok(withoutFrames < 5000, `the 3D view's frames stopped for ${(withoutFrames / 1000).toFixed(1)} s while Blender rendered`);
    assert.match((await drafted).results[0], /render: scene in [\d.]+ s, Cycles in [\d.]+ s, 1280x\d+, 32 samples/, "a draft: half the samples");
    await page.screenshot({ path: `build/home-planner-${name}-render.png` });
    await until(async () => !await busy(), "the busy line gone once the picture shows", 5_000);
    // A click leaves the picture; the pen draws on it; Back to 3D, at its bottom right, asks first
    // while the drawing is not saved ("Close it" where it was), then shows the 3D view again.
    await page.mouse.click(view.x + view.width / 2, view.y + view.height / 2);
    await sleep(800);
    const stays = await changed(scene, await look());
    assert.ok(stays > 0.3, `a click leaves the picture: ${stays}`);
    await page.mouse.click(pen.x, pen.y);
    await page.mouse.click(swatch(0).x, swatch(0).y);
    await page.mouse.move(view.x + 300, view.y + 200);
    await page.mouse.down();
    for (let step = 1; step <= 12; step++) { await page.mouse.move(view.x + 300 + step * 15, view.y + 200); await sleep(20); }
    await page.mouse.up();
    await page.mouse.click(pen.x, pen.y);
    await sleep(500);
    const drawnOn = await count(view, RED);
    assert.ok(drawnOn.found > 50, `the pen draws on the picture: ${JSON.stringify(drawnOn)}`);
    const backTo3d = { x: 1600 - 10 - 30, y: 900 - 10 - 18 };
    await page.mouse.click(backTo3d.x, backTo3d.y);
    await sleep(800);
    const askedFirst = await changed(scene, await look());
    assert.ok(askedFirst > 0.3, `Back to 3D asks first, the drawing not saved: ${askedFirst}`);
    await page.mouse.click(backTo3d.x, backTo3d.y);
    const back = await changed(scene, await settled());
    assert.ok(back < 0.05, `Close it shows the 3D view again: ${back}`);
    // Render again and cancel it on the busy line: the line goes, no picture comes, and Blender stops.
    await page.mouse.click(renderButton.x, renderButton.y);
    await until(busy, "the busy line of the second render", 30_000);
    await sleep(3000);
    await page.mouse.click(1600 - 8 - 36, 458 + 21);
    // Cancel kills the render's processes, which takes a while on a loaded machine.
    await until(async () => !await busy(), "the busy line gone after Cancel", 30_000);
    await sleep(5000);
    const cancelled = await changed(scene, await settled());
    assert.ok(cancelled < 0.05, `no picture after Cancel: ${cancelled}`);
    // Pi knows what it has: its home-planner skill reaches the model with every request, and asked how
    // something works, the model reads the app's own source where the skill says it is.
    const how = await prompt(HOW, 1);
    assert.match(JSON.stringify(how.last.messages[0]), /home-planner[\s\S]*What you can do in the home planner/, "the home-planner skill in Pi's context");
    assert.match(how.results[0], /is_portal/, `the render's source read: ${how.results[0].slice(0, 200)}`);
    // Blender's process goes from the process table a few seconds after Cancel (its Worker is torn
    // down; longer on a loaded machine).
    await until(async () => !/render\.py|render-scene/.test((await prompt(PROCS, 1)).results[0]), "Blender stopped after Cancel", 90_000);
    // A piece made to measure: Blender, in the session now, makes the washing machine at its size.
    // And louvred shutters, at a window's size.
    const made = await prompt(MADE, 1, 400_000);
    assert.match(made.results[0], /"model": "washing_machine".*"size": \[60, 60, 85\][\s\S]*washing_machine@60x60x85\/washing_machine\.glb[\s\S]*shutters@100x4x120\/shutters\.glb/, made.results[0]);
    // The person's own: a shop's GLB of a chair, uploaded through Files; the model adds it to their
    // items (~/items) at the shop's size and places it, and it shows in 3D, cyan as its texture.
    await page.mouse.click(filesButton.x, filesButton.y);
    await sleep(800);
    await page.mouse.click(1600 - 12 - 80 - 6 - 320 + 100, 58 + 6 + 11);
    await page.locator("#file-upload[open]").waitFor({ timeout: 60_000 });
    await page.locator("#file-upload input").setInputFiles({ name: "shop-chair.glb", mimeType: "model/gltf-binary", buffer: shopModel() });
    await sleep(2500);
    // A photo too, a JPEG, which this Godot cannot read: its line shows it under the list, ffmpeg
    // having made it a PNG.
    await page.mouse.click(1600 - 12 - 80 - 6 - 320 + 100, 58 + 6 + 11);
    await page.locator("#file-upload[open]").waitFor({ timeout: 60_000 });
    await page.locator("#file-upload input").setInputFiles({ name: "photo.jpg", mimeType: "image/jpeg", buffer: MODEL.served.get("floor.jpg") });
    await sleep(2500);
    const filesPanel = { x: 1600 - 12 - 80 - 6 - 320, y: 58, width: 320, height: 600 }, ORANGE = "r > 170 && r - g > 70 && r - b > 90";
    const unseen = (await count(filesPanel, ORANGE)).found;
    await page.mouse.click(1600 - 12 - 80 - 6 - 320 + 100, 58 + 6 + 26 + 12); // the newest line, the photo's
    await until(async () => (await count(filesPanel, ORANGE)).found > unseen + 2000, "the JPEG's preview under the Files list", 60_000);
    await page.mouse.click(filesButton.x, filesButton.y);
    const mine = await prompt(MINE, 1);
    assert.match(mine.results[0], /shop_chair {2}chair {2}80x80x80 {2}Shop chair: in your items as shop_chair/, mine.results[0]);
    await until(async () => (await count(view, "r < 90 && g > 150 && b > 150")).found > 200, "the person's chair in the 3D view");
    // Without a 3D file: the model makes the sofa in the person's photos to the shop's size, in its
    // colour and material; Blender makes it, and it shows green in 3D.
    const seen = await prompt(SEEN, 1);
    assert.match(seen.results[0], /green_sofa {2}sofa {2}200x90x80 {2}Green sofa \(made to measure\): in your items as green_sofa/, seen.results[0]);
    await until(async () => (await count(view, "g > 110 && g > r + 40 && g > b + 40")).found > 200, "the green sofa in the 3D view");
    // As one standing in the room sees it, a picture to keep: Blender renders the camera the model
    // names, at eye level, with twice the samples, filling the 3D view, the floor material of the
    // person's own catalog on the floor (this server has none of the image catalog's textures); a
    // click shows the view again.
    const room3d = await settled();
    const stand = await prompt(STAND, 1, 600_000);
    assert.match(stand.results[0], /render: scene in [\d.]+ s, Cycles in [\d.]+ s, 1280x\d+, 32 samples/, stand.results[0]);
    await until(async () => await changed(room3d, await look()) > 0.5, "the eye-level picture over the 3D view", 60_000);
    // The walls' finish, blue, which the model gave three of them before the render (and a door its
    // panels).
    const finished = await count(view, "b > 150 && r < 90 && g < 140");
    assert.ok(finished.found > 3000, `the wall's finish in the picture: ${JSON.stringify(finished)}`);
    const orange = await count(view, "r > 170 && r - g > 70 && r - b > 90");
    assert.ok(orange.found > 5000, `the floor photo on the floor: ${JSON.stringify(orange)}`);
    assert.ok(others.includes("GET /fixture/models/dl.polyhaven.org/file/test/floor.jpg"), `the app brought the floor photo: ${others}`);
    await page.screenshot({ path: `build/home-planner-${name}-standing.png` });
    await page.mouse.click(view.x + view.width / 2, view.y + view.height / 2);

    for (const { authorization, body } of requests) {
      assert.equal(authorization, `Bearer ${key}`);
      assert.ok(!body.includes(key), "no request's body holds the key");
    }
    assert.deepEqual(errors, [], `${name}: no WebGPU or page errors`);
    assert.deepEqual(outside, [], `${name}: nothing leaves the page's origin`);
    console.log(`home-planner: ${name} passed (the app in ${shown.toFixed(1)} s; ${requests.length} model requests; ` +
      `the box moved to x ${boxAt} in the plan and ${box3dAt} in 3D; the slow line ${slowPoints} points; the right button turned ${(rightDrag * 100).toFixed(0)}%; W changed ${(moved3d * 100).toFixed(0)}% of the 3D view, ` +
      `typing ${(kept * 100).toFixed(1)}%; Blender's picture in ${rendered.toFixed(0)} s, its longest frameless ${(withoutFrames / 1000).toFixed(1)} s; ${others.length} others: ${others.join(", ")})`);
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
