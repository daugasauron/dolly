import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtemp, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test from "node:test";

test("a rename that runs out of kernel memory keeps the file it would replace", async () => {
  const project = resolve(import.meta.dirname, "..");
  const scratch = await mkdtemp(resolve(tmpdir(), "dolly-rename-faults-"));
  try {
    const executable = resolve(scratch, "probe");
    execFileSync("cc", ["-std=c11", "-Wall", "-Wextra", "-Werror", "-Wno-attributes", "-g", "-O1", "-fsanitize=address,undefined",
      "-fno-omit-frame-pointer", "-I", "kernel", "-I", "include", "test/fixtures/rename-faults.c", "-o", executable],
    { cwd: project, timeout: 60000 });
    assert.match(execFileSync(executable, { encoding: "utf8", timeout: 20000 }), /^RENAME-FAULTS-OK \d+ refused/);
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
});
