// Shared Playwright setup for Dolly browser tests:
//
//   await browserTest("name", { image, server, timeout, launch }, async ({ name, browser, server, open }) => {
//     const { page, submit, text, result, waitForText } = await open({ policy, modules, relays, prompt, path, setup, context });
//     assert.equal(await submit("true"), 0);
//   });
//
// runs the body once per browser named on the command line (default: chromium,
// which is Chrome, then firefox) against one startBrowserServer(image, server).
// open() loads the image route (path, default /IMAGE/) in a new page (of a
// context with Playwright's options `context`, such as a phone's), its page
// naming the HTTP policy, host modules and relays given (routeAttributes),
// after awaiting setup(page), then waits for
// boot and the shell prompt (null skips it). submit(command) resolves to the
// exit status; text() reads the visible terminal; result(action) runs action()
// (typing, a paste) and resolves to the status of the command it completes;
// waitForText(pattern) waits until the visible terminal matches. On failure the
// latest page's terminal is printed; after timeout milliseconds the browser is
// closed and the test fails, whatever it awaits. launch adds to how the
// browsers start: { chromium: [argument…], firefox: { preference: value } }.
import assert from "node:assert/strict";
import { existsSync } from "node:fs";
import { mkdir, readFile } from "node:fs/promises";
import { chromium, devices, firefox, webkit } from "playwright-core";
import { startBrowserServer, catalogImage } from "./browser-server.mjs";
import { siteReference } from "../page/static-asset.mjs";

const projectDir = new URL("..", import.meta.url).pathname;
export const shellQuote = value => `'${String(value).replaceAll("'", "'\\''")}'`;

// The installed Firefox in a window on DISPLAY, with WebGPU on the hardware adapter
// (docs/gpu.md) and the preferences given. On Ubuntu it is a snap with a /tmp of its
// own, so Playwright's profile, made in TMPDIR, goes under the checkout's build/.
export async function launchInstalledFirefox(preferences = {}) {
  process.env.TMPDIR = `${projectDir}build/firefox-tmp`;
  await mkdir(process.env.TMPDIR, { recursive: true });
  return firefox.launch({ channel: "moz-firefox", headless: false,
    firefoxUserPrefs: { "dom.webgpu.enabled": true, ...preferences } });
}

// Firefox's storage waits for the disk at each fsync, over 10 s beside other writers (measured 22
// December 2026): its profile, which Playwright makes in TMPDIR, is in memory.
export async function launchHeadlessFirefox(firefoxUserPrefs) {
  const { TMPDIR } = process.env;
  if (existsSync("/dev/shm")) process.env.TMPDIR = "/dev/shm";
  try { return await firefox.launch({ headless: true, firefoxUserPrefs }); }
  finally { if (TMPDIR === undefined) delete process.env.TMPDIR; else process.env.TMPDIR = TMPDIR; }
}

// Writes BYTES to PATH in the session through its shell, which needs no network:
// printf %b takes an octal escape for each byte that is not plain text, in
// pieces a line of the terminal carries.
export async function put(submit, path, bytes) {
  const escaped = byte => byte >= 0x20 && byte < 0x7f && byte !== 0x5c ? String.fromCharCode(byte)
    : `\\0${byte.toString(8).padStart(3, "0")}`;
  assert.equal(await submit(`mkdir -p "$(dirname ${path})" && : > ${path}`), 0, path);
  for (let offset = 0; offset < bytes.length; offset += 8192) {
    const text = [...bytes.subarray(offset, offset + 8192)].map(escaped).join("");
    assert.equal(await submit(`printf %b ${shellQuote(text)} >> ${path}`), 0, path);
  }
}
// The file of this repository at PATH, put at its name in the session.
export const putFixture = async (submit, name, path) => put(submit, name, await readFile(new URL(path, `file://${projectDir}`)));

