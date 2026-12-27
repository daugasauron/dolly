import assert from "node:assert/strict";
import { browserTest, heardAudio, meterAudio, workbench } from "./browser.mjs";

// Counts what the page asks of the browser's inputs.
function countCaptures() {
  globalThis.captureRequests = 0;
  for (const name of ["getUserMedia", "getDisplayMedia"]) {
    const native = MediaDevices.prototype[name];
    MediaDevices.prototype[name] = function(...options) { ++captureRequests; return native.apply(this, options); };
  }
}

// Opens a stream on a page side created before any user activation. It runs
// on a page that never boots Dolly, because Chrome's page.evaluate activates.
async function queueBeforeActivation(origin) {
  if (location.origin !== origin) return;
  const { browser: audioHost } = await import("/host/audio/audio.mjs");
  globalThis.provider = audioHost({ send() {} });
  let resumeCalls = 0;
  const resume = AudioContext.prototype.resume;
  AudioContext.prototype.resume = function() { ++resumeCalls; return resume.call(this); };
  await provider.messages["audio-open"]({ scope: 1 });
  reportAutoplay({ activated: navigator.userActivation.hasBeenActive, resumeCalls });
}

// Counts the audio thread's nodes, which Chrome keeps, each with its ring, once they were connected.
function countNodes() {
  globalThis.audioNodes = 0;
  globalThis.AudioWorkletNode = class extends AudioWorkletNode { constructor(...options) { super(...options); ++audioNodes; } };
}

// system's host modules: the image under test adds the one it tests.
const fixtures = { "audio.c": "test/fixtures/audio.c", "audio-client-contract.c": "test/fixtures/audio-client-contract.c",
  "audio-client.c": "host/audio/client.c" };
await browserTest("audio", { image: "system", server: { fixtures } }, async ({ browser, server, open }) => {
  const blank = await browser.newPage();
  let reported;
  const autoplay = new Promise(resolve => { reported = resolve; });
  await blank.exposeFunction("reportAutoplay", result => reported(result));
  await blank.addInitScript(queueBeforeActivation, server.origin);
  await blank.goto(`${server.origin}/fixture/http.txt`);
  assert.deepEqual(await autoplay, { activated: false, resumeCalls: 0 });
  await blank.mouse.click(10, 10);
  await blank.waitForFunction(() => provider.page.audio.state === "running");
  await blank.evaluate(() => provider.dispose());
  await blank.waitForFunction(() => provider.page.audio.state === "closed");
  await blank.close();

  const errors = [];
  const { page, submit, text } = await open({
    policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] },
    ...await workbench(["audio"], ["libdolly-audio"], { setup: page => {
      page.on("pageerror", error => errors.push(error.message));
      return Promise.all([page.addInitScript(meterAudio), page.addInitScript(countCaptures), page.addInitScript(countNodes)]);
    } }) });
  await page.mouse.click(10, 10);
  // A host without audio@0 refuses audio images and requests.
  const selection = await page.evaluate(async () => {
    const { hostRegistry } = await import("/host/modules.mjs");
    const { hostModuleUrls } = await import("/host/manifests.mjs");
    const host = await (await hostRegistry(hostModuleUrls)).createHost("browser", ["runtime@0"], { send() {} });
    try {
      let denied;
      try { host.require(["audio@0"]); } catch (error) { denied = error.message; }
      return { enabled: __dolly.hostModules.includes("audio@0"), denied,
        handled: await host.handle({ type: "audio-request", packet: new Uint8Array(32) }) };
    } finally { host.dispose(); }
  });
  assert.equal(selection.enabled, true);
  assert.match(selection.denied, /audio@0/);
  assert.equal(selection.handled, false);
  const run = async command => assert.equal(await submit(command), 0, await text());
  for (const file of Object.keys(fixtures)) await run(`curl -fsS ${server.origin}/fixture/${file} -o /tmp/${file}`);
  await run("cc /tmp/audio.c -ldolly-audio -lm -o /tmp/audio");
  await run("cc -Ddolly_process_call=audio_test_call /tmp/audio-client-contract.c /tmp/audio-client.c -o /tmp/audio-client-contract && /tmp/audio-client-contract");
  for (let index = 0; index < 2; ++index) {
    await run("/tmp/audio");
    await page.waitForFunction(() => __dolly.audio.activeScopes === 0 && __dolly.audio.queuedFrames === 0);
  }
  const measured = await heardAudio(page);
  assert.ok(measured[0] < 1e-6 && measured[1] > .2, `Wrong stereo playback: ${measured}`);
  // Ctrl-C of a playing process releases its scope and buffers.
  const holding = submit("/tmp/audio --hold");
  await page.waitForFunction(() => __dolly.audio.activeScopes === 1 && __dolly.audio.queuedFrames > 0);
  // Its writes join without a gap.
  assert.equal(await page.evaluate(() => __dolly.audio.gaps), 0);
  await page.keyboard.press("Control+c");
  assert.equal(await holding, 130);
  await page.waitForFunction(() => __dolly.audio.activeScopes === 0 && __dolly.audio.queuedFrames === 0);
  await run("/tmp/audio");
  // A program that let its queue run dry is heard again, after one gap.
  const dry = submit("/tmp/audio --underrun");
  await page.waitForFunction(() => __dolly.audio.gaps === 1);
  await page.keyboard.press("Control+c");
  assert.equal(await dry, 130);
  // Two at once: one killed while both play leaves the other's sound whole.
  await run("/tmp/audio --hold & echo $! > /tmp/one; /tmp/audio --hold & echo $! > /tmp/two");
  await page.waitForFunction(() => __dolly.audio.activeScopes === 2 && __dolly.audio.queuedFrames > 48000);
  await run("kill -9 $(cat /tmp/one)");
  await page.waitForFunction(() => __dolly.audio.activeScopes === 1 && __dolly.audio.queuedFrames > 0);
  assert.equal(await page.evaluate(() => __dolly.audio.gaps), 0);
  await run("kill -9 $(cat /tmp/two)");
  await page.waitForFunction(() => __dolly.audio.activeScopes === 0);
  // Any number of streams, one after another, plays through the four slots' nodes.
  await run("for i in 1 2 3 4 5 6 7 8; do /tmp/audio || exit 1; done");
  assert.ok(await page.evaluate(() => audioNodes) <= 4, `${await page.evaluate(() => audioNodes)} audio nodes for four slots`);
  // Quotas, leases, sequence replay and revocation at the provider boundary.
  await page.evaluate(async () => (await import("/test/fixtures/audio-boundary.mjs")).audioBoundaryProof());
  await run("true");
  // audio@0 gives playback and no capture: nothing a program did through it,
  // nor a packet at its boundary, made the page ask the browser for an input.
  assert.equal(await page.evaluate(() => captureRequests), 0);
  assert.deepEqual(errors, []);
});
