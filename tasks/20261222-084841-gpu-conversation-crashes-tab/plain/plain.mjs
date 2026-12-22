// A plain page, no Dolly: a canvas shown by a Worker's WebGPU, presenting frames too large for the browser.
// node plain.mjs '{"steps":[...],"args":[...]}'; prints what the Worker did, Chrome's errors and whether the page lives.
import { createServer } from "node:http";
import { chromium } from "/home/daug/dev/dolly/work/lean-tests/node_modules/playwright-core/index.mjs";
const { steps, args = ["--disable-gpu", "--use-webgpu-adapter=swiftshader"], hidden = true } = JSON.parse(process.argv[2]);
const worker = `const say = text => postMessage(text), wait = ms => new Promise(r => setTimeout(r, ms));
let canvas, context, device, own, encoder;
const run = {
  async device() { const adapter = await navigator.gpu.requestAdapter(); device = await adapter.requestDevice(); const d = device;
    d.lost.then(i => say("lost: " + i.reason + " " + i.message)); d.onuncapturederror = e => say("error: " + e.error.message.slice(0, 160)); },
  configure() { context ??= canvas.getContext("webgpu"); context.configure({ device, format: navigator.gpu.getPreferredCanvasFormat(), alphaMode: "opaque", usage: 19 }); },
  own(w, h) { own = device.createTexture({ size: [w, h], format: navigator.gpu.getPreferredCanvasFormat(), usage: 17 }); },
  size(w, h) { canvas.width = w; canvas.height = h; },
  current() { globalThis.shown = context.getCurrentTexture(); },
  copy() { encoder = device.createCommandEncoder(); encoder.copyTextureToTexture({ texture: own }, { texture: context.getCurrentTexture() }, [own.width, own.height]); device.queue.submit([encoder.finish()]); },
  clear() { encoder = device.createCommandEncoder(); encoder.beginRenderPass({ colorAttachments: [{ view: context.getCurrentTexture().createView(), loadOp: "clear", storeOp: "store" }] }).end(); device.queue.submit([encoder.finish()]); },
  destroyDevice() { device.destroy(); },
  target() { globalThis.target = device.createTexture({ size: [own.width, own.height], format: own.format, usage: 19 }); },
  async copyTarget() { device.pushErrorScope("validation"); encoder = device.createCommandEncoder(); encoder.copyTextureToTexture({ texture: own }, { texture: target }, [own.width, own.height]); const b = encoder.finish(); say("finished"); device.queue.submit([b]); const e = await device.popErrorScope(); say("error: " + e?.message.slice(0, 200)); },
  async slow() { encoder = device.createCommandEncoder(); const t = context.getCurrentTexture(); encoder.copyTextureToTexture({ texture: own }, { texture: t }, [own.width, own.height]); say("copied"); const b = encoder.finish(); say("finished"); device.queue.submit([b]); say("submitted"); },
  async slow2() { encoder = device.createCommandEncoder(); globalThis.kept = context.getCurrentTexture(); say("got"); encoder.copyTextureToTexture({ texture: own }, { texture: kept }, [own.width, own.height]); say("copied, never finished"); },
  destroyOwn() { own.destroy(); }, wait, page: name => { postMessage({ name }); return wait(50); },
};
onmessage = async ({ data }) => { canvas = data.canvas; for (const [name, ...a] of data.steps) { say(name + " " + a); try { await run[name](...a); } catch (e) { say("threw: " + e.message.slice(0, 160)); } } await wait(1500); say("END"); };`;
const page = `<body><div id=box ${hidden ? "hidden" : ""}><canvas id=c style="width:640px;height:360px"></canvas></div><script>
const w = new Worker("/w.js"); w.onmessage = ({ data }) => { if (data.name) box.hidden = data.name === "hide"; else console.log(data); };
const canvas = c.transferControlToOffscreen(); w.postMessage({ canvas, steps: ${JSON.stringify(steps)} }, [canvas]);</script>`;
const server = createServer((q, r) => { r.setHeader("content-type", q.url === "/w.js" ? "text/javascript" : "text/html"); r.end(q.url === "/w.js" ? worker : page); });
await new Promise(r => server.listen(0, "127.0.0.1", r));
const browser = await chromium.launch({ channel: "chrome", headless: true, args: ["--no-sandbox", "--enable-unsafe-webgpu", ...args] });
const cdp = await browser.newBrowserCDPSession(); await cdp.send("Target.setDiscoverTargets", { discover: true });
cdp.on("Target.targetCrashed", e => console.log("CDP crashed: " + JSON.stringify(e)));
const procs = async when => { const { processInfo } = await cdp.send("SystemInfo.getProcessInfo"); console.log(when + ": " + processInfo.map(p => p.type + " " + p.id).join(", ")); };
const p = await browser.newPage(); await procs("before"); let crashed = false, end;
const over = new Promise(r => { end = r; });
p.on("crash", () => { crashed = true; end(); }); p.on("console", m => { console.log("  " + m.text()); if (m.text() === "END") end(); });
await p.goto(`http://127.0.0.1:${server.address().port}/`);
await Promise.race([over, new Promise(r => setTimeout(r, 15000))]);
await procs("after"); console.log(crashed ? "RESULT CRASHED" : "RESULT lives"); await browser.close(); server.close();