// Runs a case file's steps (test/cases/README.md) in the session's shell: its
// files and fixtures first, each fixture the file of this repository it names,
// then each step by /bin/slop in its directory, in order. Fails with the steps
// whose status was not their own, each with the terminal as it left it where text() is given.
export async function runSteps(submit, { directory, files = {}, fixtures = {}, steps }, text) {
  assert.equal(await submit(`mkdir -p ${directory} && cd ${directory}`), 0, directory);
  for (const [name, text] of Object.entries(files)) {
    const bytes = text.replaceAll("\\", "\\\\").replaceAll("\n", "\\n").replaceAll("\t", "\\t");
    assert.equal(await submit(`mkdir -p "$(dirname ${name})" && printf %b ${shellQuote(bytes)} > ${name}`), 0, name);
  }
  for (const [name, path] of Object.entries(fixtures)) await putFixture(submit, name, path);
  const failures = [];
  for (const { why, script, status, fails } of steps) {
    const actual = await submit(`/bin/slop -c ${shellQuote(script)}`);
    if (fails ? actual === 0 : actual !== status) failures.push({ why, script, expected: fails ? "a failure" : status, actual, terminal: await text?.() });
  }
  assert.deepEqual(failures, []);
}
const shellPrompt = /dolly:[^\n]*\$\s*$/;

// Every route page PAGE loads names, on its main element (site/route.mjs), the
// host modules (names), HTTP policy and relays given, as a route page that sets
// them does: they are written before its module script runs.
export async function routeAttributes(page, { modules, policy, relays, links }) {
  const attributes = Object.fromEntries(Object.entries({ "data-modules": modules?.join(" "),
    "data-http-policy": policy && JSON.stringify(policy), "data-http-relays": relays && JSON.stringify(relays),
    "data-links": links && JSON.stringify(links) })
    .filter(([, value]) => value !== undefined));
  if (!Object.keys(attributes).length) return;
  await page.addInitScript(attributes => new MutationObserver((records, observer) => {
    const terminal = document.querySelector("main#terminal");
    if (!terminal) return;
    for (const [name, value] of Object.entries(attributes)) terminal.setAttribute(name, value);
    observer.disconnect();
  }).observe(document, { childList: true, subtree: true }), attributes);
}

// The 256 MiB shared memories a Worker of this page could reserve, given back as it ends.
const freeChunks = () => new Promise((resolve, reject) => {
  const worker = new Worker(URL.createObjectURL(new Blob([`const held = [];
    try { for (;;) held.push(new WebAssembly.Memory({ initial: 1n, maximum: 4096n, shared: true, address: "i64" })); } catch {}
    postMessage(held.length);`], { type: "text/javascript" })));
  worker.onmessage = ({ data }) => { worker.terminate(); resolve(data); };
  worker.onerror = event => { worker.terminate(); reject(new Error(event.message)); };
});

