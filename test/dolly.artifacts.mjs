import { basename } from "node:path";
import { fileURLToPath } from "node:url";
import { hostManifests } from "../host/manifests.mjs";
import { hostFiles } from "../scripts/host-modules.mjs";
import assert from "node:assert/strict";
import { Buffer } from "node:buffer";
import { createHash } from "node:crypto";
import { access, readdir, readFile } from "node:fs/promises";
import test from "node:test";

import {
  validateBrowserImports,
  validateProcess,
  validateRuntime,
} from "../scripts/dolly-abi.mjs";
import {
  formatWasmType,
  readWasmInterface,
  Reader,
  sameWasmType,
} from "../scripts/wasm-interface.mjs";
import {
  discoverImageDefinitions,
  inspectStaticSources,
} from "../scripts/image-definitions.mjs";
import { loadDollyfileGraph, recipeRecords } from "../scripts/dollyfile-graph.mjs";
import { checkSnapshot, readSnapshot } from "../scripts/image-snapshot.mjs";
import { siteReference, sitePath } from "../page/static-asset.mjs";

const directory = fileURLToPath(new URL("../dist", import.meta.url));
const artifact = (name) => new URL(`../dist/${name}`, import.meta.url);
const json = async name => JSON.parse(await readFile(artifact(name), "utf8"));
const contractArtifact = file => artifact(`${basename(file, ".wat")}.wasm`);
const kernelPluginContractPath = new URL(
  "../dist/dolly-kernel-plugin-0.wasm",
  import.meta.url,
);
const processContractPath = new URL("../dist/dolly-process-0.wasm", import.meta.url);

test("the resident kernel plugin contract is exact, wasm64, and has no command entry", async () => {
  const contract = await readWasmInterface(kernelPluginContractPath);
  const memory = contract.imports.find((entry) => entry.module === "env" && entry.name === "memory");
  const table = contract.imports.find(
    (entry) => entry.module === "env" && entry.name === "__indirect_function_table",
  );

  assert.equal(formatWasmType(memory.type), "memory64(min=1024,max=262144,shared)");
  assert.equal(formatWasmType(table.type), "table64(min=1,max=*):funcref");
  assert.deepEqual(contract.exports, []);
  assert.equal(contract.imports.some((item) => item.name === "dolly_toolchain_main"), false);
  assert.equal(contract.imports.some((item) => item.name === "dolly_spawn"), false);
  assert.equal(contract.imports.some((item) => item.name === "dolly_http_perform"), false);
});

test("dolly-process-0 is a minimal private-memory executable contract", async () => {
  const contract = await readWasmInterface(processContractPath);
  const layout = contract.customSectionData.filter(
    (section) => section.name === "dolly.process.layout",
  );
  const expectedLayout = createHash("sha256").update(
    await readFile(new URL("../include/dolly/process.h", import.meta.url)),
  ).digest("hex");
  assert.deepEqual(
    contract.imports.map((entry) => `${entry.module}.${entry.name}`),
    ["env.memory", "dolly_process_0.call"],
  );
  assert.equal(formatWasmType(contract.imports[0].type), "memory64(min=1,max=262144,shared)");
  assert.equal(
    formatWasmType(contract.imports[1].type),
    "func(i32,i64,i64,i64,i64)->(i64)",
  );
  assert.equal(
    formatWasmType(contract.exports.find((entry) => entry.name === "_start").type),
    "func()->()",
  );
  assert.equal(layout.length, 1);
  assert.equal(Buffer.from(layout[0].data).toString("hex"), expectedLayout);
});

test("dso@0's ABI digest is the SHA-256 of its assembled process contract and its header", async () => {
  const { DOLLY_DSO_ABI_DIGEST } = await import("../host/dso/abi.mjs");
  const digest = createHash("sha256").update(await readFile(artifact("dolly-dso-0.wasm")))
    .update(await readFile(new URL("../host/dso/dso.h", import.meta.url))).digest("hex");
  assert.equal(digest, DOLLY_DSO_ABI_DIGEST);
});

