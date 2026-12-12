#!/usr/bin/env node

import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { mkdtemp, open, readFile, rm, stat } from "node:fs/promises";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

import { discoverImageDefinitions } from "./image-definitions.mjs";
import { decodeSystemSnapshot } from "./system-snapshot-format.mjs";

// The second build runs on another day, in another time zone: a year, a month,
// a day, an hour, a minute and a second later, and 26 hours east. A build that
// keeps when or where it ran comes out different.
const builds = [
  { label: "cold-1", clockShift: 0, timeZone: "Etc/GMT+12" },
  { label: "cold-2", clockShift: ((365 + 31 + 1) * 86_400 + 3661) * 1000, timeZone: "Pacific/Kiritimati" },
];

function build({ projectDir, image, output, profile, clockShift, timeZone }) {
  return new Promise((resolveBuild, reject) => {
    // Always launch a browser build. Its server hides packaged snapshots:
    // it builds every image it reads.
    const child = spawn(process.execPath, [
      resolve(projectDir, "scripts/build-snapshot-browser.mjs"), image, output, "--unpackaged",
    ], {
      cwd: projectDir,
      env: { ...process.env, DOLLY_BROWSER_PROFILE: profile, DOLLY_BUILD_CLOCK_SHIFT: String(clockShift), TZ: timeZone },
      stdio: "inherit",
    });
    child.once("error", reject);
    child.once("exit", (status, signal) => {
      if (status === 0) resolveBuild();
      else reject(new Error(
        `first-principles ${image} rebuild exited with ${
          signal ? `signal ${signal}` : `status ${status}`
        }`,
      ));
    });
  });
}

async function sha256(path) {
  const hash = createHash("sha256");
  for await (const chunk of createReadStream(path)) hash.update(chunk);
  return hash.digest("hex");
}

async function firstDifference(leftPath, rightPath, size) {
  const left = await open(leftPath, "r");
  const right = await open(rightPath, "r");
  const chunkSize = 1024 * 1024;
  const leftBytes = Buffer.allocUnsafe(chunkSize);
  const rightBytes = Buffer.allocUnsafe(chunkSize);
  try {
    for (let offset = 0; offset < size; offset += chunkSize) {
      const length = Math.min(chunkSize, size - offset);
      const [leftRead, rightRead] = await Promise.all([
        left.read(leftBytes, 0, length, offset),
        right.read(rightBytes, 0, length, offset),
      ]);
      if (leftRead.bytesRead !== length || rightRead.bytesRead !== length) return offset;
      for (let index = 0; index < length; index += 1) {
        if (leftBytes[index] !== rightBytes[index]) return offset + index;
      }
    }
    return -1;
  } finally {
    await Promise.all([left.close(), right.close()]);
  }
}

export async function verifyReproducibility({ projectDir, image, runBuild = build }) {
  const scratch = await mkdtemp(resolve(projectDir, "dist/.snapshot-repro-"));
  const first = resolve(scratch, "cold-1.snapshot");
  try {
    let baseline;
    for (const { label, clockShift, timeZone } of builds) {
      const output = resolve(scratch, `${label}.snapshot`);
      console.log(`dolly: running ${image} ${label} browser build, its clock ${clockShift} ms on, in ${timeZone}`);
      await runBuild({ projectDir, image, output, profile: resolve(scratch, `profile-${label}`), clockShift, timeZone });
      decodeSystemSnapshot(await readFile(output));
      const current = { size: (await stat(output)).size, digest: await sha256(output) };
      if (baseline && (baseline.size !== current.size || baseline.digest !== current.digest)) {
        const offset = await firstDifference(first, output, Math.min(baseline.size, current.size));
        throw new Error(`${image} ${label} snapshot differs from cold-1: ` +
          `${baseline.size}/${baseline.digest} versus ${current.size}/${current.digest}; first differing byte ${offset}`);
      }
      baseline ??= current;
      console.log(`dolly: ${label}: ${current.size} bytes (${current.digest})`);
    }
    console.log(`dolly: ${image}: two isolated cold builds, on different days and in different time zones, are byte-identical`);
    return baseline;
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const projectDir = resolve(import.meta.dirname, "..");
  const definitions = await discoverImageDefinitions(projectDir);
  const image = process.env.DOLLY_SNAPSHOT_IMAGE;
  if (!definitions.some(definition => definition.image === image)) {
    throw new Error("set DOLLY_SNAPSHOT_IMAGE to one source-visible image before checking reproducibility");
  }
  await verifyReproducibility({ projectDir, image });
}
