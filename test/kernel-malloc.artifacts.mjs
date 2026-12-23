import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { copyFile, mkdir, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test from "node:test";

test("the kernel's count of its free memory is dlmalloc's own", async () => {
  const project = resolve(import.meta.dirname, "..");
  const scratch = await mkdtemp(resolve(tmpdir(), "dolly-kernel-malloc-"));
  try {
    const source = await readFile(resolve(project, "kernel/malloc.c"), "utf8");
    const leftOut = "#define NO_MALLINFO 1\n";
    assert.equal(source.split(leftOut).length, 2, "the kernel leaves mallinfo out, which this puts back");
    await writeFile(resolve(scratch, "malloc.c"), source.replace(leftOut, ""));
    await mkdir(resolve(scratch, "upstream"));
    await copyFile(resolve(project, "build/libc-source/src/malloc/dlmalloc/upstream/malloc.c"), resolve(scratch, "upstream/malloc.c"));
    const executable = resolve(scratch, "probe");
    execFileSync("cc", ["-std=gnu11", "-g", "-O1", "-w", "-fsanitize=undefined", "-fno-builtin", "-I", scratch, "-I", "kernel",
      "test/fixtures/kernel-malloc.c", "-o", executable], { cwd: project, timeout: 60000 });
    assert.match(execFileSync(executable, { encoding: "utf8", timeout: 60000 }), /^KERNEL-MALLOC-OK \d+ refused/);
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
});
