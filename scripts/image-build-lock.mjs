import { closeSync, mkdirSync, openSync, readFileSync, rmSync, writeSync } from "node:fs";
import { dirname, resolve } from "node:path";

// One image build at a time in a checkout. Its builders' Chrome profiles and ports are the
// checkout's (build-system-snapshot.mjs), so a second build beside it failed a minute later with
// EADDRINUSE, its slot taken for nothing (three times on 2026-11-24/25). The second refuses at
// once instead, naming the build that holds the checkout; a lock whose process has ended is taken.
const alive = pid => {
  try {
    process.kill(pid, 0);
    return true;
  } catch (error) {
    return error.code === "EPERM";
  }
};

export function holdImageBuild(projectDir, what) {
  const path = resolve(projectDir, "build/image-build.lock");
  mkdirSync(dirname(path), { recursive: true });
  for (;;) {
    try {
      const descriptor = openSync(path, "wx");
      writeSync(descriptor, JSON.stringify({ pid: process.pid, what, since: new Date().toISOString() }));
      closeSync(descriptor);
      process.once("exit", () => rmSync(path, { force: true }));
      return;
    } catch (error) {
      if (error.code !== "EEXIST") throw error;
    }
    let holder = null;
    try { holder = JSON.parse(readFileSync(path, "utf8")); } catch { /* Being written, or left half: taken. */ }
    if (holder && holder.pid !== process.pid && alive(holder.pid)) {
      throw new Error(`another image build holds this checkout: process ${holder.pid} (${holder.what}), since ${holder.since}`);
    }
    rmSync(path, { force: true });
  }
}
