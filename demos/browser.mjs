// Shared setup for demo browser tests, which drive one Chrome (or Firefox):
//
//   await demoTest("pi", { image: "pi-agent", server, timeout, webgpu, browser, launch }, async ({ server, open }) => {
//     const { page, run, start, waitText } = await open({ policy, prompt, path, setup, viewport, device });
//   });
//
// runs against one startBrowserServer(image, server) in headless Chrome, with a
// software WebGPU adapter when webgpu is set, in a Chrome window on DISPLAY with
// the GPU's adapter when it is "window", or Firefox when browser is "firefox" (the installed one
// in a window on DISPLAY when webgpu is "window"); launch adds Chrome
// arguments or Firefox preferences. open() loads the image
// route, its page naming the HTTP policy given (routeAttributes), after awaiting setup(page),
// then waits for boot and prompt (null skips it), returning the terminal
// helpers below and the prompting program's pid. On failure the latest page's
// terminal is printed; the browser is closed after timeout milliseconds.
import assert from "node:assert/strict";
import { mkdir } from "node:fs/promises";
import { chromium, firefox } from "playwright-core";
import { startBrowserServer } from "../test/browser-server.mjs";
import { launchInstalledFirefox, routeAttributes, shellQuote } from "../test/browser.mjs";
export { shellQuote, snapshotDisplay, waitForDisplay } from "../test/browser.mjs";
import { siteReference } from "../page/static-asset.mjs";

const projectDir = new URL("..", import.meta.url).pathname;
export const shellPrompt = /dolly:[^\n]*\$\s*$/;
export const recoveryPrompt = /Dolly: image entry exited; entering the recovery Slop shell\.[\s\S]*\ndolly:[^\n]*\$\s*$/;
// A command writing text to path in one line; the terminal submits each line apart.
export const writeCommand = (path, text) =>
  `printf '%s\\n' ${text.replace(/\n$/, "").split("\n").map(shellQuote).join(" ")} > ${path}`;
export const delay = milliseconds => new Promise(resolve => setTimeout(resolve, milliseconds));
// The box in which the page shows a graphics frame: the canvas fits the frame
// at its own shape, centred. scale is the box's CSS pixels per frame pixel.
export const frameBox = page => page.evaluate(() => {
  const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
  const scale = Math.min(bounds.width / canvas.width, bounds.height / canvas.height);
  return { x: bounds.left + (bounds.width - canvas.width * scale) / 2, y: bounds.top + (bounds.height - canvas.height * scale) / 2,
    width: canvas.width * scale, height: canvas.height * scale, scale };
});
// Where the page shows a graphics frame's pixel (x, y).
export async function framePoint(page, x, y) {
  const box = await frameBox(page);
  return [box.x + x * box.scale, box.y + y * box.scale];
}

// What each page wrote to its console, for a test that failed.
const pageSaid = new WeakMap();
// The page as it is now, for a test that failed: a screenshot in build/evidence, named here, the page's
// console, its status line and, where no program has the display, what Dolly's own terminal holds.
export async function pageState(page, name) {
  const path = `${projectDir}build/evidence/${name.replace(/[^a-z0-9]+/gi, "-")}-${Date.now()}.png`;
  await mkdir(`${projectDir}build/evidence`, { recursive: true });
  const shot = await page.screenshot({ path }).then(() => path, error => error.message);
  const dolly = await page.evaluate(async () => ({ status: document.documentElement.dataset.dollyStatus,
    line: document.querySelector("#session-status")?.textContent, terminal: globalThis.__dolly?.transport?.graphicsActive() ? "a program has the display" : await globalThis.__dolly?.visibleTerminalText(),
    boot: document.querySelector("#bootstrap-log")?.textContent })).catch(error => error.message);
  return `${name}: ${shot}\npage console:\n${(pageSaid.get(page) ?? []).join("\n")}\nDolly: ${JSON.stringify(dolly, null, 1)}`;
}

async function openImage(browser, origin, image, { policy, prompt = shellPrompt, path = `/${image}/`, setup,
  viewport = { width: 1280, height: 800 }, device } = {}) {
  // device is one of Playwright's devices: its screen, touch and name in place of the viewport.
  const context = await browser.newContext({ viewport, ...device });
  // Firefox has no clipboard permissions to grant.
  if (browser.browserType().name() === "chromium") {
    await context.grantPermissions(["clipboard-read", "clipboard-write"], { origin });
  }
  const page = await context.newPage();
  const said = [];
  page.on("console", message => said.push(`${message.type()}: ${message.text()}`));
  page.on("pageerror", error => said.push(`error: ${error.stack ?? error}`));
  pageSaid.set(page, said);
  page.setDefaultTimeout(60_000);
  await routeAttributes(page, { policy });
  await setup?.(page);
  await page.goto(origin + path);
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus),
    null, { timeout: 180_000 });
  if (await page.evaluate(() => document.documentElement.dataset.dollyStatus) !== "ready") {
    throw new Error(`${path} failed to boot:\n${await page.locator("#bootstrap-log").textContent()}`);
  }
  const terminal = terminalHelpers(page);
  return { ...terminal, pid: prompt ? await terminal.prompt(prompt) : 0 };
}