test("a statically linked process executable satisfies dolly-process-0", async () => {
  const executablePath = new URL("../build/seed-compiler/usr/libexec/dolly/process-bin/bootstrap", import.meta.url);
  await validateProcess(processContractPath, [executablePath]);
  const executable = await readWasmInterface(executablePath);
  assert.equal(executable.customSections.includes("dylink.0"), false);
  assert.equal(executable.customSections.includes("dolly.process"), true);
  assert.equal(executable.customSections.includes("dolly.process.memory"), true);
  assert.deepEqual(
    executable.imports.map((entry) => `${entry.module}.${entry.name}`),
    ["env.memory", "dolly_process_0.call"],
  );
});

test("the production seed contains only bootstrap and compiler executables, not acceptance probes", async () => {
  const { decodeSnapshotRecords } = await import("../page/snapshot-records.mjs");
  const files = decodeSnapshotRecords(await readFile(artifact("dolly.data")));
  const prefix = "/usr/libexec/dolly/process-bin/";
  assert.deepEqual([...files.keys()].filter(path => path.startsWith(prefix))
    .map(path => path.slice(prefix.length)), ["bootstrap", "compiler"]);
  // build.sh seeds the pinned compiler and bootstrap from their archive.
  for (const name of ["bootstrap", "compiler"]) {
    const built = new URL(`../build/seed-compiler/usr/libexec/dolly/process-bin/${name}`, import.meta.url);
    assert.deepEqual(Buffer.from(files.get(prefix + name).data), await readFile(built));
  }
  // No other binary but the two contracts, no archive or object: the bootstrap compiles the C
  // runtime from its source. The headers are the libc's and the modules'.
  assert.deepEqual([...files.keys()].filter(path => /\.(a|o|so|wasm)$/.test(path)),
    ["/usr/lib/dolly/dolly-kernel-plugin-0.wasm", "/usr/lib/dolly/process/dolly-process-0.wasm"]);
  const build = path => new URL(`../build/${path}`, import.meta.url);
  for (const path of [...files.keys()].filter(path => path.startsWith("/usr/include/"))) {
    const header = path.slice("/usr/include/".length);
    const from = header.startsWith("dolly/") ? build(`seed-include/${header}`) : build(`libc-source/sysroot/usr/include/${header}`);
    assert.deepEqual(Buffer.from(files.get(path).data), await readFile(from), path);
  }
  assert.ok(files.has("/usr/include/stdio.h") && files.has("/usr/src/libc/build.list"));
  const list = Buffer.from(files.get("/usr/src/libc/build.list").data).toString();
  // A module whose manifest names a package is not in the seed, and that package's recipe
  // takes its headers and clients; every other module's are in the seed.
  const definitions = await discoverImageDefinitions(new URL("..", import.meta.url).pathname);
  for (const { name, package: image } of hostManifests) {
    const taken = image && definitions.find(definition => definition.image === image).parsed.sources
      .map(({ location }) => location.slice(1));
    for (const { file } of [...hostFiles("headers"), ...hostFiles("client")].filter(entry => entry.name === name)) {
      if (image) assert.ok(taken.includes(file), `${image} takes ${file}`);
    }
    for (const { file } of hostFiles("headers").filter(entry => entry.name === name && entry.file.startsWith("host/"))) {
      assert.equal(files.has(`/usr/include/dolly/${basename(file)}`), !image, file);
      // The libc's source tree holds the same, and threads@0's, whose client cc -pthread links.
      assert.equal(files.has(`/usr/src/libc/dolly-include/dolly/${basename(file)}`), !image || name === "threads", file);
    }
    if (hostFiles("client").some(entry => entry.name === name)) {
      assert.equal(list.includes(` /usr/lib/dolly/process/libdolly-${name}.a `), !image, name);
    }
  }
});

test("the seed's built C runtime is this seed's: the engine and what its build.list makes", async () => {
  const { decodeSnapshotRecords } = await import("../page/snapshot-records.mjs");
  const { seedRuntimeFiles } = await import("../site/seed-runtime.mjs");
  const { DOLLY_IMAGE_BUILD_ID } = await import(artifact("dolly-image-build-id.mjs"));
  const seed = decodeSnapshotRecords(await readFile(artifact("dolly.data")));
  const files = seedRuntimeFiles(await readFile(artifact("dolly-seed-runtime.data")), DOLLY_IMAGE_BUILD_ID);
  assert.ok(files, "dist/dolly-seed-runtime.data is another seed's");
  const list = Buffer.from(seed.get("/usr/src/libc/build.list").data).toString();
  const outputs = [...list.matchAll(/(?:\s-o|=ar rcs) (\/usr\/lib\/dolly\/process\/\S+)/g)].map(([, path]) => path);
  assert.deepEqual([...files.keys()].sort(), ["/bin/dollyfile", ...outputs].sort());
  assert.deepEqual([...files.keys()].filter(path => seed.has(path)), []);
});

