// Two execs miss the compiler cache together. The first exits before the second
// finishes compiling. A third exec reuses the first module during its grace.
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

await browserTest("concurrent exec", { image: "system" }, async ({ open }) => {
  const { page, submit, text } = await open();
  const run = async command => assert.equal(await submit(command), 0, await text());
  await page.evaluate(() => {
    // Hold only the first message to the two module Workers and the third
    // compiler process. All three run their own unmodified code.
    const pending = new Map(), live = new Set(), names = new Set();
    let modules = 0, holdThird = false;
    window.execTest = {
      live: () => [...live],
      pending: key => pending.has(key),
      holdThird: () => holdThird = true,
      release(key) { pending.get(key)(); pending.delete(key); },
    };
    window.Worker = class extends Worker {
      constructor(url, options) {
        super(url, options);
        const name = options?.name;
        let gate;
        if (name === "dolly-module") {
          gate = ++modules;
          live.add(gate);
          const terminate = this.terminate.bind(this);
          this.terminate = () => { live.delete(gate); terminate(); };
        } else if (name?.startsWith("dolly-process-")) {
          // exec starts a new Worker for the same process.
          if (holdThird && names.has(name)) {
            holdThird = false;
            gate = "third";
          }
          names.add(name);
        }
        if (gate) {
          const send = this.postMessage.bind(this);
          this.postMessage = (...args) => {
            this.postMessage = send;
            pending.set(gate, () => send(...args));
          };
        }
      }
    };
  });
  const start = async (name, gate) => {
    await run(`/bin/slop -c 'exec /usr/libexec/dolly/process-bin/compiler --dolly-toolchain-mode=c --version' > /tmp/${name} & ${name}=$!`);
    await page.waitForFunction(key => execTest.pending(key), gate, { timeout: 15_000 });
  };
  const finish = async (name, gate) => {
    await page.evaluate(key => execTest.release(key), gate);
    await run(`wait $${name} && test -s /tmp/${name}`);
  };
  await start("first", 1);
  await start("second", 2);
  await finish("first", 1);
  await page.evaluate(() => execTest.holdThird());
  await start("third", "third");
  await finish("second", 2);
  assert.deepEqual(await page.evaluate(() => execTest.live()), [1]);
  await finish("third", "third");
  await page.waitForFunction(() => execTest.live().length === 0, null, { timeout: 20_000 });
});