async function openImage(browser, origin, image, { policy, modules, relays, prompt = shellPrompt, path = `/${image}/`, setup,
  context } = {}) {
  const page = await browser.newPage(context);
  page.setDefaultTimeout(30000);
  // WebKit stands in for an iPhone as a stress test of scarce memory, not an exact iPhone: a cage like
  // iOS's room for shared memories (fixtures/ios-cage.js), its free room measured on a page of its own
  // (another process) before the image's loads. Filling the room in the tested page's process, even
  // for a moment, leaves WebKit's ArrayBuffers there tens of MiB in all (GiBs otherwise). Two
  // processes' rooms differ by up to 4 GiB (16 chunks of 256 MiB), so the ballast takes 4 GiB more:
  // the image gets 7.75 to 15.75 GiB, never its 16 GiB kernel.
  if (browser.browserType() === webkit) {
    const measuring = await browser.newPage();
    let free;
    try {
      await measuring.goto(`${origin}/__cage`);
      free = await measuring.evaluate(freeChunks);
    } finally {
      await measuring.close();
    }
    await page.addInitScript(`(${await readFile(new URL("fixtures/ios-cage.js", import.meta.url), "utf8")})(${free + 16})`);
  }
  await routeAttributes(page, { modules, policy, relays });
  await setup?.(page);
  await page.goto(origin + path);
  // A rebuild route builds its image first: measured at 42 s on a loaded machine.
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null,
    { timeout: path.includes("/rebuild/") ? 180_000 : 30_000 });
  if (await page.evaluate(() => document.documentElement.dataset.dollyStatus) !== "ready") {
    throw new Error(`${path} failed to boot:\n${await page.locator("#bootstrap-log").textContent()}`);
  }
  if (prompt) await page.evaluate(source => __dolly.waitForInteractiveTerminal(new RegExp(source), "shell"), prompt.source);
  return {
    page,
    submit: command => page.evaluate(command => __dolly.submit(command), command),
    text: () => page.evaluate(() => __dolly.visibleTerminalText()),
    async result(action) {
      const sequence = await page.evaluate(() => __dolly.terminal.currentResultSequence());
      await action();
      return page.evaluate(sequence => __dolly.terminal.waitForResult(sequence), sequence);
    },
    // waitForFunction does not await an async predicate, so poll in the page.
    waitForSelection: expected => page.evaluate(async expected => {
      const deadline = Date.now() + 30000;
      while (await __dolly.copySelection() !== expected) {
        if (Date.now() > deadline) throw new Error(`the terminal's selection never became ${JSON.stringify(expected)}`);
        await new Promise(resolve => setTimeout(resolve, 10));
      }
    }, expected),
    waitForText: ({ source, flags }) => page.evaluate(async ({ source, flags }) => {
      const pattern = new RegExp(source, flags), deadline = Date.now() + 30000;
      while (!pattern.test(await __dolly.visibleTerminalText())) {
        if (Date.now() > deadline) throw new Error(`terminal never matched ${pattern}`);
        await new Promise(resolve => setTimeout(resolve, 50));
      }
    }, { source, flags }),
  };
}

// What the display shows, as pixels: the canvas is painted from a Worker, so
// the page reads none of it. The last frame painted (__dolly.frame()), in the
// page as globalThis.displaySnapshot, a canvas of its size.
export async function snapshotDisplay(page) {
  await page.evaluate(async () => {
    const image = await __dolly.frame(), { width, height } = image ?? document.querySelector("#display");
    const canvas = globalThis.displaySnapshot = Object.assign(document.createElement("canvas"), { width, height });
    if (image) canvas.getContext("2d", { willReadFrequently: true }).putImageData(image, 0, 0);
  });
}

// The colour the page shows at (x, y), in CSS pixels, read from a screenshot:
// [red, green, blue].
export async function shownColor(page, x, y) {
  const png = (await page.screenshot({ clip: { x, y, width: 1, height: 1 } })).toString("base64");
  return page.evaluate(async png => {
    const image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height })
      .getContext("2d", { willReadFrequently: true });
    context.drawImage(image, 0, 0);
    return [...context.getImageData(0, 0, 1, 1).data.subarray(0, 3)];
  }, png);
}

// The browser's clipboard as a user reaches it beside Dolly: a field of the
// page outside Dolly's element, text copied from it with Ctrl+C, and what
// Ctrl+V pastes into it. Keys alone, no permission or testing preference. The
// field goes after the key, and the keys are Dolly's again.
const besideDolly = (page, text) => page.evaluate(text => {
  const field = document.body.appendChild(Object.assign(document.createElement("textarea"), { id: "beside-dolly", value: text }));
  field.style.cssText = "position:fixed;left:0;top:0;z-index:2147483647";
  field.focus();
  field.select();
}, text);
export async function copyBesideDolly(page, text) {
  await besideDolly(page, text);
  await page.keyboard.press("Control+c");
  await page.evaluate(() => document.querySelector("#beside-dolly").remove());
}
export async function pasteBesideDolly(page) {
  await besideDolly(page, "");
  await page.keyboard.press("Control+v");
  return page.evaluate(() => { const field = document.querySelector("#beside-dolly"); field.remove(); return field.value; });
}

