import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { holdImageBuild } from "../scripts/image-build-lock.mjs";

// Two image builds in one checkout: the second refuses at once, naming the first; once the first
// has ended, its lock is taken.
test("a second image build in a checkout refuses at once, naming the first", async () => {
  const checkout = await mkdtemp(join(tmpdir(), "dolly-build-lock-"));
  const lock = new URL("../scripts/image-build-lock.mjs", import.meta.url).href;
  const first = spawn(process.execPath, ["--input-type=module", "-e",
    `import { holdImageBuild } from ${JSON.stringify(lock)}; holdImageBuild(${JSON.stringify(checkout)}, "first"); ` +
    "console.log('held'); setInterval(() => {}, 1000);"], { stdio: ["ignore", "pipe", "inherit"] });
  try {
    await once(first.stdout, "data");
    assert.throws(() => holdImageBuild(checkout, "second"), new RegExp(`process ${first.pid} \\(first\\)`));
  } finally {
    first.kill("SIGKILL");
    await once(first, "exit");
  }
  holdImageBuild(checkout, "third");
  await rm(checkout, { recursive: true, force: true });
});
