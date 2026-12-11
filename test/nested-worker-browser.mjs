// The runtime Worker makes no Worker of its own: in Firefox 159, new Worker() in a Worker waited
// for good under load while another Worker it had made waited or ended, and the page stopped at
// "Dolly runtime loaded" (tasks/20261205-034353-firefox-boot-stall). The page makes them all
// (host/runtime/runtime.mjs pageWorkers). Here the runtime Worker's Worker constructor throws: the
// image boots with its memory grower, and gpu@0's Worker starts each time nena enables it.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { browserTest } from "./browser.mjs";

const sourceOverrides = new Map();
await browserTest("nested Workers", { image: "default", server: { sourceOverrides } }, async ({ open }) => {
  const bundle = await readFile(new URL("../dist/dolly-runtime-worker.mjs", import.meta.url), "utf8");
  sourceOverrides.set("/dist/dolly-runtime-worker.mjs",
    `self.Worker = class { constructor() { throw new Error("the runtime Worker made a Worker"); } };\n${bundle}`);
  const { submit } = await open();
  for (let round = 0; round < 2; round++) {
    assert.equal(await submit("nena enable gpu"), 0, "gpu@0's Worker did not start");
    assert.equal(await submit("nena disable gpu"), 0);
  }
});