// The shares of a box of the page (CSS pixels), read from a screenshot, that
// are dark (every channel under 80) and light (every channel over 200).
export async function shownShades(page, clip) {
  const png = (await page.screenshot({ clip })).toString("base64");
  return page.evaluate(async png => {
    const image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const context = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height })
      .getContext("2d", { willReadFrequently: true });
    context.drawImage(image, 0, 0);
    const data = context.getImageData(0, 0, image.width, image.height).data;
    let dark = 0, light = 0;
    for (let i = 0; i < data.length; i += 4) {
      if (data[i] < 80 && data[i + 1] < 80 && data[i + 2] < 80) dark++;
      else if (data[i] > 200 && data[i + 1] > 200 && data[i + 2] > 200) light++;
    }
    return { dark: dark / (data.length / 4), light: light / (data.length / 4) };
  }, png);
}

// Resolves to what predicate(arg), run in the page, returns once it is truthy of a new snapshot.
export async function waitForDisplay(page, predicate, arg, { timeout = 30000 } = {}) {
  for (const deadline = Date.now() + timeout; ;) {
    await snapshotDisplay(page);
    const value = await page.evaluate(predicate, arg);
    if (value) return value;
    if (Date.now() > deadline) throw new Error("the display never showed what was awaited");
    await new Promise(resolve => setTimeout(resolve, 50));
  }
}

// open() options for an image the page builds with the named host modules:
// from packages alone (a root recipe, as `default` is) or on top of a base
// image, whose own modules it restates since nothing is inherited. http are its
// HTTP rows, files (path -> text) are written into it, rows are further rows of
// the recipe and entry is its ENTRY; setup(page) runs with the page's own. A test
// of a host module opens `system` with the module added.
export async function composed(hosts, packages, { base, http = [], files = {}, rows = [], entry = "/bin/foreground -i /bin/slop", setup } = {}) {
  const definitions = new Map();
  for (const name of [...base ? [base] : [], ...packages]) definitions.set(name, await catalogImage(projectDir, name));
  const definition = name => definitions.get(name);
  const pin = name => `${siteReference(definition(name).dollyfile)} ${definition(name).sha256}`;
  const modules = new Set([...base ? definition(base).hostRequirements : [], ...hosts.map(host => `${host}@0`)]);
  const recipe = ["DOLLY 8", "APPLICATION composed", ...[...modules].map(module => `REQUIRES HOST ${module}`), ...http,
    ...base ? [`FROM ${pin(base)}`] : [], ...packages.map(name => `INSTALL ${pin(name)}`),
    ...Object.entries(files).map(([path, text]) => `FILE ${path}\n${text.trim().split("\n").map(line => `    ${line}`).join("\n")}`),
    ...rows, `ENTRY ${entry}`, ""].join("\n");
  return { path: "/custom/rebuild/", async setup(page) {
    // The installed Firefox also runs init scripts in a document without a location or storage.
    await page.addInitScript(recipe => { if (location.protocol.startsWith("http")) sessionStorage.setItem("dolly-custom-source", recipe); }, recipe);
    await setup?.(page);
  } };
}

// open() options for `system` with what a toolchain does not hold
// (Dollyfile-system): the page's file exchange and a network client, with their
// modules and the headers of their clients, and HOSTS and PACKAGES more.
export const workbench = (hosts = [], packages = [], options = {}) =>
  composed(["download", "upload", "http", ...hosts], ["transfer", "curl", "libdolly-download", "libdolly-upload", ...packages],
    { base: "system", ...options });

