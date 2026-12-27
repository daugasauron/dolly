#!/usr/bin/env node

import { spawn } from "node:child_process";
import { createWriteStream } from "node:fs";
import { mkdir, readdir, readFile, rename, rm, stat, writeFile } from "node:fs/promises";
import { availableParallelism, freemem } from "node:os";
import { resolve } from "node:path";
import { createInterface } from "node:readline";

import {
  discoverImageDefinitions,
  selectImageDefinitions,
} from "./image-definitions.mjs";
import { createDollyfileGraphLoader, recipeRecords } from "./dollyfile-graph.mjs";
import { decodeSystemSnapshot } from "./system-snapshot-format.mjs";
import { readLargeFile, sha256 as digest } from "./sha256.mjs";
import { verifySnapshotIdentity } from "./snapshot-identity.mjs";
import { readWasmInterface } from "./wasm-interface.mjs";
import { DOLLY_PROCESS_ABI_DIGEST } from "../dist/dolly-process-abi.mjs";
import { imageInputs, imageInputsMatch } from "../page/image-inputs.mjs";
import { metadataJson, snapshotMetadata } from "./image-directory.mjs";
import { ensureSnapshotPacks, snapshotPacksPresent } from "./share-pages-snapshots.mjs";
import { buildInOrder, stalled } from "./image-schedule.mjs";
import { terminalPackage } from "../host/display/terminal.mjs";

const projectDir = resolve(import.meta.dirname, "..");
const planOnly = process.argv[2] === "--plan";
if (process.argv.length > 3 || (process.argv[2] !== undefined && !planOnly)) {
  throw new Error("usage: build-system-snapshot.mjs [--plan]");
}
// Each image build is one headless Chrome whose guest runs up to four processes at once
// (nproc). Four builds at a time kept 11.3 of uber's 16 threads (8 cores) busy on average over
// round 11b's images stage (tasks/20261210-083632-rebuild-only-changed). Builds run side by
// side while the memory each peaked at when it last ran (lastBuild) fits in 85% of what the
// machine has available and this process's cgroup may hold: its cap, not what it has left,
// since its page cache counts as used and the round's staging fills it (one job, 2026-11-17).
// Round 11b's peaks: median 1.4 GiB, 9 in 10 under 3.4 GiB, codex 18.0 GiB.
const memory = 0.85 * Math.min(freemem(), process.constrainedMemory());
const jobs = Number(process.env.DOLLY_IMAGE_JOBS ?? Math.max(1, Math.floor(availableParallelism() / 4)));
if (!Number.isSafeInteger(jobs) || jobs < 1) throw new Error("DOLLY_IMAGE_JOBS must be a positive integer");
const started = performance.now();
const loadGraph = createDollyfileGraphLoader(projectDir);
const definitions = await selectImageDefinitions(await discoverImageDefinitions(projectDir));
const graphs = new Map(await Promise.all(definitions.map(async (definition) => [
  definition.image,
  await loadGraph(definition.filename),
])));
const definitionByImage = new Map(definitions.map((definition) => [definition.image, definition]));
const requestedImage = process.env.DOLLY_SNAPSHOT_IMAGE;
if (requestedImage !== undefined && !definitionByImage.has(requestedImage)) {
  throw new Error("DOLLY_SNAPSHOT_IMAGE must name a source-visible image");
}
const images = [], scheduled = new Set();
function schedule(image) {
  if (scheduled.has(image)) return;
  scheduled.add(image);
  for (const reference of graphs.get(image).artifacts) schedule(reference.image);
  images.push(image);
  // An image a person opens runs with display@0's terminal (host/display/terminal.mjs), built beside it.
  if (definitionByImage.get(image).parsed.entry && definitionByImage.has(terminalPackage)) schedule(terminalPackage);
}
for (const image of requestedImage === undefined ? definitions.map(definition => definition.image) : [requestedImage]) schedule(image);
const { DOLLY_BUILD_ID } = await import("../dist/dolly-build-id.mjs");
const { DOLLY_IMAGE_BUILD_ID } = await import("../dist/dolly-image-build-id.mjs");
const processContract = await readWasmInterface(resolve(projectDir, "dist/dolly-process-0.wasm"));

function expectedRecipes(image) {
  return recipeRecords(graphs.get(image));
}


