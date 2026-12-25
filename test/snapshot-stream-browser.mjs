import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { resolve } from "node:path";
import { gzipSync } from "node:zlib";
import { browserTest } from "./browser.mjs";
import { readSnapshot } from "../scripts/image-snapshot.mjs";
import { decodeSnapshotRecords, encodeSnapshotRecords } from "../page/snapshot-records.mjs";
import original from "../dist/dolly-default-system-snapshot.json" with { type: "json" };

// Interleaved records and reversed parts require the canonical image hash, not
// the digest of a concatenation or the last successful download.
const records = decodeSnapshotRecords(await readSnapshot(resolve(import.meta.dirname, "../dist"), "default"));
const groups = [new Map(), new Map()];
let index = 0;
for (const [path, record] of records) groups[index++ % 2].set(path, record);
const bodies = new Map(), parts = [];
for (const group of groups) {
  const bytes = encodeSnapshotRecords(group), sha256 = createHash("sha256").update(bytes).digest("hex");
  const body = gzipSync(bytes);
  parts.push({ sha256, byteLength: bytes.length, encodedByteLength: body.length });
  bodies.set(sha256, body);
}
const metadata = { ...original, encoding: "packs", packs: parts.reverse() };
const sourceOverrides = new Map();

await browserTest("snapshot stream", { server: { sourceOverrides } }, async ({ browser, server }) => {
  // The image's digest names it; each pack's digest is what a start checks.
  for (const scenario of ["valid", "wrong-pack-digest", "truncated", "changed-recipes"]) {
    const candidate = structuredClone(metadata);
    // The image's recipes must be those the catalog records for it (recipesSha256).
    if (scenario === "changed-recipes") candidate.recipes[0].sha256 = "e".repeat(64);
    if (scenario === "wrong-pack-digest") candidate.packs[0].sha256 = "f".repeat(64);
    sourceOverrides.set("/dist/dolly-default-system-snapshot.json", JSON.stringify(candidate));
    const page = await browser.newPage();
    page.setDefaultTimeout(45_000);
    // The runtime must never start (post "ready") from an unverified image.
    await page.addInitScript(() => {
      globalThis.streamReady = false;
      globalThis.Worker = class extends Worker {
        constructor(...args) {
          super(...args);
          this.addEventListener("message", ({ data }) => { if (data?.type === "ready") streamReady = true; });
        }
      };
    });
    await page.route("**/dist/packs/*.snapshot.gz", route => {
      const name = route.request().url().split("/").at(-1).split(".")[0];
      // The terminal's packs (display@0 lays it over the session) come from the server.
      if (!bodies.has(name) && name !== "f".repeat(64)) return route.continue();
      const body = bodies.get(name) ?? bodies.get(metadata.packs[0].sha256);
      return route.fulfill({ contentType: "application/octet-stream",
        body: scenario === "truncated" ? body.subarray(0, body.length - 10) : body });
    });
    await page.goto(`${server.origin}/default/`);
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus));
    const valid = scenario === "valid";
    assert.deepEqual(await page.evaluate(() => [document.documentElement.dataset.dollyStatus, streamReady]),
      [valid ? "ready" : "failed", valid], scenario);
    if (valid) {
      await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "streamed shell"));
      assert.equal(await page.evaluate(() => __dolly.submit("test \"$(cat /etc/dolly/image)\" = default")), 0);
    }
    await page.close();
  }
});
