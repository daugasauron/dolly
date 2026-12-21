import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test from "node:test";

// The kernel's poll handler, compiled natively beside a stub of readiness and the clock
// (test/fixtures/poll-packet.c): readiness that another thread changes mid-call (an input ring,
// gpu@0's completions) never makes its count disagree with its results, which libc answers EIO.
test("fd_poll_packet reads each descriptor once and keeps a deferred request", async () => {
  const project = resolve(import.meta.dirname, "..");
  const kernel = await readFile(resolve(project, "kernel/process-kernel.c"), "utf8");
  const handler = /^static int64_t fd_poll_packet\([\s\S]*?^}\n/m.exec(kernel)?.[0];
  assert.ok(handler, "kernel/process-kernel.c has fd_poll_packet");
  const scratch = await mkdtemp(resolve(tmpdir(), "dolly-poll-packet-"));
  try {
    await writeFile(resolve(scratch, "dispatch.inc"), handler);
    const executable = resolve(scratch, "probe");
    execFileSync("cc", ["-std=c11", "-Wall", "-Wextra", "-Werror", "-g", "-O1", "-fsanitize=address,undefined",
      "-fno-omit-frame-pointer", "-I", "include", "-I", scratch, "test/fixtures/poll-packet.c", "-o", executable],
    { cwd: project, timeout: 30000 });
    assert.match(execFileSync(executable, { encoding: "utf8", timeout: 20000 }), /^POLL-PACKET-OK \d+ cases/);
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
});