// PID and its descendants: their proportional set size in KiB, the CPU time they have used in
// seconds (utime and stime, 100 ticks a second), and their PIDs.
async function treeUsage(root) {
  const parents = new Map(), ticks = new Map();
  for (const name of await readdir("/proc")) {
    const status = /^\d+$/.test(name) && await readFile(`/proc/${name}/stat`, "utf8").catch(() => "");
    if (!status) continue;
    const fields = status.slice(status.lastIndexOf(")") + 2).split(" ");
    parents.set(Number(name), Number(fields[1]));
    ticks.set(Number(name), Number(fields[11]) + Number(fields[12]));
  }
  const tree = [root];
  for (const pid of tree) for (const [child, parent] of parents) if (parent === pid) tree.push(child);
  let memory = 0, cpu = 0;
  for (const pid of tree) {
    memory += Number(/^Pss:\s+(\d+)/m.exec(await readFile(`/proc/${pid}/smaps_rollup`, "utf8").catch(() => ""))?.[1] ?? 0);
    cpu += (ticks.get(pid) ?? 0) / 100;
  }
  return { memory, cpu, tree };
}

// Each concurrent builder needs its own Chrome profile; the port follows it. The
// profile holds only the build in progress: what a build page stores (its inputs
// decoded, the image it built) would otherwise pile up over a round, so it is
// emptied before and after each build.
function runSnapshotBuild(image, output, builder) {
  const profile = resolve(projectDir, `.cache/snapshot-browser-profile-${builder}`);
  const empty = () => rm(profile, { recursive: true, force: true });
  return empty().then(() => new Promise((resolveBuild, reject) => {
    const env = { ...process.env, DOLLY_BROWSER_PROFILE: profile };
    const child = spawn(process.execPath, [resolve(projectDir, "scripts/build-snapshot-browser.mjs"), image, output], {
      cwd: projectDir, env, stdio: ["ignore", "pipe", "pipe"],
    });
    const log = createWriteStream(resolve(projectDir, `build/image-logs/${image}.log`));
    const began = performance.now();
    let lastOutput = began;
    for (const [stream, terminal] of [[child.stdout, process.stdout], [child.stderr, process.stderr]]) {
      stream.pipe(log, { end: false });
      stream.on("data", () => { lastOutput = performance.now(); });
      createInterface({ input: stream, crlfDelay: Infinity }).on("line", line => terminal.write(`[${image}] ${line}\n`));
    }
    let peak = 0, stall = "";
    const samples = [];
    const sampler = setInterval(async () => {
      const { memory, cpu, tree } = await treeUsage(child.pid);
      peak = Math.max(peak, memory);
      const now = performance.now();
      samples.push({ at: (now - began) / 1000, cpu });
      if (stall || !stalled(samples, (now - lastOutput) / 1000)) return;
      stall = `dolly: ${image} stalled: no output for ${Math.round((now - lastOutput) / 60000)} min and almost ` +
        "no CPU (waiting for an answer at its terminal?); ended";
      process.stdout.write(`[${image}] ${stall}\n`);
      log.write(`${stall}\n`);
      for (const pid of tree.reverse()) try { process.kill(pid, "SIGKILL"); } catch {}
    }, 5000);
    child.once("error", reject);
    child.once("close", (status, signal) => {
      clearInterval(sampler);
      const line = `dolly: ran ${Math.round((performance.now() - began) / 1000)} s, peak memory ` +
        `${Math.round(peak / 1024)} MiB, the PSS of the build's Node and Chrome every 5 s`;
      process.stdout.write(`[${image}] ${line}\n`);
      log.end(`${line}\n`);
      if (status === 0) resolveBuild();
      else reject(new Error(stall ||
        `Dolly ${image} snapshot browser exited with ${signal ? `signal ${signal}` : `status ${status}`}`,
      ));
    });
  })).finally(empty);
}

function verifyImage(image, parsed) {
  return verifySnapshotIdentity(definitionByImage.get(image), graphs.get(image), parsed,
    processContract, DOLLY_PROCESS_ABI_DIGEST);
}

const metadataPath = image => resolve(projectDir, `dist/dolly-${image}-system-snapshot.json`);
const readMetadata = async image => JSON.parse(await readFile(metadataPath(image), "utf8"));

// The snapshots this tree has checked against their metadata, each by its file's
// identity (size, modification time, inode) and the metadata's text: a plan reads
// again only a snapshot that changed since. Reading them all took a full catalog's
// plan 49 s and 2.2 GB for 46 GB of snapshots.
const verifiedPath = resolve(projectDir, "build/verified-snapshots.json");
const verified = new Map(Object.entries(JSON.parse(await readFile(verifiedPath, "utf8").catch(error => {
  if (error.code === "ENOENT") return "{}";
  throw error;
}))));
// This tree's own record of the images whose snapshot was dropped once its packs, unpacked, gave
// its digest: { metadata, sha256, packs, checked }, metadata being the digest of the metadata that
// names those packs. A build reads packs only. Read at each inspection, since one may be dropped
// between the plan and its turn.
async function standsInPacks(image, metadata) {
  const list = await readFile(resolve(projectDir, "build/standing-packs.json"), "utf8").catch(error => {
    if (error.code === "ENOENT") return "{}";
    throw error;
  });
  return JSON.parse(list)[image]?.metadata === digest(JSON.stringify(metadata)) &&
    await snapshotPacksPresent(resolve(projectDir, "dist"), metadata);
}
const verifiedKey = async (image, metadata) => {
  const { size, mtimeMs, ino } = await stat(resolve(projectDir, `dist/dolly-${image}-system.snapshot`));
  return `${size} ${mtimeMs} ${ino} ${digest(JSON.stringify(metadata))}`;
};

