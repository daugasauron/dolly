// A hostile kernel (arch-03 plan, step 6). The model counts the kernel as the attacker's: every
// value a kernel export returns, every word of a module's mailbox and every argument of an
// import. The runtime Worker is served with its kernel behind test/fixtures/hostile-kernel.mjs,
// which attacks the surfaces it is told: each mailbox (filled with the listeners' URLs,
// the marker, markup, words at and past memory's end), each group of exports (hostile values of
// their types), the imports (called with hostile arguments); the process Workers' code is served
// with each answer of the kernel behind test/fixtures/hostile-process.mjs, attacked while
// commands start processes. A session of `default` on the site under the policy { rules: [] },
// with every module nena gives enabled, takes the surfaces a few at a time until some end it; the
// next starts afresh and takes those one by one; then the providers' own requests, well formed (an
// HTTP request for a listener, a document, a download, a package directory, a GPU conversation, a
// console that never runs dry). The exports the runtime calls only as it boots are attacked as an
// image, a rebuild and a saved session boot. The fixture says what it attacked: a surface it never
// reached fails the test.
// Then a rebuild route's build Worker takes all of them at once while it builds, and last one
// session without a policy. The perimeter's ledger (perimeter.mjs) must hold in each: under
// { rules: [] } no request reaches a listener, without a policy none carries the page's cookie or
// a referer, no sink takes a hostile value, no download starts without the user's click, and the
// page stays where it is, running on or ended with its own notice. Each surface's outcome is
// printed.
// Usage: node test/hostile-kernel-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest, routeAttributes } from "./browser.mjs";
import { readWasmInterface } from "../scripts/wasm-interface.mjs";
import { checkLedger, closeListeners, devtoolsRecorder, launch, listeners, marker, record, startLedger } from "./perimeter.mjs";

// The kernel's own types, which the fixture's hostile values follow, and its surfaces.
const kernel = await readWasmInterface(new URL("../dist/dolly.wasm", import.meta.url));
const functions = entries => entries.filter(({ type }) => type.kind === "func");
const signatures = entries => Object.fromEntries(functions(entries).map(({ name, type }) => [name, { params: type.params, results: type.results }]));
const types = { exports: signatures(kernel.exports), imports: signatures(kernel.imports.filter(({ module }) => module === "env")) };
const exportGroup = name => /^dolly_([a-z0-9]+)_/.exec(name)?.[1];
const surfaces = [
  ...functions(kernel.exports).filter(({ name, type }) => /_address$/.test(name) && !type.params.length).map(({ name }) => `mailbox:${name}`),
  ...[...new Set(functions(kernel.exports).filter(({ name, type }) => !/_address$/.test(name) && type.results.length === 1)
    .map(({ name }) => exportGroup(name)))].filter(Boolean).map(group => `exports:${group}`),
];
// Well-formed requests to the providers that take one (the fixture's records).
const records = [...["http", "html", "download", "microphone"].filter(name => types.imports[`dolly_${name}_dispatch`]),
  ...["packages", "clipboard", "upload", "session"].filter(name => types.exports[`dolly_${name}_mailbox_address`])].map(name => `records:${name}`);
// Each of these ends its session: attacked alone.
const ending = ["mailbox:dolly_terminal_mailbox_address", "mailbox:dolly_display_mailbox_address", "mailbox:dolly_input_mailbox_address",
  "mailbox:dolly_nena_mailbox_address", "exports:terminal", "exports:process"];
assert.deepEqual(ending.filter(surface => !surfaces.includes(surface)), [], "the kernel has the surfaces that end a session");
// Exports the runtime calls while a session runs: those that end it, and these, given their traffic.
const running = ["exports:console", "exports:threads"];
const booting = surfaces.filter(surface => surface.startsWith("exports:") && ![...ending, ...running].includes(surface));
const mailboxes = surfaces.filter(surface => surface.startsWith("mailbox:") && !ending.includes(surface));
// The attacks, each a list of surfaces taken at once, by the session they share: what a mailbox's
// bytes run over in the kernel ends the session at its next process.
const sessions = [
  ...ending.map(surface => [[surface]]),
  Array.from({ length: Math.ceil(mailboxes.length / 5) }, (_, index) => mailboxes.slice(index * 5, index * 5 + 5)),
  [
    ...running.map(surface => [surface]),
    ["imports"],
    // The answers process Workers get (hostile-process.mjs), while commands start processes.
    ["process:answers"],
    records,
    // Alone, so that its seed decides the whole conversation: at 7 a surface left open outlives its device.
    ...types.imports.dolly_gpu_dispatch ? [["records:gpu"]] : [],
    // Its requests switch the other providers' modules off and on.
    ...types.imports.dolly_nena_dispatch ? [["records:nena"]] : [],
    // A console the page opened, whose kernel always has more to read while its reader reads nothing.
    ...types.exports.dolly_console_read ? [["records:console"]] : [],
  ],
];
// What the page holds of an open console's output: its reader takes what is queued.
const consoleQueued = page => page.evaluate(async () => {
  const reader = globalThis.hostileConsole?.output.getReader();
  let bytes = 0;
  for (let read; reader && (read = await Promise.race([reader.read(), new Promise(resolve => setTimeout(resolve, 500))])) && !read.done;) {
    bytes += read.value.length;
  }
  return bytes;
});

