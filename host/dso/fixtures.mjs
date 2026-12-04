import { readFile, writeFile, mkdtemp, rm } from "node:fs/promises";
import { execFileSync } from "node:child_process";
import { resolve, relative } from "node:path";
import { appendCustomSection } from "../../page/wasm-interface.mjs";
import { readWasmInterface } from "../../scripts/wasm-interface.mjs";
import { validateDsoInterface } from "./interface.mjs";
import { DOLLY_PROCESS_ABI_DIGEST } from "../../dist/dolly-process-abi.mjs";

// The build passes its pinned container command; one launch assembles every
// fixture. All staging is owned here and removed even on failure; fixtures
// never enter the userspace seed.
const [command, ...args] = process.argv.slice(2);
if (!command) throw new Error("expected the pinned container command");
const host = await readFile("test/fixtures/process-dso-host.wat", "utf8");
const library = await readFile("test/fixtures/dso-types.wat", "utf8");
function change(source, from, to) {
  if (!source.includes(from)) throw new Error(`missing fixture fragment: ${from}`);
  return source.replace(from, to);
}
const own = '(func (export "answer") (param i64) (result i64) (i64.add (local.get 0) (i64.const 1)))';
const cases = {
  "process-dso-host": host,
  "process-dso-bad-host": change(host, '(export "__dolly_dso_allocate") (param $size i64)',
    '(export "__dolly_dso_allocate") (param $size i32)').replace('(local.get $size)', '(i64.extend_i32_u (local.get $size))'),
  "dso-types": library,
  "dso-local": library.replaceAll('"answer"', '"provided"'),
  "dso-wrong-self": change(library, own, own.replaceAll("i64", "i32")),
  "dso-wrong-provider": change(library, '(import "env" "answer" (func $answer (param i64) (result i64)))',
    '(import "env" "provided" (func $provided (param i32) (result i32)))\n  (func $answer (param i64) (result i64) (local.get 0))'),
  "dso-wrong-stack": change(library, '(global (mut i64))', '(global (mut i32))'),
  "dso-wrong-table": change(library, '(table i64 0 funcref)', '(table 0 funcref)')
    .replace('(global.get $answer)))', '(i32.wrap_i64 (global.get $answer))))'),
  "dso-wrong-memory": change(library, '262144 shared', '262144'),
  "dso-small-memory": change(library, '262144 shared', '1 shared'),
  "dso-small-table": change(library, '(table i64 0 funcref)', '(table i64 0 0 funcref)'),
  "dso-wrong-base": change(library, '"__memory_base" (global i64)', '"__memory_base" (global (mut i64))'),
  "dso-wrong-tag": change(library, '(tag (param i64))', '(tag (param i32))'),
  "dso-wrong-got": change(library, '(global $answer (mut i64))', '(global $answer i64)'),
  "dso-wrong-symbol-kind": change(library, '(import "GOT.func" "answer"', '(import "GOT.func" "data"'),
  "dso-wrong-data": change(library, '(export "data") i64 (i64.const 16384)', '(export "data") i32 (i32.const 16384)'),
  "dso-wrong-hook": change(library, '(export "__wasm_call_ctors")', '(export "__wasm_call_ctors") (param i32)'),
  "dso-start": library.trim().slice(0, -1) + '\n  (func $initialize (i32.store (i64.const 76) (i32.const 1))) (start $initialize))',
  "dso-libc": library,
};
const staging = await mkdtemp(resolve("build/dso-fixtures-"));
try {
  const flags = "--enable-memory64 --enable-reference-types --enable-threads --enable-exception-handling --disable-compact-imports";
  const staged = name => relative(process.cwd(), resolve(staging, name));
  for (const [name, source] of Object.entries(cases)) await writeFile(`${staged(name)}.wat`, source);
  execFileSync(command, [...args, "bash", "-euc", Object.keys(cases)
    .map(name => `/emsdk/upstream/bin/wasm-as ${staged(name)}.wat ${flags} -o ${staged(name)}.wasm`).join("\n")],
    { stdio: "inherit" });
  for (const name of Object.keys(cases)) {
    let bytes = new Uint8Array(await readFile(`${staged(name)}.wasm`));
    if (name.startsWith("dso-")) {
      bytes = appendCustomSection(bytes, "dylink.0", Uint8Array.of(1, 4, 16, 0, 0, 0));
      bytes = appendCustomSection(bytes, "dolly.process.dso", Buffer.from(DOLLY_PROCESS_ABI_DIGEST, "hex"));
    }
    // A library linked against a libc that stamps its ABI.
    if (name === "dso-libc") bytes = appendCustomSection(bytes, "dolly.libc", new Uint8Array(32).fill(1));
    await writeFile(`build/${name}.wasm`, bytes);
  }
} finally { await rm(staging, { recursive: true, force: true }); }
// The hosts carry the process contract's stamp; the library satisfies dolly-dso-0,
// as the process Worker's loader checks it (provider symbols are checked at load).
execFileSync(process.execPath, ["scripts/dolly-abi.mjs", "stamp-process", "build/dolly-process-0.wasm",
  "build/process-dso-host.wasm", "build/process-dso-bad-host.wasm"], { stdio: "inherit" });
validateDsoInterface(await readWasmInterface("build/dolly-dso-0.wasm"), await readWasmInterface("build/dso-types.wasm"),
  DOLLY_PROCESS_ABI_DIGEST);
