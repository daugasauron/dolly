#!/usr/bin/env node
// Makes the kernel the kernel image built inside Dolly (Dollyfile-kernel's
// /usr/lib/dolly/kernel.wasm) the seed's: .cache/dolly-seed-kernel-SHA256.wasm, pinned in
// config/source-pins.sh with the asset URL of the GitHub release being developed, which carries
// it beside the seed's compiler. scripts/build.sh serves it as dist/dolly.wasm. Run it after
// building the kernel image: a digest it leaves unchanged is the fixed point, the kernel that
// built itself. Usage: node scripts/pin-seed-kernel.mjs
import { createHash } from "node:crypto";
import { readFile, writeFile } from "node:fs/promises";
import { join, resolve } from "node:path";
import { readSnapshot } from "./image-snapshot.mjs";
import { decodeSystemSnapshot } from "./system-snapshot-format.mjs";
import { DOLLY_VERSION } from "../page/version.mjs";

const project = resolve(import.meta.dirname, "..");
const { files } = decodeSystemSnapshot(await readSnapshot(join(project, "dist"), "kernel"));
const kernel = files.get("/usr/lib/dolly/kernel.wasm");
if (!kernel) throw new Error("the kernel image holds no /usr/lib/dolly/kernel.wasm");
const sha256 = createHash("sha256").update(kernel).digest("hex");
const name = `dolly-seed-kernel-${sha256}.wasm`;
await writeFile(join(project, ".cache", name), kernel);
const pins = join(project, "config/source-pins.sh");
let text = await readFile(pins, "utf8");
for (const [key, value] of [["URL", `'https://github.com/daugasauron/dolly/releases/download/v${DOLLY_VERSION}/${name}'`],
  ["SHA256", sha256]]) {
  const line = new RegExp(`^DOLLY_SEED_KERNEL_${key}=.*$`, "m");
  if (!line.test(text)) throw new Error(`config/source-pins.sh has no DOLLY_SEED_KERNEL_${key}`);
  text = text.replace(line, `DOLLY_SEED_KERNEL_${key}=${value}`);
}
await writeFile(pins, text);
console.log(`dolly: the seed's kernel is .cache/${name}`);
