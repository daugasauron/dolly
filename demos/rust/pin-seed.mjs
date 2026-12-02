#!/usr/bin/env node
// The next Rust seed: rust-build's /opt/rust-sdk, rustc and its standard library as Dolly built
// them, without what rust-sdk makes itself (the rustc wrapper, the linker adapter and its
// object, rustdoc's links), and the cargo package's Cargo, pinned as DOLLY_RUST_SEED
// (scripts/seed-archive.mjs). Run it after building cargo: a digest it leaves unchanged is the
// fixed point. With DIRECTORY, the seed is the files under it at their image paths, as
// build-rust-toolchain.sh leaves them. Usage: node demos/rust/pin-seed.mjs [DIRECTORY]
import { readFile, readdir } from "node:fs/promises";
import { join, relative, resolve } from "node:path";
import { decodeSystemSnapshot } from "../../scripts/system-snapshot-format.mjs";
import { pinSeedArchive } from "../../scripts/seed-archive.mjs";

const project = resolve(import.meta.dirname, "../..");
const snapshot = async image => decodeSystemSnapshot(await readFile(join(project, `dist/dolly-${image}-system.snapshot`))).files;

async function built() {
  const sdkOwn = new Set(["/opt/rust-sdk/bin/rustc", "/opt/rust-sdk/bin/dolly-rust-link", "/opt/rust-sdk/lib/dolly-rust-futex.o"]);
  const files = new Map([...await snapshot("rust-build")].filter(([path]) => path.startsWith("/opt/rust-sdk/") && !sdkOwn.has(path)));
  files.set("/usr/bin/cargo", (await snapshot("cargo")).get("/usr/bin/cargo"));
  return files;
}

async function under(directory) {
  const files = new Map();
  for (const entry of await readdir(directory, { recursive: true, withFileTypes: true })) {
    if (!entry.isFile()) continue;
    const path = join(entry.parentPath, entry.name);
    files.set(`/${relative(directory, path)}`, await readFile(path));
  }
  return files;
}

const [directory] = process.argv.slice(2);
const files = directory ? await under(resolve(directory)) : await built();
if (!files.has("/opt/rust-sdk/bin/rustc-real") || !files.get("/usr/bin/cargo")) throw new Error("the seed holds no compiler or Cargo");
await pinSeedArchive("DOLLY_RUST_SEED", files);