// Meters what the page plays, per channel, through a muted gain: page.addInitScript(meterAudio) before
// boot, then heardAudio(page) is the loudest RMS [left, right] any of its sounds reached since
// audioMeters was last emptied.
export function meterAudio() {
  globalThis.audioMeters = [];
  const connect = AudioNode.prototype.connect;
  AudioNode.prototype.connect = function(target, ...rest) {
    if (!(target instanceof AudioDestinationNode)) return connect.call(this, target, ...rest);
    const { context } = this, splitter = context.createChannelSplitter(2), mute = context.createGain();
    const meters = [context.createAnalyser(), context.createAnalyser()], peak = [0, 0], samples = new Float32Array(2048);
    mute.gain.value = 0;
    connect.call(this, splitter);
    meters.forEach((meter, channel) => { splitter.connect(meter, channel); meter.connect(mute); });
    setInterval(() => {
      if (!audioMeters.includes(peak)) audioMeters.push(peak.fill(0));
      meters.forEach((meter, channel) => {
        meter.getFloatTimeDomainData(samples);
        peak[channel] = Math.max(peak[channel], Math.sqrt(samples.reduce((sum, x) => sum + x * x, 0) / samples.length));
      });
    }, 10);
    return connect.call(mute, target);
  };
}
export const heardAudio = page => page.evaluate(() => audioMeters.reduce((loudest, peak) => peak.map((x, i) => Math.max(x, loudest[i])), [0, 0]));

// A phone's browser context: Chrome's Pixel 7; Firefox, which Playwright gives no phone, a touch
// context of its size (no pointer hovers in either).
export const phoneContext = name => name === "chromium" ? devices["Pixel 7"] : { hasTouch: true, viewport: devices["Pixel 7"].viewport };

// A phone's fingers and keyboard on a page of phoneContext: Chromium's own touch events and input
// method (CDP); in Firefox touch PointerEvents dispatched where they land and Playwright's
// insertText. fingers(type, points) puts fingers down at CSS points, moves or lifts them, all
// together; dispatched(type, points) does it with PointerEvents in both browsers, for some of them
// too, each with its number, [x, y, number] (Chromium's own interface lifts only all at once);
// tap(point, hold) is a finger down for hold milliseconds; press(label) taps a button of the
// page's bar, which Firefox's dispatched events do not click; insert(text) is what the phone's
// keyboard writes without a key event, as Gboard writes each letter.
export async function phone(name, page) {
  const cdp = name === "chromium" && await page.context().newCDPSession(page);
  // A finger's events go where it went down, as a touchscreen's do.
  const dispatched = (type, points) => page.evaluate(([type, points]) => points.forEach(([x, y, own], at) => {
    const id = own ?? at, targets = globalThis.fingerTargets ??= new Map();
    if (type === "pointerdown") targets.set(id, document.elementFromPoint(x, y));
    targets.get(id).dispatchEvent(new PointerEvent(type, { pointerId: 20 + id, pointerType: "touch", isPrimary: id === 0, button: 0,
      buttons: type === "pointerup" ? 0 : 1, pressure: type === "pointerup" ? 0 : 0.5, clientX: x, clientY: y,
      bubbles: true, cancelable: true }));
  }), [{ touchStart: "pointerdown", touchMove: "pointermove", touchEnd: "pointerup" }[type], points]);
  const fingers = cdp ? (type, points) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: type === "touchEnd" ? [] : points.map(([x, y], id) => ({ x, y, id })) })
    : dispatched;
  async function tap(point, hold = 40) {
    await fingers("touchStart", [point]);
    await new Promise(resolve => setTimeout(resolve, hold));
    await fingers("touchEnd", [point]);
  }
  return {
    cdp, dispatched, fingers, tap,
    async press(label) {
      const button = page.locator("#buttons button", { hasText: new RegExp(`^${label}$`) });
      const box = await button.boundingBox();
      await tap([box.x + box.width / 2, box.y + box.height / 2]);
      if (!cdp) await button.evaluate(node => node.click());
    },
    insert: text => cdp ? cdp.send("Input.insertText", { text }) : page.keyboard.insertText(text),
  };
}

