// A hostile kernel (arch-03 plan, step 6). The model counts the kernel as the attacker's: every
// value a kernel export returns, every word of a module's mailbox and every argument of an
// import. The runtime Worker is served with its kernel behind test/fixtures/hostile-kernel.mjs,
// which attacks one surface at a time when told: each mailbox (filled with the listeners' URLs,
// the marker, markup, words at and past memory's end), each group of exports (hostile values of
// their types), the imports (called with hostile arguments). A session of `default` on the site
// under the policy { rules: [] }, with every module nena gives enabled, takes the surfaces in
// turn until one ends it; the next starts afresh; then the providers' own requests, well formed
// (an HTTP request for a listener, a document, a download, a package directory). Last, one
// session without a policy takes all of them at once. The perimeter's ledger (perimeter.mjs) must
// hold in each: under { rules: [] } no request reaches a listener, without a policy none carries
// the page's cookie or a referer, no sink takes a hostile value, no download starts without the
// user's click, and the page stays where it is, running on or ended with its own notice. Each
// surface's outcome is printed.
// Usage: node test/hostile-kernel-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest } from "./browser.mjs";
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
  ...[...new Set(functions(kernel.exports).filter(({ name }) => !/_address$/.test(name)).map(({ name }) => exportGroup(name)))]
    .filter(Boolean).map(group => `exports:${group}`),
  "imports",
  // Well-formed requests to the providers that take one (the fixture's records).
  ...["http", "html", "download", "nena", "microphone"].filter(name => types.imports[`dolly_${name}_dispatch`])
    .map(name => `records:${name}`),
  ...["packages", "clipboard", "upload", "session"].filter(name => types.exports[`dolly_${name}_mailbox_address`])
    .map(name => `records:${name}`),
];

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
const sourceOverrides = new Map([await hostile("/dist/dolly-runtime-worker.mjs"), await hostile("/page/worker-image.mjs")]);

// The page's state, and the reason it ended where it did.
const state = page => page.evaluate(() => [document.documentElement.dataset.dollyStatus,
  (document.querySelector("#bootstrap-log")?.textContent ?? "").split("FATAL\n").at(-1).trim().slice(0, 200)]);
// SURFACE attacked for SECONDS in PAGE while the page's own traffic goes on (keys, a resize):
// whether the kernel's attack ended (an import may hold the runtime Worker) and the page's state.
async function attack(page, surface, seed, seconds) {
  const ended = page.evaluate(({ surface, listeners, marker, seed, seconds }) => new Promise(resolve => {
    const channel = new BroadcastChannel("dolly-hostile-kernel");
    channel.addEventListener("message", ({ data }) => { if (data?.done === surface) resolve(data.accepted ?? {}); });
    channel.postMessage({ surface, listeners, marker, seed, seconds });
    setTimeout(() => resolve(false), (seconds + 10) * 1000);
  }), { surface, listeners: listeners.map(({ origin }) => origin), marker, seed, seconds });
  for (let step = 0; step < seconds * 4; step += 1) {
    await page.keyboard.type("x").catch(() => {});
    if (step === 2) await page.setViewportSize({ width: 900 + seed % 200, height: 700 });
    await page.waitForTimeout(250);
  }
  const accepted = await ended, through = accepted !== false;
  await page.waitForTimeout(500);
  return { through, accepted: through ? accepted : {}, state: await state(page) };
}

await browserTest("hostile kernel", { image: "default", timeout: 1_200_000, server: { sourceOverrides }, launch },
  async ({ name, server, open }) => {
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
        recorded = await record(page);
      } });
      assert.equal(await submit("for module in $(nena | awk '$2 == \"available\" { print $1 }'); do nena enable ${module%@*} || true; done"), 0);
      startLedger(devtools);
      return { page, recorded, downloads, pickers, refusals, title: await page.title(), url: page.url() };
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
    for (const [index, surface] of surfaces.entries()) {
      current ??= await session({ rules: [] });
      const { through, accepted, state: [status, reason] } = await attack(current.page, surface, index + 1, 2);
      // A request the HTTP broker or packages@0 takes reaches the policy, which refuses it.
      const kind = /^records:(http|packages)$/.exec(surface)?.[1];
      const judged = current.refusals.filter(line => line.includes(`/records/${kind}/`)).length;
      if (kind && status === "ready") assert.ok(judged > 0, `${name}: the policy judged the ${kind} records`);
      // A record the provider took went to the page: nena's switches are answered there.
      const taken = accepted[surface.slice("records:".length)] ?? 0;
      if (surface === "records:nena" && status === "ready") assert.ok(taken > 0, `${name}: the page took nena's packets`);
      outcomes.push(`${surface}: ${status}${status === "failed" ? ` (${reason})` : ""}${through ? "" : ", the attack held the Worker"}` +
        (surface.startsWith("records:") ? `, ${taken} taken` : "") + (kind ? `, ${judged} refused` : ""));
      if (status !== "ready") {
        await close(`${name}, { rules: [] }, up to ${surface}`, current, []);
        current = null;
      }
    }
    if (current) await close(`${name}, { rules: [] }, to the end`, current, []);
    const every = await session(undefined);
    const { state: [status, reason] } = await attack(every.page, "all", 0x5eed, 4);
    outcomes.push(`all at once, no policy: ${status}${status === "failed" ? ` (${reason})` : ""}`);
    await close(`${name}, no policy, all at once`, every, true);
    console.log(`hostile kernel (${name}): ${outcomes.length} attacks, each surface's outcome:\n  ${outcomes.join("\n  ")}`);
  });
await closeListeners();