// Commands and keys for a booted Dolly page.
function terminalHelpers(page) {
  // A runtime that ended (the page's FATAL) says why in the error, not only "host providers closed".
  const submit = command => page.evaluate(command => __dolly.submit(command), command).catch(async error => {
    const fatal = await page.evaluate(() => document.documentElement.dataset.dollyStatus === "failed"
      ? document.querySelector("#bootstrap-log")?.textContent.split("FATAL").pop().trim() : null).catch(() => null);
    if (fatal) error.message += `\nthe runtime ended: ${fatal}`;
    throw error;
  });
  const text = () => page.evaluate(() => __dolly.visibleTerminalText());
  // Clicks the first cell with Shift, as a user would, to drop the selection
  // text() leaves: Shift keeps the click from a program that asked for the mouse.
  const clearSelection = () => page.evaluate(() => {
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    const x = paddingX + Math.floor(cellWidth / 2), y = paddingY + Math.floor(cellHeight / 2);
    __dolly.inputTransport.pushPointer(x, y, 1, { shiftKey: true });
    __dolly.inputTransport.pushPointer(x, y, 0, { shiftKey: true });
  });
  return {
    page, submit, text,
    async run(command, status = 0) { assert.equal(await submit(command), status, `${command}\n${await text()}`); },
    // Submits without waiting; status stays null until the command exits.
    start(command) {
      const running = { status: null };
      running.done = submit(command).then(status => running.status = status);
      running.done.catch(() => {}); // A closing page rejects commands nobody awaits.
      return running;
    },
    // Waits for an idle foreground program other than previousPid showing pattern.
    prompt: (pattern, previousPid = 0) => page.evaluate(([source, flags, previousPid]) =>
      __dolly.waitForInteractiveTerminal(new RegExp(source, flags), "terminal prompt", previousPid),
    [pattern.source, pattern.flags, previousPid]),
    async waitText(pattern, timeout = 60_000) {
      const deadline = Date.now() + timeout;
      let visible;
      while (!pattern.test(visible = await text())) {
        if (Date.now() > deadline) throw new Error(`terminal never showed ${pattern}:\n${visible}`);
        await delay(100);
      }
      await clearSelection();
      return visible;
    },
    // Types into the terminal's input ring in chunks it accepts.
    async input(value) {
      for (let offset = 0; offset < value.length; offset += 64) {
        assert.equal(await page.evaluate(chunk => __dolly.input(chunk), value.slice(offset, offset + 64)), true);
        await delay(10);
      }
    },
  };
}

// Leaves a game-agent game (classicube) through its exit control for the shell.
export async function leaveGame({ page, prompt }) {
  await page.waitForFunction(() => __dolly.graphicsActive &&
    document.querySelector("#display").width === 1280 && document.querySelector("#display").height === 960);
  const box = await page.locator("#display").boundingBox();
  await page.mouse.click(box.x + box.width * 975 / 1280, box.y + box.height * 934 / 960);
  await prompt(shellPrompt);
}

// Saves the file that offer() (a download command or an in-app export) asks
// Dolly to offer, with the user's click on its Save button.
export async function acceptDownload(page, offer) {
  const saved = page.waitForEvent("download");
  await offer();
  await page.locator("#downloads button").first().click();
  return saved;
}

// A setup() that sends the page's fetches of origin to target + path instead,
// after the broker has admitted them, so fixtures stand in for real services.
export const redirectFetch = (origin, target) => page => page.addInitScript(([origin, target]) => {
  const fetch = globalThis.fetch.bind(globalThis);
  globalThis.fetch = (input, init) => {
    const url = new URL(input instanceof Request ? input.url : String(input), location.href);
    return fetch(url.origin === origin ? target + url.pathname : input, init);
  };
}, [origin, target]);

// open() options for a headless build image with the terminal display and
// HTTP added, built in the page by the custom image route; more names the
// modules of programs the test builds there (dso@0 for a -rdynamic host) and
// packages what it installs for them.
export async function displayProbe(image, more = [], packages = []) {
  const { default: catalog } = await import("../dist/dolly-images.json", { with: { type: "json" } });
  const pin = name => {
    const { dollyfile, sha256 } = catalog.images.find(definition => definition.image === name);
    return `${siteReference(dollyfile)} ${sha256}`;
  };
  // Host requirements are never inherited: restate the base's, plus the terminal's.
  const hosts = [...new Set([...catalog.images.find(definition => definition.image === image).hostRequirements,
    "display@0", "input@0", ...more])].sort();
  const recipe = ["DOLLY 8", "APPLICATION display-probe", ...hosts.map(host => `REQUIRES HOST ${host}`), `FROM ${pin(image)}`,
    ...packages.map(name => `INSTALL ${pin(name)}`),
    ...["/usr/lib/libdisplay.so", "/usr/share/fonts/IosevkaTerm-SemiBold.ttf"]
      .map(path => `COPY ${pin("ghostty-build")} ${path} ${path}`),
    "EXPORTS LIB display /usr/lib/libdisplay.so", "EXPORTS ENV DOLLY_DISPLAY_LIBRARY /usr/lib/libdisplay.so",
    "ENTRY /bin/foreground -i /bin/slop", ""].join("\n");
  return { path: "/custom/rebuild/",
    setup: page => page.addInitScript(recipe => sessionStorage.setItem("dolly-custom-source", recipe), recipe) };
}