async function inspectSnapshot(image, inputs) {
  try {
    const metadata = await readMetadata(image);
    const stale = reason => ({ action: "build", reason });
    if (metadata?.image !== image) return stale("metadata image mismatch");
    if (metadata.buildId !== DOLLY_IMAGE_BUILD_ID) return stale("seed or image ABI changed");
    if (metadata.runtimeBuildId !== DOLLY_BUILD_ID) return stale("kernel changed");
    if (metadata.formatVersion !== 2 || metadata.identityVersion !== 2) return stale("snapshot format changed");
    const recipes = expectedRecipes(image);
    if (JSON.stringify(metadata.recipes) !== JSON.stringify(recipes)) {
      const changed = recipes.find(recipe => !metadata.recipes?.some(old =>
        old.sourcePath === recipe.sourcePath && old.sha256 === recipe.sha256));
      return stale(changed ? `recipe changed: ${changed.sourcePath}` : "recipe graph changed");
    }
    if (JSON.stringify(metadata.hostRequirements ?? []) !== JSON.stringify(graphs.get(image).root.hostRequirements)) return stale("host requirements changed");
    if (inputs === null) return { action: "check", reason: "dependency output pending" };
    if (!imageInputsMatch(metadata.inputs, inputs)) {
      const changed = graphs.get(image).artifacts.filter(reference => {
        const expected = inputs.find(input => input.recipeSha256 === reference.sha256);
        return !metadata.inputs?.some(old => old.recipeSha256 === reference.sha256 && old.sha256 === expected.sha256);
      });
      return stale(`dependency output changed: ${changed.map(reference => reference.image).join(", ") || "input list"}`);
    }
    const reuse = { action: "reuse", reason: `${metadata.sha256.slice(0, 16)}…`, metadata };
    if (await standsInPacks(image, metadata)) return reuse;
    const key = await verifiedKey(image, metadata);
    if (verified.get(image) === key) return reuse;
    const snapshot = await readLargeFile(resolve(projectDir, `dist/dolly-${image}-system.snapshot`));
    if (metadata.byteLength !== snapshot.length) return stale("snapshot size mismatch");
    if (metadata.sha256 !== digest(snapshot)) return stale("snapshot digest mismatch");
    const parsed = decodeSystemSnapshot(snapshot), entry = verifyImage(image, parsed);
    if (JSON.stringify(metadata.entry) !== JSON.stringify(entry)) return stale("entry metadata mismatch");
    if (JSON.stringify(metadata.manifest) !== JSON.stringify(parsed.manifest)) return stale("manifest mismatch");
    verified.set(image, key);
    return reuse;
  } catch (error) {
    return { action: "build", reason: error.code === "ENOENT"
      ? `missing ${error.path?.split("/").at(-1) ?? "snapshot metadata"}` : `invalid artifact: ${error.message}` };
  }
}

async function buildImage(image, inputs, builder) {
  const snapshotPath = resolve(projectDir, `dist/dolly-${image}-system.snapshot`);
  const temporarySnapshotPath = resolve(
    projectDir, `dist/.dolly-${image}-system.snapshot.${process.pid}.tmp`,
  );
  const temporaryMetadataPath = resolve(
    projectDir, `dist/.dolly-${image}-system-snapshot.${process.pid}.json.tmp`,
  );
  await Promise.all([
    rm(temporarySnapshotPath, { force: true }),
    rm(temporaryMetadataPath, { force: true }),
  ]);
  try {
    const started = performance.now();
    await runSnapshotBuild(image, temporarySnapshotPath, builder);
    const observedInputs = JSON.parse(await readFile(`${temporarySnapshotPath}.inputs.json`, "utf8"));
    if (!imageInputsMatch(observedInputs, inputs)) throw new Error(`${image}: build used different image inputs`);
    const snapshot = await readLargeFile(temporarySnapshotPath);
    const parsed = decodeSystemSnapshot(snapshot);
    const metadata = snapshotMetadata(image, graphs.get(image), inputs, snapshot, parsed, verifyImage(image, parsed),
      { buildId: DOLLY_BUILD_ID, imageBuildId: DOLLY_IMAGE_BUILD_ID });
    await writeFile(temporaryMetadataPath, metadataJson(metadata));
    await rename(temporarySnapshotPath, snapshotPath);
    await rename(temporaryMetadataPath, metadataPath(image));
    console.log(
      `dolly: packaged ${snapshot.length} byte ${image} snapshot ` +
      `(${metadata.sha256.slice(0, 16)}…) in ${((performance.now() - started) / 1000).toFixed(1)}s for ${DOLLY_BUILD_ID}`,
    );
  } finally {
    await Promise.all([
      rm(`${temporarySnapshotPath}.inputs.json`, { force: true }),
      rm(temporarySnapshotPath, { force: true }),
      rm(temporaryMetadataPath, { force: true }),
    ]);
  }
}

