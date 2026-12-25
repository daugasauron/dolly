import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { resolve } from "node:path";
import test from "node:test";
import { readSnapshot } from "../scripts/image-snapshot.mjs";
import { decodeSystemSnapshot, decodeSnapshotEnvironment } from "../scripts/system-snapshot-format.mjs";
import { readWasmInterface } from "../scripts/wasm-interface.mjs";
import { validateProcessInterface } from "../page/process-abi.mjs";
import { DOLLY_PROCESS_ABI_DIGEST } from "../dist/dolly-process-abi.mjs";
import catalog from "../dist/dolly-images.json" with { type: "json" };

const selected = new Set(catalog.images.map(({ image }) => image));

test("the compiler executable obeys the process ABI", async () => {
  const contract = await readWasmInterface(new URL("../dist/dolly-process-0.wasm", import.meta.url));
  validateProcessInterface(contract, await readWasmInterface(
    new URL("../build/seed-compiler/usr/libexec/dolly/process-bin/compiler", import.meta.url)), DOLLY_PROCESS_ABI_DIGEST);
});

test("the terminal copies Ghostty runtime bytes without its compiler or development files",
  { skip: !selected.has("display") }, async () => {
  const load = async name => decodeSystemSnapshot(await readSnapshot(resolve(import.meta.dirname, "../dist"), name));
  // display@0's terminal is the display package, laid over every session (host/display/terminal.mjs).
  const terminal = await load("display"), builder = await load("ghostty-build"), image = await load("default");
  for (const path of ["/usr/bin/zig", "/usr/lib/zig/std/std.zig",
    "/usr/lib/libghostty-vt.a", "/usr/include/ghostty/vt.h"]) {
    assert.ok(builder.files.has(path), `builder must retain ${path}`);
    assert.ok(!terminal.entries.has(path), `the terminal must not retain ${path}`);
  }
  assert.ok(!terminal.manifest.some(path => path.startsWith("/usr/lib/zig/") ||
    path.startsWith("/usr/include/ghostty/")));
  assert.ok(!terminal.entries.has("/usr/include/ghostty.h"));
  for (const path of ["/usr/lib/libdisplay.so", "/usr/share/fonts/IosevkaTerm-SemiBold.ttf",
    "/usr/share/licenses/ghostty/LICENSE", "/usr/share/licenses/uucode/LICENSE.md"]) {
    assert.ok(terminal.files.has(path), path);
    assert.deepEqual(terminal.files.get(path), builder.files.get(path), path);
    assert.ok(!image.entries.has(path), `an image does not carry the terminal's ${path}`);
  }
  const environment = decodeSnapshotEnvironment(image.files.get("/etc/dolly/environment"));
  // No X server: upstream programs read DISPLAY as one.
  assert.equal(environment.has("DISPLAY"), false);
  assert.equal(environment.has("ZIG_LIB_DIR"), false);
});

test("the Zig archive installs exactly its supported-target SDK roots", {
  skip: !catalog.staticSources.some(source => source.path === "/dist/static/default/zig.tar"),
}, async () => {
  const roots = (await readFile(new URL("../config/zig-sdk-files.txt", import.meta.url), "utf8"))
    .split("\n").filter(line => line && !line.startsWith("#"));
  assert.equal(new Set(roots).size, roots.length);
  const files = execFileSync("tar", ["-tf",
    new URL("../dist/static/default/zig.tar", import.meta.url).pathname], { encoding: "utf8" })
    .trimEnd().split("\n");
  const sdk = files.filter(path => path.startsWith("usr/lib/zig/"))
    .map(path => path.slice("usr/lib/zig/".length));
  assert.deepEqual([...new Set(sdk.map(path => path.split("/")[0]))].sort(), roots.sort());
  assert.deepEqual(files.filter(path => !path.startsWith("usr/lib/zig/") && !path.startsWith("tmp/")),
    ["usr/share/licenses/zig/LICENSE"]);
  for (const required of ["std/std.zig", "compiler/test_runner.zig", "compiler_rt.zig",
    "compiler_rt/udivmodti4_test.zig", "c.zig", "zig.h"]) assert.ok(sdk.includes(required), required);
});