// The names a wasm object defines for programs: its linking section's symbols that are
// defined and neither local nor hidden, those llvm-objdump -t lists as g or w.
function publicNames(object) {
  const reader = new Reader(object.subarray(8));
  while (!reader.done) {
    const id = reader.u8(), section = reader.subreader(reader.u32());
    if (id !== 0 || section.string() !== "linking") continue;
    section.u32(); // its version
    while (!section.done) {
      const type = section.u8(), payload = section.subreader(section.u32());
      if (type !== 8) continue; // WASM_SYMBOL_TABLE
      const names = [];
      for (let count = payload.u32(); count > 0; --count) {
        const kind = payload.u8(), flags = payload.u32(), defined = !(flags & 0x10);
        let name;
        if (kind === 1) { // data: its name, then where a definition lies
          name = payload.string();
          if (defined) { payload.u32(); payload.unsigned(64); payload.unsigned(64); }
        } else if (kind === 3) payload.u32(); // a section
        else { payload.u32(); if (defined || flags & 0x40) name = payload.string(); }
        if (defined && name !== undefined && !(flags & 0x6)) names.push(name);
      }
      return names;
    }
  }
  return [];
}

// An -rdynamic host exports the libc's public names (libc.symbols, from
// libc/interface.txt) and the C++ runtime's, which cc reads from the archives.
// libc.a defines for programs exactly the names interface.txt lists.
test("the C runtime the bootstrap built and the C++ runtime system-build built define what hosts export", async () => {
  const { decodeSnapshotRecords } = await import("../page/snapshot-records.mjs");
  const files = decodeSnapshotRecords(await readSnapshot(directory, "system-build"));
  const sdk = "/usr/lib/dolly/process/";
  // A GNU archive's index: a count, that many member offsets, then the names.
  const defined = name => {
    const archive = Buffer.from(files.get(sdk + name).data);
    assert.equal(archive.toString("latin1", 8, 10), "/ ", `${name} has no index`);
    const index = archive.subarray(68, 68 + Number(archive.toString("latin1", 56, 66)));
    return index.subarray(4 + 4 * index.readUInt32BE(0)).toString().split("\0").filter(Boolean);
  };
  const listed = Buffer.from(files.get(sdk + "libc.symbols").data).toString().split("\n").filter(Boolean);
  assert.deepEqual(listed, (await readFile(new URL("../libc/interface.txt", import.meta.url), "utf8")).split("\n").filter(Boolean));
  // A GNU archive's members, each a 60-byte header (its size at 48) and its bytes, padded to even.
  const archive = Buffer.from(files.get(sdk + "libc.a").data), libc = new Set();
  for (let offset = 8; offset < archive.length;) {
    const size = Number(archive.toString("latin1", offset + 48, offset + 58));
    const member = archive.subarray(offset + 60, offset + 60 + size);
    if (member.toString("latin1", 0, 4) === "\0asm") for (const name of publicNames(member)) libc.add(name);
    offset += 60 + size + (size & 1);
  }
  assert.deepEqual([...libc].sort(), listed);
  assert.ok(["libc++.a", "libc++abi.a", "libunwind.a"].flatMap(defined).length > 3000);
});

test("the process gate can only copy between one process and kernel memory and pass its call", async () => {
  const gate = await readWasmInterface(artifact("dolly-process-gate-0.wasm"));
  assert.deepEqual(
    gate.imports.map((entry) => `${entry.module}.${entry.name}`),
    ["process.memory", "kernel.memory", "process.call"],
  );
  assert.deepEqual(
    gate.exports.map((entry) => `${entry.name}:${formatWasmType(entry.type)}`),
    [
      "request:func(i64,i64,i64)->()",
      "response:func(i64,i64,i64)->()",
      "call:func(i32,i64,i64,i64,i64)->(i64)",
    ],
  );
});