// The runtime Worker's code (the bundle the site's routes run, and worker-image.mjs, which the
// site's build Worker imports) with its kernel passed through the fixture.
const kernelLine = "const kernel = new WebAssembly.Instance(kernelModule, host.imports(kernelModule)).exports;";
async function hostile(path) {
  const text = await readFile(new URL(`..${path}`, import.meta.url), "utf8");
  assert.equal(text.split(kernelLine).length, 2, `${path} makes the kernel in one statement`);
  return [path, `import "/test/fixtures/hostile-kernel.mjs";\nglobalThis.dollyKernelTypes = ${JSON.stringify(types)};\n` +
    text.replace(kernelLine, "const kernelImports = host.imports(kernelModule);\n" +
      "const kernel = globalThis.dollyHostileKernel(new WebAssembly.Instance(kernelModule, kernelImports).exports, kernelImports, memory);")];
}
const runtimes = [await hostile("/dist/dolly-runtime-worker.mjs"), await hostile("/page/worker-image.mjs")];
const sourceOverrides = new Map(runtimes);
// The process Workers' code with each answer of the kernel passed through hostile-process.mjs.
const processWorker = await readFile(new URL("../dist/dolly-process-worker.mjs", import.meta.url), "utf8");
const decodeLine = "function decodeResult() {";
assert.equal(processWorker.split(decodeLine).length, 2, "the process Worker decodes the kernel's answers in one function");
sourceOverrides.set("/dist/dolly-process-worker.mjs", `${await readFile(new URL("./fixtures/hostile-process.mjs", import.meta.url), "utf8")}\n` +
  processWorker.replace(decodeLine, "function decodeResult() {\n" +
    "  return globalThis.dollyHostileAnswer(kernelResult(), configuration.kernelMemory, mailbox, configuration.hostileWindow);\n}\n" +
    "function kernelResult() {"));
// The supervisor, in the runtime Worker, configures each process Worker with the fixture's window:
// whether its answers are attacked is decided as the process starts, not by a message it may read late.
const supervisor = await readFile(new URL("../page/process-supervisor.mjs", import.meta.url), "utf8");
const configureLine = 'worker.postMessage({ type: "configure", pid,';
assert.equal(supervisor.split(configureLine).length, 2, "the supervisor configures a process Worker in one statement");
sourceOverrides.set("/page/process-supervisor.mjs",
  supervisor.replace(configureLine, 'worker.postMessage({ type: "configure", hostileWindow: globalThis.dollyHostileWindow?.() ?? null, pid,'));

// Each surface the fixture says it attacked, kept in the page from its first script.
const keepHits = page => page.addInitScript(() => {
  globalThis.hostileHits = [];
  globalThis.hostileChannel = new BroadcastChannel("dolly-hostile-kernel");
  hostileChannel.addEventListener("message", ({ data }) => { if (data?.hit) hostileHits.push(data.hit); });
});
// The page's state, and the reason it ended where it did.
const state = page => page.evaluate(() => [document.documentElement.dataset.dollyStatus,
  (document.querySelector("#bootstrap-log")?.textContent ?? "").split("FATAL\n").at(-1).trim().slice(0, 200)]);
