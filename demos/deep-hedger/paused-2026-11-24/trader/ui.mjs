// The test user's hands and eyes on one Chrome window: `ui open URL` starts a
// service that holds the browser (and the GPU lock) until `ui close` or 45
// minutes; every other command is a request to it.
import { spawn, spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync } from "node:fs";
import http from "node:http";

const here = new URL(".", import.meta.url).pathname, socket = `${here}.ui.sock`, shots = `${here}shots/`;
const display = ":157", unit = "dh-trader-ui", viewport = { width: 1536, height: 864 }, minutes = 45;
const lock = "/home/daug/dev/dolly/work/.slots/gpu.lock";
const usage = `ui open URL | WORD look | WORD click X Y | WORD move X Y | WORD drag X1 Y1 X2 Y2 | WORD scroll X Y DY | WORD type TEXT | WORD key NAME | WORD wait SECONDS | WORD close   (WORD: what open answered)`;
const names = ["look", "click", "move", "drag", "scroll", "type", "key", "wait", "close"];

function ask(command, wait = 600_000) {
  return new Promise(resolve => {
    const request = http.request({ socketPath: socket, method: "POST", path: "/", timeout: wait }, response => {
      let text = "";
      response.on("data", chunk => text += chunk);
      response.on("end", () => resolve({ ok: response.statusCode === 200, text }));
    });
    request.on("error", () => resolve(null));
    request.on("timeout", () => request.destroy());
    request.end(JSON.stringify(command));
  });
}

async function daemon(url, word) {
  const { chromium } = await import("/home/daug/dev/dolly/work/dh-ui/node_modules/playwright-core/index.mjs");
  const delay = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds));
  const screen = existsSync(`/tmp/.X${display.slice(1)}-lock`) ? null
    : spawn("Xvfb", [display, "-screen", "0", "1920x1080x24", "-nolisten", "tcp"], { stdio: "ignore" });
  await delay(1000);
  // demos/browser.mjs's gpuWindow flags.
  const browser = await chromium.launch({ channel: "chrome", headless: false, env: { ...process.env, DISPLAY: display },
    args: ["--no-sandbox", "--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE",
      "--window-position=0,0", `--window-size=${viewport.width},${viewport.height + 90}`] });
  const page = await (await browser.newContext({ viewport })).newPage();
  // Saved quotes, a folder a symbol under replay/ (chain.json and history.json in the quote service's shapes): the
  // page's requests to the service are answered from them, so that any saved name loads without a token.
  const replay = `${here}replay/`;
  if (existsSync(replay)) {
    const cors = { "access-control-allow-origin": "*", "access-control-allow-headers": "*", "cross-origin-resource-policy": "cross-origin",
      "content-type": "application/json" };
    http.createServer((request, response) => {
      if (request.method === "OPTIONS") return response.writeHead(204, cors).end();
      const symbol = (request.url.match(/^\/v1\/(?:options\/chain|stocks\/candles\/D)\/([^/]+)/) ?? [])[1];
      const file = `${replay}${symbol}/${request.url.startsWith("/v1/stocks/") ? "history" : "chain"}.json`;
      if (symbol && !symbol.includes("..") && existsSync(file)) return response.writeHead(200, cors).end(readFileSync(file));
      response.writeHead(200, cors).end(JSON.stringify({ s: "error", errmsg: `no saved quotes for ${symbol}; saved: ${readdirSync(replay).sort().join(" ")}` }));
    }).listen(9089, "127.0.0.1");
    await page.addInitScript(() => {
      const fetch = globalThis.fetch.bind(globalThis);
      globalThis.fetch = (input, init) => {
        const url = new URL(input instanceof Request ? input.url : String(input), location.href);
        return fetch(url.origin === "https://api.marketdata.app" ? "http://127.0.0.1:9089" + url.pathname : input, init);
      };
    });
  }
  let at = [viewport.width / 2, viewport.height / 2];
  const move = async (x, y) => { at = [x, y]; await page.mouse.move(x, y, { steps: 8 }); await delay(150); };
  const numbers = (values, count) => {
    const parsed = values.map(Number);
    if (parsed.length !== count || parsed.some(Number.isNaN)) throw new Error(`this command takes ${count} numbers`);
    return parsed;
  };
  const load = async url => {
    await page.goto(/^[a-z]+:/.test(url) ? url : `https://${url}`, { timeout: 120_000 });
    // A Dolly page says when its program is up.
    await page.waitForFunction(() => !("dollyStatus" in document.documentElement.dataset) ||
      ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 240_000 }).catch(() => {});
    await delay(3000);
    return "open. Now: ui look";
  };
  let shot = readdirSync(shots).length;
  const commands = {
    open: ([url]) => load(url),
    async look() {
      const path = `${shots}${String(++shot).padStart(3, "0")}.png`;
      await page.screenshot({ path });
      return path;
    },
    // A press and a release some frames apart, as a hand does.
    async click(values) {
      await move(...numbers(values, 2));
      await page.mouse.down(); await delay(120); await page.mouse.up(); await delay(400);
      return "clicked";
    },
    async move(values) { await move(...numbers(values, 2)); await delay(400); return "moved"; },
    async drag(values) {
      const [x1, y1, x2, y2] = numbers(values, 4);
      await move(x1, y1);
      await page.mouse.down(); await delay(120);
      await page.mouse.move(x2, y2, { steps: 20 }); at = [x2, y2]; await delay(120);
      await page.mouse.up(); await delay(400);
      return "dragged";
    },
    async scroll(values) {
      const [x, y, dy] = numbers(values, 3);
      await move(x, y);
      await page.mouse.wheel(0, dy); await delay(400);
      return "scrolled";
    },
    async type(words) { await page.keyboard.type(words.join(" "), { delay: 40 }); await delay(300); return "typed"; },
    async key([name]) { await page.keyboard.press(name, { delay: 80 }); await delay(300); return "pressed"; },
    ping: () => "here",
    async wait(values) { const [seconds] = numbers(values, 1); await delay(1000 * Math.min(seconds, 300)); return "waited"; },
  };
  const end = async () => {
    await browser.close().catch(() => {});
    screen?.kill();
    rmSync(socket, { force: true });
    process.exit(0);
  };
  setTimeout(end, minutes * 60_000);
  process.on("SIGTERM", end);
  browser.on("disconnected", end);
  await load(url).catch(error => console.error(error.message));
  let busy = Promise.resolve();
  rmSync(socket, { force: true });
  http.createServer((request, response) => {
    let body = "";
    request.on("data", chunk => body += chunk);
    request.on("end", () => busy = busy.then(async () => {
      const [said, name, ...rest] = JSON.parse(body);
      if (name === "ping") return response.end("open");
      // The window answers the one who opened it and nobody else.
      if (said !== word) { response.statusCode = 403; return response.end("this window is someone else's: that is not its word"); }
      if (name === "close") { rmSync(socket, { force: true }); response.end("closed"); return setTimeout(end, 100); }
      try {
        response.end(await commands[name](rest));
      } catch (error) {
        response.statusCode = 500;
        response.end(String(error.message).split("\n")[0]);
      }
    }));
  }).listen(socket);
}

