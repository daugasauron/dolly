import { spawn } from "node:child_process";
import { relative } from "node:path";

// Runs test files as `PREFIX... node FILE ARGUMENT...`: `limit` of them side by
// side, then those of `alone` one after another. With `slots`, one file at a time
// in each slot, with the slot's own env and prefix (a display and its lock); the
// first slot begins with those of `busy`, which no two slots run at once. What a file writes, on both
// streams in the order it wrote, is printed whole when the file ends, then its
// exit status. Resolves to each file's exit status, in the order of `files`.
export async function runSideBySide(files, { limit, alone = [], arguments: passed = [], env = process.env, prefix = [], slots, busy = [] }) {
  const statuses = new Map();
  slots ??= Array.from({ length: limit }, () => ({ env, prefix }));
  const run = (file, { env, prefix }) => new Promise(resolve => {
    const output = [], started = performance.now();
    // The shell gives the file one pipe for both of its streams.
    const child = spawn("sh", ["-c", 'exec "$@" 2>&1', "sh", ...prefix, process.execPath, file, ...passed],
      { env, stdio: ["ignore", "pipe", "inherit"] });
    child.stdout.on("data", chunk => output.push(chunk));
    child.once("close", status => {
      process.stdout.write(Buffer.concat([...output, Buffer.from(
        `== ${relative(process.cwd(), file)}: ${((performance.now() - started) / 1000).toFixed(0)} s, exit ${status}\n`)]));
      statuses.set(file, status);
      resolve();
    });
  });
  const together = files.filter(file => !alone.includes(file) && !busy.includes(file)), kept = files.filter(file => busy.includes(file));
  await Promise.all(slots.map(async (slot, index) => {
    while (index === 0 && kept.length) await run(kept.shift(), slot);
    while (together.length) await run(together.shift(), slot);
  }));
  for (const file of files.filter(file => alone.includes(file))) await run(file, slots[0]);
  return files.map(file => statuses.get(file));
}
