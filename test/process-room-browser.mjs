// Chromium holds 62 memories of 64-bit programs a page, and frees an ended program's some time
// after it: a program it has no room for yet waits for it, with threads or without, and is refused
// once it has waited 5 s (page/process-worker.mjs). A Worker of the page takes the room here, and its
// end gives it back. Firefox holds 261, more than there can be processes (processWorkerLimit), so it is not asked.
import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";

await browserTest("process room", { image: "system", browsers: ["chromium"] }, async ({ open }) => {
  const { page, submit, text } = await open();
  const run = async command => assert.equal(await submit(command), 0, `${command}\n${await text()}`);
  await run("cd /tmp && echo 'int main(void) { return 0; }' > ran.c && cc ran.c -o plain && cc -pthread ran.c -o threaded");
  const takeRoom = () => page.evaluate(() => new Promise((resolve, reject) => {
    globalThis.roomHolder = new Worker(URL.createObjectURL(new Blob([`const held = [];
      for (let maximum = 262144n; maximum >= 4096n; maximum /= 2n) {
        try { for (;;) held.push(new WebAssembly.Memory({ initial: 1n, maximum, address: "i64" })); } catch {}
      }
      postMessage(held.length);`], { type: "text/javascript" })));
    roomHolder.onmessage = ({ data }) => resolve(data);
    roomHolder.onerror = event => reject(new Error(event.message));
  }));
  const giveRoom = () => page.evaluate(() => roomHolder.terminate());
  const timed = async command => {
    const started = performance.now(), status = await submit(command);
    return { status, elapsed: Math.round(performance.now() - started) };
  };
  for (const program of ["plain", "threaded"]) {
    // Its module is compiled and its Worker's code fetched before the room goes.
    await run(`./${program}`);
    const held = await takeRoom(), waiting = timed(`./${program}`);
    await new Promise(resolve => setTimeout(resolve, 1000));
    await giveRoom();
    const waited = await waiting;
    await takeRoom();
    const refused = await timed(`./${program} 2> refused`);
    await giveRoom();
    console.log(`process room: ${program}, ${held} memories held: ${JSON.stringify(waited)}, never given room ${JSON.stringify(refused)}`);
    assert.equal(waited.status, 0, await text());
    assert.ok(waited.elapsed > 900, `${program} ran ${waited.elapsed} ms in: the room was not full`);
    assert.equal(refused.status, 126, await text());
    assert.ok(refused.elapsed > 4900, `${program} was refused after ${refused.elapsed} ms`);
    await run("test $(wc -l < refused) -eq 1 && grep -q 'was refused: .*could not allocate memory' refused");
  }
});