test("the kernel exports exactly what its contracts name", async () => {
  // A resident plugin imports kernel exports, its memory and the two bases it
  // is relocated to excepted. A host contract's functions are kernel exports;
  // its exported globals are constants for generated headers.
  const plugin = (await readWasmInterface(kernelPluginContractPath)).imports
    .filter(entry => !["memory", "__memory_base", "__table_base"].includes(entry.name));
  const contracts = await Promise.all(hostFiles("contracts").map(({ file }) => readWasmInterface(contractArtifact(file))));
  const named = [...plugin, ...contracts.flatMap(contract => contract.exports.filter(entry => entry.type.kind === "func"))]
    .map(entry => entry.name);
  const runtime = await readWasmInterface(artifact("dolly.wasm"));
  assert.deepEqual(runtime.exports.map(entry => entry.name).sort(), [...new Set(named)].sort());
});

// The perimeter's second part is as exact as the imports: the kernel functions a module's
// JavaScript calls by name are the ones its contracts declare. The runtime's JavaScript is
// also the page's and the site's; the kernel plugin is linked by its own contract's list.
test("each module's JavaScript calls exactly the kernel functions its contracts declare", async () => {
  const runtime = await readWasmInterface(artifact("dolly.wasm"));
  const functions = new Set(runtime.exports.filter(entry => entry.type.kind === "func").map(entry => entry.name));
  const exported = new Set(runtime.exports.map(entry => entry.name));
  // A name taken from the kernel: a function it exports, or a dolly_ name it does not.
  const takenFrom = text => [...text.matchAll(/\bkernel\??\.([A-Za-z_]\w*)/g)].map(match => match[1])
    .filter(name => functions.has(name) || (!exported.has(name) && name.startsWith("dolly_")));
  const declared = {}, called = {};
  for (const { name } of hostManifests) declared[name] = new Set(), called[name] = new Set();
  for (const { name, file } of hostFiles("contracts")) {
    for (const entry of (await readWasmInterface(contractArtifact(file))).exports) {
      if (entry.type.kind === "func") declared[name].add(entry.name);
    }
  }
  const runtimeModule = hostManifests.find(({ provides }) => provides === "kernel").name;
  const owner = path => hostManifests.find(({ url }) => path.startsWith(new URL(".", url).href))?.name ?? runtimeModule;
  for (const directory of ["host", "page", "site"]) {
    const base = new URL(`../${directory}/`, import.meta.url);
    for (const path of await readdir(base, { recursive: true })) {
      if (!/\.m?js$/.test(path)) continue;
      const file = new URL(path, base);
      for (const name of takenFrom(await readFile(file, "utf8"))) called[owner(file.href)].add(name);
    }
  }
  const sorted = sets => Object.fromEntries(Object.entries(sets).map(([name, set]) => [name, [...set].sort()]));
  assert.deepEqual(sorted(called), sorted(declared));
});

test("the runtime implements the resident kernel plugin contract", async () => {
  await validateRuntime(kernelPluginContractPath, artifact("dolly.wasm"));
});

test("the runtime exposes typed bootstrap and process-supervisor boundaries", async () => {
  const runtime = await readWasmInterface(artifact("dolly.wasm"));
  const supervisor = await readWasmInterface(artifact("dolly-supervisor-0.wasm"));
  const threads = await readWasmInterface(artifact("dolly-threads-supervisor-0.wasm"));
  // Exported globals are contract constants (mailbox word layouts), not kernel exports.
  for (const required of [...supervisor.exports, ...threads.exports].filter(entry => entry.type.kind === "func")) {
    const actual = runtime.exports.find(entry => entry.name === required.name);
    assert.ok(actual, `runtime is missing ${required.name}`);
    assert.equal(sameWasmType(actual.type, required.type), true);
  }
  const bootstrap = runtime.exports.find((entry) => entry.name === "dolly_bootstrap_environment");
  const spawn = runtime.exports.find((entry) => entry.name === "dolly_process_spawn_serialized");
  const mailbox = runtime.exports.find(
    (entry) => entry.name === "dolly_display_mailbox_address",
  );

  assert.equal(formatWasmType(bootstrap.type), "func()->(i32)");
  assert.equal(formatWasmType(spawn.type), "func(i64)->(i32)");
  assert.equal(formatWasmType(mailbox.type), "func()->(i64)");
  for (const removed of [
    "dolly_bootstrap",
    "dolly_bootstrap_resume",
    "dolly_shell_run",
    "dolly_toolchain_main",
  ]) {
    assert.equal(runtime.exports.some((entry) => entry.name === removed), false);
  }
});

