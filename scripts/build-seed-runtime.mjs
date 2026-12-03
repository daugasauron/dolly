#!/usr/bin/env node
// dist/dolly-seed-runtime.data (site/seed-runtime.mjs): what the seed's bootstrap adds to
// the seed, the engine and the C runtime, built once a seed in headless Chrome by a root
// build that runs the bootstrap, then proved: a second build that restores it instead
// must give the same image, byte for byte.
import { mkdir, mkdtemp, readFile, rename, rm, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { chromium } from "playwright-core";

import { buildImageInPage, savePageSnapshot } from "./page-image-build.mjs";
import { startCheckoutServer } from "./serve-checkout.mjs";
import { decodeSystemSnapshot } from "./system-snapshot-format.mjs";
import { DOLLY_IMAGE_BUILD_ID } from "../dist/dolly-image-build-id.mjs";
import { decodeSnapshotRecords } from "../page/snapshot-records.mjs";
import { encodeSeedRuntime, seedRuntimeFiles } from "../site/seed-runtime.mjs";

const projectDir = resolve(import.meta.dirname, "..");
const target = resolve(projectDir, "dist/dolly-seed-runtime.data");
const current = await readFile(target).catch(error => { if (error.code === "ENOENT") return null; throw error; });
if (current && seedRuntimeFiles(current, DOLLY_IMAGE_BUILD_ID)) {
  console.log("dolly: the seed's C runtime is already built for this seed");
  process.exit(0);
}
// A root package keeping what the bootstrap compiled.
const recipe = "DOLLY 8\nPACKAGE seed-runtime\nREQUIRES HOST runtime@0\n" +
  "EXPORTS FOLDER process-sdk /usr/lib/dolly/process\nEXPORTS FILE engine /bin/dollyfile\n";
const work = resolve(projectDir, "build/seed-runtime");
await rm(work, { recursive: true, force: true });
await mkdir(work, { recursive: true });
// The page finds no artifact for the first build, so its Worker runs the bootstrap; the
// second build's Worker reads the candidate.
let candidate = null, candidateReads = 0;
async function handle(request, response, path, headers) {
  if (path !== "/dist/dolly-seed-runtime.data") return false;
  if (!candidate) response.writeHead(404, headers).end();
  else {
    candidateReads++;
    response.writeHead(200, { ...headers, "content-type": "application/octet-stream" }).end(candidate);
  }
  return true;
}
const server = await startCheckoutServer(projectDir, null, { handle });
let context;
try {
  context = await chromium.launchPersistentContext(await mkdtemp(resolve(work, "profile-")), {
    channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"],
  });
  const page = context.pages()[0] ?? await context.newPage();
  page.on("console", message => { if (message.type() === "error") process.stdout.write(`console: ${message.text()}\n`); });
  await page.exposeFunction("dollyBuildLog", text => void process.stdout.write(text));
  const build = async name => {
    await page.goto(`${server.origin}/__dolly_build_page`);
    await page.evaluate(`(${buildImageInPage})(location.origin + "/", location.origin + "/", "custom", ` +
      `${JSON.stringify(recipe)}, undefined, undefined, { rules: [] })`);
    await savePageSnapshot(page, resolve(work, name));
    return readFile(resolve(work, name));
  };
  const compiled = await build("compiled.snapshot");
  const seed = decodeSnapshotRecords(await readFile(resolve(projectDir, "dist/dolly.data")));
  const files = new Map();
  for (const [path, data] of decodeSystemSnapshot(compiled).files) {
    if (path !== "/bin/dollyfile" && !path.startsWith("/usr/lib/dolly/process/")) continue;
    if (!seed.has(path)) files.set(path, data);
    else if (!data.equals(seed.get(path).data)) throw new Error(`the bootstrap changed the seed's ${path}`);
  }
  candidate = encodeSeedRuntime(files, DOLLY_IMAGE_BUILD_ID);
  const restored = await build("restored.snapshot");
  if (candidateReads === 0) throw new Error("the second build did not read the seed's C runtime");
  if (!restored.equals(compiled)) throw new Error("a build that restores the seed's C runtime differs from one that compiles it");
  await writeFile(resolve(work, "dolly-seed-runtime.data"), candidate);
  await rename(resolve(work, "dolly-seed-runtime.data"), target);
  console.log(`dolly: built the seed's C runtime, ${files.size} files in ${candidate.length} bytes; restored, it builds the same image`);
} finally {
  await context?.close();
  await server.close();
  await rm(work, { recursive: true, force: true });
}