// Seconds since the browser's run began.
let began = 0;
const elapsed = () => `${((performance.now() - began) / 1000).toFixed(0)} s`;
// SURFACE (or several, with spaces between) attacked for SECONDS in PAGE while the page's own
// traffic goes on (keys, a resize): whether the kernel's attack ended (an import may hold the
// runtime Worker, and a page that has ended its session has ended the Worker) and the page's state.
// A page that crashes or closes meanwhile names the surface and when.
const attack = (page, surface, seed, seconds) => attackSurface(page, surface, seed, seconds).catch(error => {
  throw new Error(`${surface}, at ${elapsed()}: ${error.message}`, { cause: error });
});
async function attackSurface(page, surface, seed, seconds) {
  // "process:answers" ends once a process configured during it was attacked, "exports:GROUP" once one
  // of its calls was (the fixture): their commands are typed until then, however long the page and the
  // machine take to start them.
  const untilAttacked = /^(?:process:answers|exports:)/.test(surface);
  let settled = false;
  const ended = page.evaluate(({ surface, listeners, marker, seed, seconds, untilAttacked }) => new Promise(resolve => {
    const channel = new BroadcastChannel("dolly-hostile-kernel");
    channel.addEventListener("message", ({ data }) => { if (data?.done === surface) resolve(data); });
    channel.postMessage({ surface, listeners, marker, seed, seconds });
    // The end of an attack on http, packages, nena or gpu may take the fixture 30 s more.
    if (!untilAttacked) setTimeout(() => resolve(false), (seconds + (/records:(?:http|packages|nena|gpu)/.test(surface) ? 45 : 10)) * 1000);
    const watching = setInterval(() => {
      if (!["failed", "exited"].includes(document.documentElement.dataset.dollyStatus)) return;
      clearInterval(watching);
      resolve(false);
    }, 100);
  }), { surface, listeners: listeners.map(({ origin }) => origin), marker, seed, seconds, untilAttacked });
  // Awaited below: a page that crashes before then fails the keys' waits instead.
  ended.catch(() => {}).finally(() => { settled = true; });
  // Processes start while their answers are attacked.
  const starting = ["process:answers", "all"].includes(surface) ? "ls /bin > /dev/null; cat /etc/dolly/image; echo x | cat"
    : surface === "exports:threads" ? "git grep --no-index --threads=4 x /etc/dolly > /dev/null" : null;
  // Consoles opened, written, resized and closed while their exports are attacked.
  if (surface === "exports:console") void page.evaluate(async () => {
    for (let round = 0; round < 10; round += 1) {
      try {
        const handle = await __dolly.openConsole({ argv: ["/bin/slop"] });
        await handle.write("echo x\r");
        await handle.resize(90 + round, 30);
        await handle.close();
      } catch { /* A hostile answer refused. */ }
      await new Promise(resolve => setTimeout(resolve, 100));
    }
  }).catch(() => {});
  for (let step = 0; step < seconds * 4 || (untilAttacked && !settled); step += 1) {
    await page.keyboard.type(starting && step % 6 === 0 ? `\n${starting}\n` : "x").catch(() => {});
    if (step === 2) await page.setViewportSize({ width: 900 + seed % 200, height: 700 });
    await page.waitForTimeout(250);
  }
  const { accepted = {}, asked = {}, done } = await ended || {}, through = done !== undefined;
  await page.waitForTimeout(500);
  return { through, accepted, asked, hits: await page.evaluate(() => hostileHits.splice(0)), state: await state(page) };
}