test("the runtime implements every host module contract its manifest names", async () => {
  const runtime = await readWasmInterface(artifact("dolly.wasm"));
  for (const { name, file } of hostFiles("contracts")) {
    const contract = await readWasmInterface(contractArtifact(file));
    const owned = hostManifests.find(manifest => manifest.name === name).imports;
    for (const required of contract.imports.filter(entry => `${entry.module}.${entry.name}` !== "env.memory")) {
      assert.ok(owned.includes(`${required.module}.${required.name}`), `${name} does not own ${required.name}`);
      const actual = runtime.imports.find(entry => entry.module === required.module && entry.name === required.name);
      assert.ok(actual && sameWasmType(actual.type, required.type), `${file}: runtime import ${required.name}`);
    }
    // Exported globals are contract constants for generated headers, not kernel exports.
    for (const required of contract.exports.filter(entry => entry.type.kind === "func")) {
      const actual = runtime.exports.find(entry => entry.name === required.name);
      assert.ok(actual && sameWasmType(actual.type, required.type), `${file}: runtime export ${required.name}`);
    }
  }
});

test("the kernel contains no general dynamic loader or dynamic JavaScript execution", async () => {
  const kernel = await readWasmInterface(artifact("dolly.wasm"));
  assert.equal(kernel.customSections.includes("dylink.0"), false);
  const plugin = await readFile(new URL("../page/kernel-plugin.mjs", import.meta.url), "utf8");
  assert.doesNotMatch(plugin, /\bfetch\s*\(|XMLHttpRequest|\b(?:eval|Function)\s*\(/);
});

test("system snapshots are sealed to their visible recipe chain", async () => {
  const { decodeSystemSnapshot } = await import("../scripts/system-snapshot-format.mjs");
  const { verifySnapshotIdentity } = await import("../scripts/snapshot-identity.mjs");
  const { DOLLY_PROCESS_ABI_DIGEST } = await import(artifact("dolly-process-abi.mjs"));
  const processContract = await readWasmInterface(processContractPath);
  const { DOLLY_IMAGE_BUILD_ID } = await import(artifact("dolly-image-build-id.mjs"));
  const { images } = await json("dolly-images.json");
  const projectDir = new URL("..", import.meta.url).pathname;
  const definitions = await discoverImageDefinitions(projectDir);
  // Demo images prove their programs in their own browser tests.
  const corePrograms = new Map([
    ["default", "/bin/slop"],
    ["amy", "/bin/amy"],
    ["cc", "/bin/cc"],
    ["clip", "/usr/bin/clip"],
    ["core", "/bin/slop"],
    ["curl", "/usr/bin/curl"],
    ["display", "/usr/lib/libdisplay.so"],
    ["dolly-docs", "/usr/share/doc/dolly/docs/slop.md"],
    ["dollyfile", "/bin/dollyfile"],
    ["ghostty-build", "/usr/bin/zig"],
    ["git", "/usr/bin/git"],
    ["git-http", "/usr/libexec/dolly/git-remote-http"],
    ["gnu-config", "/usr/share/misc/config.guess"],
    ["gzip", "/bin/gzip"],
    ["href", "/usr/bin/href"],
    ["html", "/usr/bin/html"],
    ["kernel", "/usr/lib/dolly/kernel.wasm"],
    ["less", "/usr/bin/less"],
    ["libdolly-audio", "/usr/lib/dolly/process/libdolly-audio.a"],
    ["libdolly-clipboard", "/usr/lib/dolly/process/libdolly-clipboard.a"],
    ["libdolly-display", "/usr/lib/dolly/process/libdolly-display.a"],
    ["libdolly-download", "/usr/lib/dolly/process/libdolly-download.a"],
    ["libdolly-gpu", "/usr/lib/dolly/process/libdolly-gpu.a"],
    ["libdolly-http", "/usr/lib/dolly/process/libdolly-http.a"],
    ["libdolly-input", "/usr/lib/dolly/process/libdolly-input.a"],
    ["libdolly-microphone", "/usr/lib/dolly/process/libdolly-microphone.a"],
    ["libdolly-nena", "/usr/lib/dolly/process/libdolly-nena.a"],
    ["libdolly-packages", "/usr/lib/dolly/process/libdolly-packages.a"],
    ["libdolly-threads", "/usr/include/dolly/threads.h"],
    ["libdolly-aretha", "/usr/include/dolly/aretha.h"],
    ["libdolly-touch", "/usr/lib/dolly/process/libdolly-touch.a"],
    ["libdolly-upload", "/usr/lib/dolly/process/libdolly-upload.a"],
    ["make", "/usr/bin/make"],
    ["mandoc", "/usr/bin/mandoc"],
    ["nena", "/bin/nena"],
    ["ninja", "/usr/bin/ninja"],
    ["posix", "/bin/grep"],
    ["ps", "/bin/ps"],
    ["session-recover", "/usr/bin/session-recover"],
    ["stack-wrap", "/usr/bin/stack-wrap"],
    ["system", "/bin/cc"],
    ["system-build", "/bin/slop"],
    ["system-tools", "/usr/bin/git"],
    ["transfer", "/bin/download"],
    ["tzdata", "/usr/share/zoneinfo/Europe/Paris"],
    ["vi", "/usr/bin/vi"],
    ["zig", "/usr/bin/zig"],
    ["zig-build", "/usr/bin/zig"],
    ["zlib", "/usr/lib/libz.a"],
  ]);
  assert.deepEqual([...corePrograms.keys()].sort(), definitions
    .filter(definition => !definition.filename.startsWith("demos/")).map(definition => definition.image).sort());
  for (const image of images.map(({ image }) => image)) {
    const metadata = await json(`dolly-${image}-system-snapshot.json`);
    const graph = await loadDollyfileGraph(
      projectDir,
      definitions.find((definition) => definition.image === image).filename,
    );
    const recipes = recipeRecords(graph);
    assert.equal(metadata.image, image);
    assert.equal(metadata.buildId, DOLLY_IMAGE_BUILD_ID);
    assert.equal(metadata.identityVersion, 2);
    assert.deepEqual(metadata.recipes, recipes);
    assert.deepEqual(metadata.manifest, [...metadata.manifest].sort());
    if (corePrograms.has(image)) {
      assert.ok(metadata.manifest.includes(corePrograms.get(image)), `${image}: primary program`);
    }
    assert.ok(metadata.manifest.includes("/etc/dolly/recipes.lock"));
    // An application or toolchain built on a base carries the seed its base
    // retained. A package, or an image composed from packages, keeps only what
    // it declares: the engine is in dollyfile, the toolchain in cc, the shell in core.
    const toolchain = ["/usr/libexec/dolly/process-bin/compiler", "/usr/lib/dolly/process/libc.a",
      "/usr/lib/clang/24/include/stddef.h", "/usr/lib/dolly/dolly-kernel-plugin-0.wasm"];
    const base = graph.root.role === "package" || graph.root.from === null ? undefined : definitions.find(
      definition => definition.filename === sitePath(graph.root.from.location).slice(1)).image;
    const inherited = base === undefined ? [] : (await json(`dolly-${base}-system-snapshot.json`)).manifest;
    // An application or toolchain holds the packages its recipe installs and
    // the ones those name; a package names them and holds none of their files.
    const installed = graph.root.role === "package" ? [] : (await Promise.all(graph.root.installTargets.map(async target =>
      (await json(`dolly-${target.image}-system-snapshot.json`)).manifest))).flat();
    const declared = { dollyfile: ["/bin/dollyfile"], cc: toolchain, core: ["/bin/foreground"] }[image] ?? [];
    for (const path of ["/bin/dollyfile", "/bin/foreground", ...toolchain]) {
      assert.equal(metadata.manifest.includes(path), image === "system-build" || inherited.includes(path) ||
        installed.includes(path) || declared.includes(path), `${image}: ${path}`);
    }
    assert.equal(metadata.manifest.some((path) => /\/usr\/src\/dolly\/(?:dollyfile\.c|dso-)/.test(path) ||
      /\/process-bin\/(?!compiler$|bootstrap$)/.test(path)), false, `${image} must not retain bootstrap probes`);
    for (const recipe of recipes) assert.ok(metadata.manifest.includes(recipe.retainedPath));
    const named = [...graph.root.files, ...graph.root.folders].map(({ path }) => path);
    const left = metadata.manifest.filter(path => path.startsWith("/workspace") &&
      !named.some(root => path === root || path.startsWith(`${root}/`)));
    assert.deepEqual(left, [], `${image}: only what the recipe's own FILE and FOLDER name stays in /workspace`);
    await checkSnapshot(directory, image);
    for (const path of (graph.root.entry ?? []).filter(argument => argument.startsWith("/"))) {
      assert.ok(metadata.manifest.includes(path), `${image}: ENTRY names ${path}`);
    }
    assert.deepEqual(metadata.entry, graph.root.entry);
    if (image === "default") {
      graph.exporters.set("ENV:PATH", { exported: { type: "ENV", name: "PATH", details: ["advisory-only"] } });
      const parsed = decodeSystemSnapshot(await readSnapshot(directory, image));
      const verify = value => verifySnapshotIdentity(definitions.find(item => item.image === image), graph,
        value, processContract, DOLLY_PROCESS_ABI_DIGEST);
      assert.deepEqual(verify(parsed), metadata.entry,
      "source inspection must not override the runtime's final environment");
      for (const path of ["/etc/dolly/image", "/etc/dolly/recipes.lock", "/etc/dolly/Dollyfile"]) {
        const modified = { ...parsed, files: new Map(parsed.files) };
        modified.files.set(path, Buffer.concat([Buffer.from("\uFEFF"), parsed.files.get(path)]));
        assert.throws(() => verify(modified), /snapshot/, `${path}: modified metadata must not compare equal`);
      }
    }
  }
});

// npm run image -- NAME registers NAME's closure alone, and the checks below
// then read a part of the catalog: that is no full pass.
test("dist registers every image of the catalog", async () => {
  const { images } = await json("dolly-images.json");
  const registered = new Set(images.map(({ image }) => image));
  const missing = (await discoverImageDefinitions(new URL("..", import.meta.url).pathname))
    .map(({ image }) => image).filter(image => !registered.has(image));
  assert.deepEqual(missing, [], `dist registers ${registered.size} images, ${missing.length} fewer than the catalog: ` +
    "a single-image run narrowed it, and a plain npm run image registers them all");
});

// A host rebuilds a catalog image from its recipe's rows, which the one parser wrote (abi/README.md).
test("each catalog recipe's rows are published by its digest", async () => {
  const { images } = await json("dolly-images.json");
  for (const { dollyfile, sha256 } of images) {
    assert.ok((await readFile(artifact(`rows/${sha256}.rows`), "utf8")).startsWith(`DOLLY 8 ${sha256}\0`), dollyfile);
  }
});

test("published inputs are independent exact pinned files", async () => {
  const projectDir = new URL("..", import.meta.url).pathname;
  const { images, staticSources } = await json("dolly-images.json");
  const selected = new Set(images.map(({ image }) => image));
  const definitions = (await discoverImageDefinitions(projectDir))
    .filter(({ image }) => selected.has(image));
  const sources = await inspectStaticSources(projectDir, definitions);
  assert.deepEqual(staticSources, sources);
  assert.ok(sources.every((item) =>
    ["/Dollyfile", "/modules/", "/demos/", "/include/dolly/", "/host/", "/docs/", "/abi/", "/dist/static/"].some((prefix) =>
      item.path.startsWith(prefix)) &&
    /^[0-9a-f]{64}$/.test(item.sha256) && item.byteLength > 0));
  assert.equal(sources.some((item) => item.path.endsWith(".assets")), false);
});

test("registry, routes, and source viewer derive from Dollyfiles", async () => {
  const projectDir = new URL("..", import.meta.url).pathname;
  const { images } = await json("dolly-images.json");
  const knownImages = (await discoverImageDefinitions(projectDir))
    .map(({ image, filename }) => ({ image, dollyfile: filename }));
  const selected = new Set(images.map(({ image }) => image));
  assert.ok(images.length > 0);
  assert.deepEqual(
    images.map(({ image, dollyfile }) => ({ image, dollyfile })),
    knownImages.filter(({ image }) => selected.has(image)),
  );
  for (const image of images) {
    // Images without ENTRY or display only build: no boot route.
    const bootRoute = access(new URL(`../${image.image}/index.html`, import.meta.url)).then(() => true, () => false);
    assert.equal(await bootRoute, image.entry !== null && image.hostRequirements.includes("display@0"), `${image.image}: boot route`);
    await readFile(new URL(`../${image.image}/rebuild/index.html`, import.meta.url));
    await readFile(new URL(`../view/${image.image}/index.html`, import.meta.url));
    assert.ok(image.byteLength > 0);
    assert.match(image.sha256, /^[0-9a-f]{64}$/);
  }
  // The package index names every package of the registry by its pinned recipe, then describes it.
  const index = (await readFile(new URL("../amy-index.txt", import.meta.url), "utf8")).trimEnd().split("\n").filter(Boolean);
  assert.deepEqual(index.map(row => row.split(" ").slice(0, 3).join(" ")), images.filter(({ role }) => role === "package")
    .map(({ image, dollyfile, sha256 }) => `${image} ${siteReference(dollyfile)} ${sha256}`));
  assert.ok(index.every(row => row.split(" ").length > 3), "a package without a description");
});

test("the kernel module owns its wasm64 WasmFS memory and table", async () => {
  const runtime = await readWasmInterface(artifact("dolly.wasm"));
  const memory = runtime.imports.find(
    (entry) => entry.module === "env" && entry.name === "memory",
  );
  const table = runtime.exports.find((entry) => entry.name === "__indirect_function_table");
  assert.equal(formatWasmType(memory.type), "memory64(min=1024,max=262144,shared)");
  assert.match(formatWasmType(table.type), /^table64\(min=/);
});

test("the main Wasm has an explicit, minimal browser boundary", async () => {
  const runtime = await readWasmInterface(artifact("dolly.wasm"));
  const contract = await readWasmInterface(artifact("dolly-browser-0.wasm"));
  validateBrowserImports(contract.imports, runtime.imports);
  const policy = Object.fromEntries(hostManifests.map(contract => [contract.name, contract.imports]));
  const actual = runtime.imports
    .map((entry) => `${entry.module}.${entry.name}`)
    .sort();
  const expected = Object.values(policy).flat().sort();

  assert.deepEqual(actual, expected);
  assert.deepEqual(actual.filter(name => name !== "env.memory" && !name.startsWith("env.dolly_")), [],
    "an import of the kernel that Dolly does not name");
  assert.deepEqual(policy.http, ["env.dolly_http_dispatch"]);
  assert.deepEqual(policy.download, ["env.dolly_download_dispatch"]);
  assert.deepEqual(policy.gpu, ["env.dolly_gpu_dispatch"]);
  assert.deepEqual(policy.audio, ["env.dolly_audio_dispatch"]);
  assert.deepEqual(policy.microphone, ["env.dolly_microphone_dispatch"]);
  assert.equal(
    actual.some((name) => /nodefs|opfs|fetch|socket|spawn|process|pthread|thread_/.test(name)),
    false,
  );
});

test("the outer import validator rejects name, type, count, and duplicate drift", async () => {
  const { imports } = await readWasmInterface(artifact("dolly-browser-0.wasm"));
  const wrongName = structuredClone(imports);
  wrongName[0].name = "different_memory";
  assert.throws(() => validateBrowserImports(imports, wrongName), /missing or changed type/);
  const wrongType = structuredClone(imports);
  wrongType.find(x => x.name === "dolly_http_dispatch").type.params.push("i32");
  assert.throws(() => validateBrowserImports(imports, wrongType), /missing or changed type/);
  assert.throws(() => validateBrowserImports(imports, imports.slice(1)), /count changed/);
  assert.throws(() => validateBrowserImports(imports, [...imports, imports[0]]), /duplicate/);
});
