// What a program's file must carry beside its imports for this runtime to run it.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { DOLLY_PROCESS_ABI_DIGEST } from "../dist/dolly-process-abi.mjs";
import { libcStamp, unshareMemoryImport, validateProcessInterface } from "../page/process-abi.mjs";
import { appendCustomSection, parseWasmInterface } from "../page/wasm-interface.mjs";

const program = new Uint8Array(await readFile(new URL("../build/process-minimal.wasm", import.meta.url)));
const contract = parseWasmInterface(await readFile(new URL("../dist/dolly-process-0.wasm", import.meta.url)));
const validate = bytes => validateProcessInterface(contract, parseWasmInterface(bytes), DOLLY_PROCESS_ABI_DIGEST);
// PROGRAM with the bytes of its section NAME changed in place.
function altered(name, change) {
  const bytes = program.slice(), { data } = parseWasmInterface(bytes).customSectionData.find(section => section.name === name);
  change(data);
  return bytes;
}

test("a program of another process ABI, or of two, does not run", () => {
  assert.throws(() => validate(altered("dolly.process", stamp => { stamp[0] ^= 1; })), /wrong dolly.process stamp/);
  assert.throws(() => validate(appendCustomSection(program, "dolly.process", Uint8Array.of(1))), /exactly one dolly.process/);
  assert.throws(() => validate(appendCustomSection(program, "dylink.0", new Uint8Array())), /side module/);
  assert.throws(() => validate(altered("dolly.process.memory", record => { record[8] ^= 1; })), /does not match its memory import/);
});

test("a program names one libc, whose hex is its stamp", () => {
  const one = appendCustomSection(program, "dolly.libc", Uint8Array.of(0xab, 1));
  assert.equal(libcStamp(parseWasmInterface(program)), "");
  assert.equal(libcStamp(parseWasmInterface(one)), "ab01");
  assert.throws(() => libcStamp(parseWasmInterface(appendCustomSection(one, "dolly.libc", Uint8Array.of(2)))), /more than one dolly.libc/);
});

test("a program without threads gets an unshared memory of the same limits, once", () => {
  const memory = bytes => parseWasmInterface(bytes).imports.find(({ name }) => name === "memory").type;
  const bytes = program.slice();
  unshareMemoryImport(bytes);
  assert.deepEqual(memory(bytes), { ...memory(program), shared: false });
  assert.throws(() => unshareMemoryImport(bytes), /not shared/);
  assert.throws(() => unshareMemoryImport(program.slice(), "process"), Error);
});