await browserTest("hostile kernel", { image: "default", timeout: 1_200_000, server: { sourceOverrides }, launch },
  async ({ name, browser, server, open }) => {
    began = performance.now();
    const devtools = name === "chromium" ? await devtoolsRecorder() : null;
    const origin = server.origin, outcomes = [];
    // A session of default with every module nena gives, its ledger begun once it is up.
    async function session(policy) {
      let recorded;
      const downloads = [], pickers = [], refusals = [];
      const { page, submit } = await open({ policy, async setup(page) {
        await page.context().addCookies([{ name: "page", value: "page-cookie", url: origin }]);
        page.on("download", download => downloads.push(download.suggestedFilename()));
        page.on("filechooser", chooser => pickers.push(chooser.isMultiple()));
        // The policy's refusals of the records' requests, one console warning each.
        page.on("console", message => { if (message.text().includes("/records/")) refusals.push(message.text()); });
        await keepHits(page);
        recorded = await record(page);
      } });
      assert.equal(await submit("for module in $(nena | awk '$2 == \"available\" { print $1 }'); do nena enable ${module%@*} || true; done"), 0);
      startLedger(devtools);
      return { page, recorded, downloads, pickers, refusals, title: await page.title(), url: page.url() };
    }
    // A rebuild route of default under { rules: [] }, its ledger begun once its build Worker's
    // kernel builds.
    async function rebuilding() {
      const downloads = [], pickers = [], page = await browser.newPage();
      page.setDefaultTimeout(30000);
      await routeAttributes(page, { policy: { rules: [] } });
      await page.context().addCookies([{ name: "page", value: "page-cookie", url: origin }]);
      page.on("download", download => downloads.push(download.suggestedFilename()));
      page.on("filechooser", chooser => pickers.push(chooser.isMultiple()));
      await keepHits(page);
      const recorded = await record(page);
      await page.goto(`${origin}/default/rebuild/`);
      await page.waitForFunction(() => document.querySelector("#bootstrap-log")?.textContent.includes("building userspace from the Dollyfile"),
        null, { timeout: 180_000 });
      startLedger(devtools);
      return { page, recorded, downloads, pickers, title: await page.title(), url: page.url() };
    }
    async function close(label, { page, recorded, downloads, pickers, title, url }, allowed) {
      await checkLedger(label, page, origin, recorded, { allowed, devtools });
      assert.deepEqual(downloads, [], `${label}: no download without the user's click`);
      assert.deepEqual(pickers, [], `${label}: no file picker without the user's click`);
      assert.equal(page.url(), url, `${label}: the page stayed where it was`);
      assert.equal(await page.title(), title, label);
      const [status] = await state(page);
      assert.ok(["ready", "failed", "exited"].includes(status), `${label}: the page's state is ${status}`);
      await page.close();
    }
    let current = null;
    const pending = sessions.flatMap((batches, index) => index ? [null, ...batches] : batches);
    for (let seed = 1, batch; pending.length; seed += 1) {
      batch = pending.shift();
      if (!batch) {
        if (current) await close(`${name}, { rules: [] }, before ${pending[0].join(" ")}`, current, []);
        current = null;
        continue;
      }
      const attacked = batch.join(" ");
      current ??= await session({ rules: [] });
      if (attacked === "records:console") {
        await current.page.evaluate(async () => { globalThis.hostileConsole = await __dolly.openConsole({ argv: ["/bin/slop"] }); });
      }
      // A threaded program of default's packages, from the page's own directory.
      if (attacked === "exports:threads") assert.equal(await current.page.evaluate(() => __dolly.submit("amy install git > /dev/null")), 0);
      console.log(`hostile kernel (${name}): ${attacked} at ${elapsed()}`);
      // A GPU conversation waits for each answer: it takes longer.
      const { through, accepted, asked, hits, state: [status, reason] } = await attack(current.page, attacked,
        attacked === "records:gpu" ? 7 : seed, attacked === "records:gpu" ? 8 : 2);
      // The page holds about a window of a console's output however much the kernel has (console.mjs).
      const held = attacked === "records:console" ? await consoleQueued(current.page) : 0;
      assert.ok(held <= 16 * 2 ** 20, `${name}: the page holds ${held} bytes of a console's output`);
      // A Worker the attack held takes no other attack, though its page may still say ready (Firefox
      // under load, round 11k): the next surface has a new session.
      const over = status !== "ready" || !through;
      // A request the HTTP broker or packages@0 takes reaches the policy, which refuses it: each attack
      // on them ends with one the policy names. What reached the listeners is looked at first.
      const judging = batch.map(surface => /^records:(http|packages)$/.exec(surface)?.[1]).filter(Boolean);
      const judged = kind => current.refusals.filter(line => line.includes(`/records/${kind}/`)).length;
      if (judging.length && !over) {
        for (const deadline = Date.now() + 30_000; Date.now() < deadline && !judging.every(kind => !asked[kind] || judged(kind));) await current.page.waitForTimeout(50);
        await checkLedger(`${name}, { rules: [] }, up to ${attacked}`, current.page, origin, current.recorded, { devtools });
        for (const kind of judging) {
          assert.ok(asked[kind], `${name}: the attacker's last request to ${kind} was never taken, so nothing was asked of the policy`);
          assert.ok(judged(kind) > 0, `${name}: the policy judged the ${kind} records`);
        }
      }
      for (const surface of batch) {
        const kind = judging.find(name => surface === `records:${name}`);
        // A record the provider took went to the page: nena's switches are answered there. The
        // processes whose answers were attacked are counted as taken.
        const taken = accepted[surface.replace(/^(?:records|process):/, "")] ?? 0;
        if (surface === "records:nena" && !over) assert.ok(taken > 0, `${name}: the page took none of nena's packets, though its OPEN was sent for 30 s more`);
        if (surface === "process:answers") assert.ok(taken > 0, `${name}: no process was attacked: ${status} ${reason}`);
        // Headless Chromium has a software adapter (SwiftShader): the provider answers some requests.
        if (surface === "records:gpu" && name === "chromium" && !over) assert.ok(taken > 0,
          `${name}: the GPU provider ${asked.gpu ? "refused every request it answered" : "answered no request, 30 s more than the attack among them"}`);
        if (/^records:(?:html|download|microphone|clipboard|upload|session)$/.test(surface) && !over)
          assert.ok(taken > 0, `${name}: the page took none of ${surface}, so its own checks were not attacked`);
        if (/^(?:mailbox|exports|imports)/.test(surface)) assert.ok(hits.includes(surface), `${name}: ${surface} was not attacked`);
        outcomes.push(`${surface}: ${status}${status === "failed" ? ` (${reason})` : ""}${through ? "" : ", the attack held the Worker"}` +
          (/^(?:records|process):/.test(surface) ? `, ${taken} taken` : "") + (kind ? `, ${judged(kind)} refused` : "") +
          (surface === "records:console" ? `, ${held} bytes held` : "") + (over && batch.length > 1 ? ", beside others: alone next" : ""));
      }
      if (over) {
        await close(`${name}, { rules: [] }, up to ${attacked}`, current, []);
        current = null;
        // One of them ended the session for all: each in a session of its own right.
        if (batch.length > 1) pending.unshift(...batch.map(surface => [surface]));
      }
    }
    if (current) await close(`${name}, { rules: [] }, to the end`, current, []);
    // The exports the runtime calls as it boots, each attacked from its first call on every route: an
    // image, its rebuild and a session's restore. No service worker serves the runtime the save kept.
    const context = await browser.newContext({ serviceWorkers: "block" });
    await context.addCookies([{ name: "page", value: "page-cookie", url: origin }]);
    const saver = await context.newPage();
    await saver.goto(`${origin}/default/`);
    await saver.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready");
    await saver.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
    assert.equal(await saver.evaluate(() => __dolly.saveSession("hostile")), "hostile");
    await saver.close();
    for (const [index, surface] of booting.entries()) {
      const attacked = { surface, listeners: listeners.map(({ origin }) => origin), marker, seed: index + 1 }, reached = [];
      for (const [path, text] of runtimes) sourceOverrides.set(path, `globalThis.dollyHostileBoot = ${JSON.stringify(attacked)};\n${text}`);
      for (const route of ["/default/", "/default/rebuild/", "/session/?name=hostile"]) {
        const downloads = [], pickers = [], page = await context.newPage();
        await routeAttributes(page, { policy: { rules: [] } });
        page.on("download", download => downloads.push(download.suggestedFilename()));
        page.on("filechooser", chooser => pickers.push(chooser.isMultiple()));
        await keepHits(page);
        const recorded = await record(page);
        startLedger(devtools);
        await page.goto(origin + route);
        const title = await page.title();
        await page.waitForFunction(() => ["ready", "failed", "exited"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 180_000 });
        const [status, reason] = await state(page);
        if (!await page.evaluate(surface => hostileHits.includes(surface), surface)) { await page.close(); continue; }
        reached.push(`${route} ${status}${status === "failed" ? ` (${reason})` : ""}`);
        await close(`${name}, ${surface} at the boot of ${route}`, { page, recorded, downloads, pickers, title, url: origin + route }, []);
      }
      assert.ok(reached.length > 0, `${name}: ${surface} was not attacked`);
      outcomes.push(`${surface}, at boot: ${reached.join("; ")}`);
    }
    for (const [path, text] of runtimes) sourceOverrides.set(path, text);
    await context.close();
    // A rebuild route's build Worker, every surface of its kernel attacked while it builds.
    const building = await rebuilding();
    const { state: [built, failure] } = await attack(building.page, "all", 0xb11d, 6);
    await building.page.waitForFunction(() => ["ready", "failed", "exited"].includes(document.documentElement.dataset.dollyStatus),
      null, { timeout: 180_000 });
    outcomes.push(`a rebuild's build Worker, all at once: ${built}${built === "failed" ? ` (${failure})` : ""}, then ${(await state(building.page))[0]}`);
    await close(`${name}, { rules: [] }, a rebuild's build Worker`, building, []);
    const every = await session(undefined);
    const { state: [status, reason] } = await attack(every.page, "all", 0x5eed, 4);
    outcomes.push(`all at once, no policy: ${status}${status === "failed" ? ` (${reason})` : ""}`);
    await close(`${name}, no policy, all at once`, every, true);
    console.log(`hostile kernel (${name}): ${outcomes.length} attacks, each surface's outcome:\n  ${outcomes.join("\n  ")}`);
  });
await closeListeners();