const completed = new Map(), plan = new Map();
function inputsFor(image) {
  const references = graphs.get(image).artifacts;
  if (references.some(reference => !completed.has(reference.image))) return null;
  return imageInputs(references.map(reference => ({
    recipeSha256: reference.sha256, sha256: completed.get(reference.image).sha256,
  })));
}
console.log(`dolly: image plan for pinned recipes (${images.length} images)`);
for (const image of images) {
  const result = await inspectSnapshot(image, inputsFor(image));
  plan.set(image, result);
  if (result.metadata) completed.set(image, result.metadata);
  const pending = graphs.get(image).artifacts.filter(reference => !completed.has(reference.image));
  console.log(`  ${result.action.padEnd(5)} ${image}: ${result.reason}${result.action === "check"
    ? ` (${pending.map(reference => reference.image).join(", ")})` : ""}`);
}
console.log(`dolly: inspected image inputs and cached outputs in ${((performance.now() - started) / 1000).toFixed(1)}s`);
await mkdir(resolve(projectDir, "build"), { recursive: true });
await writeFile(`${verifiedPath}.${process.pid}.tmp`, JSON.stringify(Object.fromEntries(verified)));
await rename(`${verifiedPath}.${process.pid}.tmp`, verifiedPath);
async function produce(image, builder) {
  const inputs = inputsFor(image);
  let result = plan.get(image);
  if (result.action === "check") {
    result = await inspectSnapshot(image, inputs);
    console.log(`dolly: ${result.action} ${image}: ${result.reason}`);
  }
  if (result.action !== "reuse") await buildImage(image, inputs, builder);
  const metadata = result.metadata ?? await readMetadata(image);
  const packed = await ensureSnapshotPacks(resolve(projectDir, "dist"), metadata);
  if (packed !== metadata) {
    const temporary = `${metadataPath(image)}.${process.pid}.tmp`;
    try {
      await writeFile(temporary, metadataJson(packed));
      await rename(temporary, metadataPath(image));
    } finally { await rm(temporary, { force: true }); }
  }
  completed.set(image, packed);
}

// How a build of IMAGE last ran in this tree, from the line runSnapshotBuild ends its log with:
// its seconds and the memory it peaked at, in bytes. One that never ran here counts 1 s and
// 9 GiB, one reused nothing.
async function lastBuild(image) {
  if (plan.get(image).action === "reuse") return { seconds: 0, peak: 0 };
  const log = await readFile(resolve(projectDir, `build/image-logs/${image}.log`), "utf8").catch(() => "");
  const [, seconds = 1, mebibytes = 9 * 1024] = /dolly: (?:ran (\d+) s, )?peak memory (\d+) MiB/.exec(log.slice(-200)) ?? [];
  return { seconds: Number(seconds), peak: Number(mebibytes) * 2 ** 20 };
}

// Start each image once its dependencies are complete, the one that starts the longest chain of
// last build times first, at most `jobs` at a time and while the last peaks of those running fit
// in `memory`. Replayed on round 11a's times at four builds at a time, this order took 6.47 h
// against 6.99 h with the chain counted in images (tasks/20261210-083632-rebuild-only-changed).
if (!planOnly) {
  await mkdir(resolve(projectDir, "build/image-logs"), { recursive: true });
  const last = new Map(await Promise.all(images.map(async image => [image, await lastBuild(image)])));
  const chain = new Map();
  for (const image of [...images].reverse()) {
    chain.set(image, last.get(image).seconds + Math.max(0, ...images.filter(other => graphs.get(other).artifacts
      .some(reference => reference.image === image)).map(other => chain.get(other))));
  }
  console.log(`dolly: building with up to ${jobs} concurrent browser${jobs === 1 ? "" : "s"} in ` +
    `${(memory / 2 ** 30).toFixed(1)} GiB; logs in build/image-logs/`);
  const failed = await buildInOrder([...images].sort((left, right) => chain.get(right) - chain.get(left)), {
    dependencies: image => graphs.get(image).artifacts.map(reference => reference.image),
    build: produce, jobs, memory, peak: image => last.get(image).peak,
  });
  if (failed.length) {
    console.error(`dolly: ${failed.length} of ${images.length} images failed or were skipped: ${failed.join(", ")}`);
    process.exitCode = 1;
  }
}
