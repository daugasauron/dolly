#!/usr/bin/env node
// The seed's compiler for new contracts, for the round that brings them: the pinned compiler
// and bootstrap with each contract digest they carry replaced by the new contract's. The
// process contract's is in their own dolly.process stamp and in the copy the compiler writes
// into what it links; the kernel-plugin contract's is the one the compiler stamps a plugin
// with. Its libc stays the old contract's, so this is right only while the new contracts keep
// every operation and layout of the old ones. The round then builds llvm-cc under the new
// contracts and pins that (demos/llvm/pin-seed-compiler.mjs), and no restamped compiler is
// left (docs/sources.md). Run it after npm run build:runtime has stopped at the seed
// compiler, then build again: the stopped build left build/generated/ as the build before
// wrote it, which is where the compiler's kernel-plugin digest is read.
import { execFile } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdtemp, readFile, rename, rm, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { promisify } from "node:util";
import { contractDigest } from "./dolly-abi.mjs";
import { parseWasmInterface, readWasmInterface } from "./wasm-interface.mjs";
import { validateProcessInterface } from "../page/process-abi.mjs";
import { hex } from "../page/static-asset.mjs";
import { DOLLY_VERSION } from "../page/version.mjs";

const project = resolve(import.meta.dirname, "..");
const run = promisify(execFile);
const pins = join(project, "config/source-pins.sh");
let text = await readFile(pins, "utf8");
const pinned = /^DOLLY_SEED_COMPILER_SHA256=([0-9a-f]{64})$/m.exec(text)?.[1];
if (!pinned) throw new Error("config/source-pins.sh pins no seed compiler");
const processContract = await readWasmInterface(join(project, "build/dolly-process-0.wasm"));
const processDigest = Buffer.from(contractDigest(processContract));
const pluginDigest = Buffer.from(contractDigest(await readWasmInterface(join(project, "build/dolly-kernel-plugin-0.wasm"))));
// The digest a header of build/generated/ holds (scripts/dolly-abi.mjs emit-digest-header).
const built = async name => Buffer.from((await readFile(join(project, "build/generated", name), "utf8"))
  .match(/0x[0-9a-f]{2}/g).map(byte => Number(byte)));
const places = (bytes, digest) => {
  const found = [];
  for (let at = bytes.indexOf(digest); at >= 0; at = bytes.indexOf(digest, at + 1)) found.push(at);
  return found;
};

const staging = await mkdtemp(join(project, "build/.seed-compiler-"));
try {
  await run("tar", ["-xf", join(project, ".cache", `dolly-seed-compiler-${pinned}.tar`), "-C", staging]);
  let changed = false;
  // The compiler holds the process digest twice, the bootstrap beside it once (its stamp).
  for (const [name, count] of [["compiler", 2], ["bootstrap", 1]]) {
    const path = join(staging, "usr/libexec/dolly/process-bin", name);
    const bytes = await readFile(path);
    const stamps = parseWasmInterface(new Uint8Array(bytes), path).customSectionData.filter(section => section.name === "dolly.process");
    if (stamps.length !== 1) throw new Error(`the seed's ${name} has ${stamps.length} dolly.process stamps`);
    const carried = [[Buffer.from(stamps[0].data), processDigest, count]];
    if (name === "compiler" && !bytes.includes(pluginDigest)) {
      if (!carried[0][0].equals(await built("dolly-process-abi-digest.h"))) {
        throw new Error("build/generated/ is not of the build the seed's compiler came from: its kernel-plugin digest is unknown");
      }
      carried.push([await built("dolly-kernel-plugin-abi-digest.h"), pluginDigest, 1]);
    }
    for (const [old, replacement, expected] of carried) {
      if (old.equals(replacement)) continue;
      const found = places(bytes, old);
      if (found.length !== expected) throw new Error(`the seed's ${name} holds the digest ${hex(old)} ${found.length} times, not ${expected}`);
      for (const at of found) replacement.copy(bytes, at);
      changed = true;
    }
    validateProcessInterface(processContract, parseWasmInterface(new Uint8Array(bytes), path), hex(processDigest));
    if (name === "compiler" && !bytes.includes(pluginDigest)) throw new Error("the seed's compiler still carries another kernel-plugin digest");
    await writeFile(path, bytes);
  }
  if (!changed) {
    console.log("dolly: the seed's compiler is already for these contracts");
    process.exit(0);
  }
  const archive = join(staging, "seed-compiler.tar");
  await run("node", [join(project, "scripts/build-source-tar.mjs"), archive, join(staging, "usr"), "/usr"]);
  const sha256 = createHash("sha256").update(await readFile(archive)).digest("hex");
  const name = `dolly-seed-compiler-${sha256}.tar`;
  await rename(archive, join(project, ".cache", name));
  for (const [key, value] of [["URL", `'https://github.com/daugasauron/dolly/releases/download/v${DOLLY_VERSION}/${name}'`],
    ["SHA256", sha256]]) {
    text = text.replace(new RegExp(`^DOLLY_SEED_COMPILER_${key}=.*$`, "m"), `DOLLY_SEED_COMPILER_${key}=${value}`);
  }
  await writeFile(pins, text);
  console.log(`dolly: the seed's compiler for process contract ${hex(processDigest)} and kernel-plugin contract ${hex(pluginDigest)} is .cache/${name}`);
} finally {
  await rm(staging, { recursive: true, force: true });
}
