#!/usr/bin/env node

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { createReadStream } from "node:fs";
import { lstat, mkdir, mkdtemp, readdir, readFile, realpath, rename, rm, symlink, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { gunzipSync } from "node:zlib";
import { mergeSnapshotRecords, validateSnapshotPacks, MAX_SNAPSHOT_BYTES } from "../page/snapshot-records.mjs";
import { imageInputsMatch } from "../page/image-inputs.mjs";
import { contractDigest, digestModuleSource, validateBrowserImports } from "./dolly-abi.mjs";
import { createDollyfileGraphLoader, recipeRecords } from "./dollyfile-graph.mjs";
import { discoverImageDefinitions, imageRegistryJson, inspectStaticSources, selectImageDefinitions } from "./image-definitions.mjs";
import { recordsAttribute, routeRecords } from "./image-menu.mjs";
import { readLargeFile, sha256 } from "./sha256.mjs";
import { verifySnapshotIdentity } from "./snapshot-identity.mjs";
import { decodeSystemSnapshot } from "./system-snapshot-format.mjs";
import { readWasmInterface } from "./wasm-interface.mjs";
import { verifyDocumentationLinks } from "./package-documentation.mjs";
import { buildIdentities, buildIdModules, builtHere } from "./write-build-id.mjs";
import { offlineFiles } from "./offline-files.mjs";
import { seedRuntimeFiles } from "../site/seed-runtime.mjs";

export function safePath(path) {
  if (!path || /[\\\r\n\0]/.test(path) || path.split("/").some(part => !part || part === "." || part === "..")) {
    throw new Error(`invalid release path: ${path}`);
  }
  return path;
}

export async function fileManifest(root, paths) {
  const lines = [];
  for (const path of [...paths].sort()) {
    const absolute = resolve(root, safePath(path));
    if (!(await lstat(absolute)).isFile()) throw new Error(`release input is not a regular file: ${path}`);
    const hash = createHash("sha256");
    for await (const chunk of createReadStream(absolute)) hash.update(chunk);
    lines.push(`${hash.digest("hex")}  ${path}\n`);
  }
  return lines.join("");
}

async function siteFiles(root, prefix = "") {
  const paths = [];
  for (const entry of await readdir(resolve(root, prefix), { withFileTypes: true })) {
    const path = prefix + entry.name;
    if (path === "release/files.sha256" || path === "release/acceptance.txt") continue;
    if (entry.isDirectory()) paths.push(...await siteFiles(root, `${path}/`));
    else paths.push(path);
  }
  return paths;
}

export async function siteManifest(root) {
  return fileManifest(root, await siteFiles(root));
}

export async function sourceManifest(root) {
  const paths = execFileSync("git", ["ls-files", "-z", "--cached", "--others", "--exclude-standard", "--", ".",
    ":(exclude).pi/**", ":(exclude).pi-subagents/**", ":(exclude)work/**"], { cwd: root, encoding: "utf8" })
    .split("\0").filter(Boolean);
  const deleted = new Set(execFileSync("git", ["ls-files", "-z", "--deleted"], { cwd: root, encoding: "utf8" }).split("\0"));
  return fileManifest(root, paths.filter(path => !deleted.has(path)));
}

// Every image's page carries REGISTRY's records of it, whether scripts/generate-routes.mjs wrote the page or a demo did.
export async function verifyPageRecords(site, registry) {
  const catalog = new Map(JSON.parse(registry).images.map(record => [record.image, record]));
  for (const record of catalog.values()) {
    const page = await readFile(resolve(site, record.image, "index.html"), "utf8").catch(() => null);
    if (page !== null && !page.includes(recordsAttribute(routeRecords(record, catalog)))) throw new Error(`${record.image}: release page record mismatch`);
  }
}

async function verifySite(site) {
  const loadGraph = createDollyfileGraphLoader(site);
  await verifyDocumentationLinks(site);
  const distText = file => readFile(resolve(site, "dist", file), "utf8");
  const json = async file => JSON.parse(await distText(file));
  // The runtime's generated modules are code: each must be the bytes its build writes.
  const identity = await buildIdentities(resolve(site, "dist/dolly.wasm"), resolve(site, "dist/dolly.data"));
  for (const [file, text] of Object.entries(buildIdModules(identity))) {
    if (await distText(file) !== text) throw new Error(`release ${file} mismatch`);
  }
  if (await distText("dolly-offline.json") !== await offlineFiles(site)) throw new Error("release dolly-offline.json mismatch");
  const imageBuildId = identity.imageBuildId;
  if (!seedRuntimeFiles(await readFile(resolve(site, "dist/dolly-seed-runtime.data")), imageBuildId)) {
    throw new Error("release dolly-seed-runtime.data is another seed's");
  }
  const processContract = await readWasmInterface(resolve(site, "dist/dolly-process-0.wasm"));
  const processDigest = Buffer.from(contractDigest(processContract)).toString("hex");
  if (await distText("dolly-process-abi.mjs") !== digestModuleSource(processContract, "DOLLY_PROCESS_ABI_DIGEST")) {
    throw new Error("release process ABI digest mismatch");
  }
  const browserContract = await readWasmInterface(resolve(site, "dist/dolly-browser-0.wasm"));
  const runtime = await readWasmInterface(resolve(site, "dist/dolly.wasm"));
  validateBrowserImports(browserContract.imports, runtime.imports);
  // Documentation may include recipe text for images outside this release.
  const registry = await distText("dolly-images.json");
  const definitions = await selectImageDefinitions(await discoverImageDefinitions(site),
    JSON.parse(registry).images.map(({ image }) => image).join(","));
  const sources = await inspectStaticSources(site, definitions);
  if (registry !== await imageRegistryJson(site, definitions, sources)) throw new Error("release image registry mismatch");
  await verifyPageRecords(site, registry);
  for (const definition of definitions) {
    const image = definition.image;
    const graph = await loadGraph(definition.filename);
    const metadata = await json(`dolly-${image}-system-snapshot.json`);
    const inputs = await Promise.all(graph.artifacts.map(async reference => ({
      recipeSha256: reference.sha256,
      sha256: (await json(`dolly-${reference.image}-system-snapshot.json`)).sha256,
    })));
    if (!imageInputsMatch(metadata.inputs, inputs)) throw new Error(`${image}: release image inputs mismatch`);
    if (!builtHere(metadata, image, identity) ||
        metadata.formatVersion !== 2 || metadata.identityVersion !== 2 ||
        !Number.isSafeInteger(metadata.byteLength) || metadata.byteLength < 16 ||
        metadata.byteLength > MAX_SNAPSHOT_BYTES || metadata.encoding !== "packs") {
      throw new Error(`${image}: release snapshot identity mismatch`);
    }
    const parts = [];
    for (const pack of validateSnapshotPacks(metadata)) {
      const compressed = await readLargeFile(resolve(site, `dist/packs/${pack.sha256}.snapshot.gz`));
      if (compressed.length !== pack.encodedByteLength) throw new Error(`${image}: pack size mismatch`);
      const part = gunzipSync(compressed, { maxOutputLength: pack.byteLength });
      if (part.length !== pack.byteLength || sha256(part) !== pack.sha256) throw new Error(`${image}: pack digest mismatch`);
      parts.push(part);
    }
    const bytes = mergeSnapshotRecords(parts);
    if (bytes.length !== metadata.byteLength || sha256(bytes) !== metadata.sha256) {
      throw new Error(`${image}: release snapshot digest mismatch`);
    }
    const parsed = decodeSystemSnapshot(bytes);
    const entry = verifySnapshotIdentity(definition, graph, parsed, processContract, processDigest);
    for (const [key, expected] of Object.entries({
      recipes: recipeRecords(graph),
      entry, manifest: parsed.manifest,
    })) {
      if (JSON.stringify(metadata[key]) !== JSON.stringify(expected)) throw new Error(`${image}: release ${key} mismatch`);
    }
  }
  // Acceptance builds FROM each image; packages are checked by the images that INSTALL them.
  return definitions.filter(({ parsed }) => parsed.role !== "package").map(({ image }) => image);
}

async function verifyReleaseFiles(site) {
  const manifest = await readFile(resolve(site, "release/files.sha256"), "utf8");
  if (manifest !== await siteManifest(site)) throw new Error("release file manifest mismatch");
  return manifest;
}

const acceptanceText = (manifest, images) => `DOLLY-ACCEPTANCE 1\nfiles sha256:${sha256(manifest)}\n` +
  images.map(image => `PASS image-inventory ${image}\n`).join("");

async function verifyAcceptance(site, manifest, images) {
  if (await readFile(resolve(site, "release/acceptance.txt"), "utf8") !== acceptanceText(manifest, images)) {
    throw new Error("release browser acceptance is missing or belongs to different bytes");
  }
}

async function verifySource(site, sourceRoot) {
  const commit = execFileSync("git", ["rev-parse", "HEAD"], { cwd: sourceRoot, encoding: "utf8" });
  if (await readFile(resolve(site, "release/source.commit"), "utf8") !== commit ||
      await readFile(resolve(site, "release/source.sha256"), "utf8") !== await sourceManifest(sourceRoot)) {
    throw new Error("release source does not match the selected checkout");
  }
}

// Every file against the seal, every image against its metadata and the acceptance
// against both: the gate before a release is deployed (scripts/release-checklist.sh).
export async function verifyRelease(site, sourceRoot) {
  const manifest = await verifyReleaseFiles(site);
  const images = await verifySite(site);
  await verifyAcceptance(site, manifest, images);
  if (sourceRoot) await verifySource(site, sourceRoot);
  return sha256(manifest);
}

// The digest of the release's seal, which accept wrote with the acceptance of the
// same bytes; the files are checked against it where they are read.
async function sealDigest(site) {
  const digest = sha256(await readFile(resolve(site, "release/files.sha256")));
  const acceptance = await readFile(resolve(site, "release/acceptance.txt"), "utf8").catch(() => "");
  if (!acceptance.startsWith(`DOLLY-ACCEPTANCE 1\nfiles sha256:${digest}\n`)) {
    throw new Error("release browser acceptance is missing or belongs to different bytes");
  }
  return digest;
}

// Every file of a sealed release as [path, bytes], each checked against the
// seal as it is read, then the seal itself.
export async function* releaseFiles(site) {
  // Verification resolves a release's links against its real location.
  site = await realpath(site);
  const digest = await sealDigest(site);
  const manifest = await readFile(resolve(site, "release/files.sha256"));
  if (sha256(manifest) !== digest) throw new Error("release changed before export");
  for (const row of manifest.toString().trimEnd().split("\n")) {
    const bytes = await readLargeFile(resolve(site, row.slice(66)));
    if (sha256(bytes) !== row.slice(0, 64)) throw new Error(`release changed during export: ${row.slice(66)}`);
    yield [row.slice(66), bytes];
  }
  yield ["release/files.sha256", manifest];
  yield ["release/acceptance.txt", await readFile(resolve(site, "release/acceptance.txt"))];
}

// Moves the verified site into RELEASES, so it must be staged on the same filesystem.
export async function publishRelease(site, releases) {
  const digest = await sealDigest(site);
  await mkdir(releases, { recursive: true });
  const temporary = await mkdtemp(resolve(releases, ".publish-"));
  try {
    const destination = resolve(releases, digest);
    try {
      await rename(site, destination);
    } catch (error) {
      if (!["EEXIST", "ENOTEMPTY"].includes(error.code) || await sealDigest(destination) !== digest) throw error;
    }
    await symlink(digest, resolve(temporary, "current"));
    await rename(resolve(temporary, "current"), resolve(releases, "current"));
  } finally {
    await rm(temporary, { recursive: true, force: true });
  }
  return digest;
}

// Verifies the staged site once, accepts its images in Chrome and seals the bytes it
// verified: publish and export check the files against that seal.
async function acceptSite(site, project) {
  const images = await verifySite(site);
  const manifest = await siteManifest(site);
  const [{ acceptImage, startSiteServer }, { chromium }] = await Promise.all([
    import("./accept-release.mjs"), import("playwright-core")]);
  // Four side by side (24.5 min one at a time, 12.2 side by side on 0.1.7's release:
  // tasks/20261116-140603-buildtime-03), each with a server whose requests are its own.
  const queue = [...images], failures = [];
  await Promise.all(Array.from({ length: Math.min(4, images.length) }, async () => {
    const server = await startSiteServer(site);
    try {
      while (queue.length && !failures.length) {
        const image = queue.shift();
        // A new profile per image: only the release can supply its artifacts. Its
        // origin-private storage is on disk, as a person's is; an off-the-record
        // context holds it in memory, under a limit (3.8 GB on 2026-11-05) that
        // a build on a 1.6 GB image exceeded.
        const profile = await mkdtemp(resolve(tmpdir(), "dolly-acceptance-"));
        const browser = await chromium.launchPersistentContext(profile, { channel: "chrome", headless: true,
          args: ["--no-sandbox", "--disable-gpu", "--enable-unsafe-webgpu"] });
        const deadline = setTimeout(() => void browser.close(), 900_000);
        try {
          await acceptImage(browser, server, image);
          console.log(`dolly: accepted ${image}`);
        } catch (error) {
          failures.push(new Error(`${image}: release browser acceptance failed: ${error.message}`, { cause: error }));
        } finally {
          clearTimeout(deadline);
          await browser.close();
          await rm(profile, { recursive: true, force: true });
        }
      }
    } finally {
      await server.close();
    }
  }));
  if (failures.length) throw failures[0];
  await verifySource(site, project);
  await writeFile(resolve(site, "release/files.sha256"), manifest);
  await writeFile(resolve(site, "release/acceptance.txt"), acceptanceText(manifest, images));
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [command, directory, sourceDirectory] = process.argv.slice(2);
  if (!directory) throw new Error("usage: site-release.mjs source|accept|verify|publish SITE [PROJECT|RELEASES]");
  const site = resolve(directory);
  const project = sourceDirectory ? resolve(sourceDirectory) : undefined;
  if (command === "source" && project) {
    await mkdir(resolve(site, "release"), { recursive: true });
    await writeFile(resolve(site, "release/source.commit"),
      execFileSync("git", ["rev-parse", "HEAD"], { cwd: project, encoding: "utf8" }));
    await writeFile(resolve(site, "release/source.sha256"), await sourceManifest(project));
  } else if (command === "accept" && project) {
    await acceptSite(site, project);
  } else if (command === "verify") {
    console.log(`dolly: verified release ${await verifyRelease(site, project)}`);
  } else if (command === "publish" && project) {
    console.log(`dolly: published release ${await publishRelease(site, project)}`);
  } else throw new Error("usage: site-release.mjs source|accept|verify|publish SITE [PROJECT|RELEASES]");
}