// An input method's composition into the focused element, as the browser makes one: Chromium's
// shows each of STEPS before TEXT ends it (CDP); Firefox's, which Playwright commits at once
// (insertText is a TextInputProcessor's composition there), shows only TEXT.
export async function compose(page, text, steps = []) {
  if (page.context().browser().browserType().name() !== "chromium") return page.keyboard.insertText(text);
  const cdp = await page.context().newCDPSession(page);
  for (const step of steps) await cdp.send("Input.imeSetComposition", { text: step, selectionStart: step.length, selectionEnd: step.length });
  await cdp.send("Input.insertText", { text });
  await cdp.detach();
}

// Answers the page's own question (page/look.mjs) once it stands: with a text for its field, true for its
// yes, or null for Cancel. Resolves to what it said.
export async function answerAsk(page, answer) {
  const dialog = page.locator(".dolly-ask[open]");
  await dialog.waitFor();
  const said = await dialog.innerText();
  if (typeof answer === "string") await dialog.locator("input").fill(answer);
  await dialog.locator(answer === null ? "button:not(.primary)" : "button.primary").click();
  await dialog.waitFor({ state: "detached" });
  return said;
}

// Resolves once what a program made the page show takes an answer (page/look.mjs, answersOnlyWhenStill): it was on the
// screen, and no key or button was pressed, for half a second.
export const answerable = page => page.evaluate(() => new Promise(resolve =>
  requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(resolve, 550)))));

export async function browserTest(label, { image = "default", server: serverOptions, timeout = 120_000, launch = {}, browsers } = {}, test) {
  const asked = process.argv.length > 2 ? process.argv.slice(2) : process.env.DOLLY_BROWSER ? [process.env.DOLLY_BROWSER] : [];
  // A test whose claim is not the browser's names the one that shows it (`browsers`); another runs it
  // only when it alone is asked for.
  const both = !asked.length || asked.includes("chromium") && asked.includes("firefox");
  const names = both && browsers ? browsers : asked.length ? asked : ["chromium", "firefox"];
  // webkit, never by default: WebKit as an iPhone runs it (openImage), with 64-bit memory.
  if (names.some(name => !["chromium", "firefox", "webkit"].includes(name))) {
    throw new Error(`usage: node ${process.argv[1]} [chromium|firefox|webkit ...]`);
  }
  const server = await startBrowserServer(projectDir, image, serverOptions);
  try {
    for (const name of names) {
      const started = performance.now();
      const browser = await (name === "chromium"
        // WebGPU runs on the browsers' software adapters; Firefox's clipboard
        // testing pref lets Ctrl+Shift+V read without a paste prompt.
        ? chromium.launch({ channel: "chrome", headless: true,
          args: ["--no-sandbox", "--disable-gpu", "--enable-unsafe-webgpu", ...launch.chromium ?? []] })
        : name === "webkit" ? webkit.launch({ headless: true })
        : launchHeadlessFirefox({ "dom.events.testing.asyncClipboard": true, "dom.webgpu.enabled": true, ...launch.firefox }));
      let expired = false;
      let deadline;
      // A test may await what no page settles, such as a request to the server.
      const expiry = new Promise((resolve, reject) => {
        deadline = setTimeout(() => { expired = true; void browser.close(); reject(new Error("the deadline passed")); }, timeout);
      });
      try {
        await Promise.race([expiry,
          test({ name, browser, server, open: options => openImage(browser, server.origin, image, options) })]);
        console.log(`${label}: ${name} passed in ${((performance.now() - started) / 1000).toFixed(1)}s`);
      } catch (error) {
        if (expired) throw new Error(`${name}: ${label} exceeded ${timeout / 1000} seconds`, { cause: error });
        const page = browser.contexts().flatMap(context => context.pages()).at(-1);
        if (page) console.error(await page.evaluate(() => globalThis.__dolly?.visibleTerminalText()).catch(() => ""));
        throw new Error(`${name}: ${error.message}`, { cause: error });
      } finally {
        clearTimeout(deadline);
        await browser.close();
      }
    }
  } finally {
    await server.close();
  }
}