const [name, ...rest] = process.argv.slice(2);
if (name === "daemon") await daemon(rest[0], rest[1]);
else if (name === "open") {
  if (!rest[0]) { console.log("ui open URL: give the page's address"); process.exit(1); }
  // Open, or still waiting its turn for the graphics card: either way the window is taken.
  const taken = spawnSync("systemctl", ["--user", "is-active", unit], { encoding: "utf8" }).stdout.trim() === "active";
  if (taken || await ask(["", "ping"], 30_000)) {
    console.log("a session is already open: someone else is using the window. Wait until they have closed it, then open again.");
    process.exit(1);
  } else {
    const word = Array.from({ length: 4 }, () => "abcdefghkmnprstuvwxyz"[Math.floor(Math.random() * 21)]).join("");
    mkdirSync(shots, { recursive: true });
    spawnSync("systemctl", ["--user", "reset-failed", unit], { stdio: "ignore" });
    const started = spawnSync("systemd-run", ["--user", "--unit", unit, "-q", "-p", "MemoryMax=12G", "-p", "MemorySwapMax=0",
      `--setenv=PATH=${process.env.PATH}`, `--setenv=HOME=${process.env.HOME}`, `--working-directory=${here}`,
      "flock", lock, process.execPath, `${here}ui.mjs`, "daemon", rest[0], word], { encoding: "utf8" });
    if (started.status !== 0) { console.log(`could not start the browser: ${started.stderr}`); process.exit(1); }
    console.log("starting the browser (if someone else is using the graphics card, this waits for them) ...");
    const running = () => spawnSync("systemctl", ["--user", "is-active", unit], { encoding: "utf8" }).stdout.trim() === "active";
    while (running() && !await ask(["", "ping"], 5000)) await new Promise(resolve => setTimeout(resolve, 1000));
    console.log(running() ? `open, for at most ${minutes} minutes. Your window's word is ${word}: put it first in every command. Now: ui ${word} look`
      : "the browser did not start; tell the person who set this up");
    if (!running()) process.exit(1);
  }
} else if (!names.includes(rest[0])) {
  console.log(names.includes(name) ? `say your window's word first, the one open answered: ui WORD ${name} ...` : usage);
  process.exit(1);
} else {
  const answer = await ask([name, ...rest]);
  if (!answer) console.log(rest[0] === "close" ? "nothing was open" : "no browser is open. Start with: ui open URL");
  else console.log(answer.text);
  if (answer && !answer.ok) process.exit(1);
}