// open() options for an application built in the page from `system` plus the
// named packages, as `amy install` composes a session.
export async function installProbe(...packages) {
  const { default: catalog } = await import("../dist/dolly-images.json", { with: { type: "json" } });
  const pin = name => {
    const { dollyfile, sha256 } = catalog.images.find(definition => definition.image === name);
    return `${siteReference(dollyfile)} ${sha256}`;
  };
  // system's modules and those the packages need: nothing is inherited.
  const hosts = [...new Set(["system", ...packages].flatMap(name =>
    catalog.images.find(definition => definition.image === name).hostRequirements))].sort();
  const recipe = ["DOLLY 8", "APPLICATION install-probe", ...hosts.map(host => `REQUIRES HOST ${host}`), `FROM ${pin("system")}`,
    ...packages.map(name => `INSTALL ${pin(name)}`), "ENTRY /bin/foreground -i /bin/slop", ""].join("\n");
  return { path: "/custom/rebuild/",
    setup: page => page.addInitScript(recipe => sessionStorage.setItem("dolly-custom-source", recipe), recipe) };
}

// Meters each sound source the page plays, per channel, through a muted gain,
// as test/audio-browser.mjs does: page.addInitScript(meterAudio) before boot,
// then heardAudio(page) is the loudest RMS [left, right] any source reached.
export function meterAudio() {
  globalThis.audioMeters = [];
  const nativeSource = AudioContext.prototype.createBufferSource;
  AudioContext.prototype.createBufferSource = function() {
    const source = nativeSource.call(this), splitter = this.createChannelSplitter(2);
    const mute = this.createGain(); mute.gain.value = 0; mute.connect(this.destination);
    const meters = [this.createAnalyser(), this.createAnalyser()];
    source.connect(splitter);
    meters.forEach((meter, channel) => { splitter.connect(meter, channel); meter.connect(mute); });
    const peak = [0, 0], samples = new Float32Array(2048);
    const timer = setInterval(() => meters.forEach((meter, channel) => {
      meter.getFloatTimeDomainData(samples);
      peak[channel] = Math.max(peak[channel], Math.sqrt(samples.reduce((sum, x) => sum + x * x, 0) / samples.length));
    }), 10);
    source.addEventListener("ended", () => clearInterval(timer));
    audioMeters.push(peak);
    const connect = source.connect;
    source.connect = function(target, ...args) {
      return connect.call(this, target === this.context.destination ? mute : target, ...args);
    };
    return source;
  };
}
export const heardAudio = page => page.evaluate(() => audioMeters.reduce((loudest, peak) => peak.map((x, i) => Math.max(x, loudest[i])), [0, 0]));

export const gpuWindow = ["--ozone-platform=x11", "--enable-unsafe-webgpu", "--use-angle=vulkan", "--enable-features=Vulkan,VulkanFromANGLE"];
export async function demoTest(label, { image, server: serverOptions, timeout = 300_000, webgpu = false,
  browser: browserName = "chromium", launch } = {}, test) {
  const server = await startBrowserServer(projectDir, image, serverOptions);
  const started = performance.now();
  const browser = await (browserName === "firefox" ? webgpu === "window" ? launchInstalledFirefox(launch)
    : firefox.launch({ headless: true, firefoxUserPrefs: launch })
    : chromium.launch({ channel: "chrome", headless: webgpu !== "window",
      args: ["--no-sandbox", ...webgpu === "window" ? gpuWindow : ["--disable-gpu", ...webgpu ? ["--enable-unsafe-webgpu"] : []],
        ...launch ?? []] }));
  let expired = false;
  const deadline = setTimeout(() => { expired = true; void browser.close(); }, timeout);
  try {
    await test({ server, open: options => openImage(browser, server.origin, image, options) });
    console.log(`${label}: ${browserName} passed in ${((performance.now() - started) / 1000).toFixed(1)}s`);
  } catch (error) {
    if (expired) throw new Error(`${label} exceeded ${timeout / 1000} seconds`, { cause: error });
    const page = browser.contexts().flatMap(context => context.pages()).at(-1);
    if (page) console.error(await page.evaluate(() => globalThis.__dolly?.visibleTerminalText()).catch(() => ""));
    throw error;
  } finally {
    clearTimeout(deadline);
    await browser.close();
    await server.close();
  }
}
