import assert from "node:assert/strict";
import { sha256 as digest } from "../scripts/sha256.mjs";
import { mkdtemp, mkdir, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import test from "node:test";
import { loadDollyfileGraph, recipeRecords } from "../scripts/dollyfile-graph.mjs";
import { discoverImageDefinitions, selectImageDefinitions } from "../scripts/image-definitions.mjs";
import { renderDollyfilePage } from "../scripts/render-dollyfile-view.mjs";
import { updateRecipePins } from "../scripts/update-recipe-pins.mjs";
import { lintDollyfiles } from "../scripts/lint-dollyfiles.mjs";
import { recipeFiles } from "../scripts/recipe-files.mjs";
import { PUBLIC_ORIGIN, siteReference } from "../page/static-asset.mjs";

const project = resolve(import.meta.dirname, "..");

test("every catalog recipe graph lints", () => lintDollyfiles(project));

test("lint names the runtime line a recipe lacks", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-lint-runtime-"));
  try {
    await writeFile(resolve(directory, "Dollyfile"), "DOLLY 8\nAPPLICATION default\nREQUIRES HOST display@0\nENTRY /bin/slop\n");
    await assert.rejects(lintDollyfiles(directory), /add REQUIRES HOST runtime@0/);
  } finally { await rm(directory, { recursive: true, force: true }); }
});

test("lint refuses a recipe that names the public site by URL", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-lint-reference-"));
  try {
    const hosts = "REQUIRES HOST runtime@0\nREQUIRES HOST display@0\n", pin = "0".repeat(64);
    const lint = async row => {
      await writeFile(resolve(directory, "Dollyfile"), `DOLLY 8\nAPPLICATION default\n${hosts}${row}\nENTRY /bin/slop\n`);
      return lintDollyfiles(directory);
    };
    await assert.rejects(lint(`SOURCE ${PUBLIC_ORIGIN}/dist/static/a.tar ${pin} /tmp/a.tar`),
      new RegExp(`Dollyfile:5: .* write ${siteReference("dist/static/a.tar")}$`));
    await assert.rejects(lint(`FROM ${PUBLIC_ORIGIN}${siteReference("Dollyfile-base")} ${pin}`), /Dollyfile:5: invalid FROM/);
  } finally { await rm(directory, { recursive: true, force: true }); }
});

test("lint refuses an ENTRY program that no recipe of the image declares", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-lint-entry-"));
  try {
    const hosts = "REQUIRES HOST runtime@0\nREQUIRES HOST display@0\n";
    const core = "DOLLY 8\nPACKAGE core\nREQUIRES HOST runtime@0\nEXPORTS TOOL slop\nEXPORTS TOOL foreground\n";
    const install = `INSTALL ${siteReference("Dollyfile-core")} ${digest(core)}\n`;
    const base = `DOLLY 8\nTOOLCHAIN base\n${hosts}${install}FILE /etc/dolly/init.slop\n    true\nFOLDER /usr/share/base\n`;
    const from = `FROM ${siteReference("Dollyfile-base")} ${digest(base)}\n`;
    // A package keeps nothing of the base it is built in.
    const pkg = `DOLLY 8\nPACKAGE pkg\n${hosts}${from}EXPORTS TOOL rg\n`;
    for (const [name, text] of [["-core", core], ["-base", base], ["-pkg", pkg]]) {
      await writeFile(resolve(directory, `Dollyfile${name}`), text);
    }
    // Lint also wants each image described, in the checkout's README.
    await mkdir(resolve(directory, "demos"));
    await writeFile(resolve(directory, "README.md"), ["default", "core", "base", "pkg"].map(name => `- \`${name}\`: a fixture\n`).join(""));
    // A toolchain people open: an application has no FROM.
    const lint = async (rows, role = "TOOLCHAIN") => {
      await writeFile(resolve(directory, "Dollyfile"), `DOLLY 8\n${role} default\n${hosts}${rows}`);
      return lintDollyfiles(directory);
    };
    await assert.rejects(lint(`${from}ENTRY /bin/foreground -i /bin/slop /etc/dolly/init.slop\n`, "APPLICATION"), /APPLICATION has no FROM/);
    const game = "SLOP cc /tmp/game.c -o /usr/bin/game\n";
    for (const rows of [
      `${from}ENTRY /bin/foreground -i /bin/slop /etc/dolly/init.slop\n`,
      `${from}${game}EXPORTS TOOL game\nENTRY /bin/foreground -i /usr/bin/game --level 2\n`,
      `${from}${game}FILE /usr/bin/game\nENTRY /usr/bin/game\n`,
      `${from}ENTRY /usr/share/base/start\n`,
      `${install}INSTALL ${siteReference("Dollyfile-pkg")} ${digest(pkg)}\nENTRY /bin/foreground /usr/bin/rg\n`,
      // Only the build knows which arguments name files.
      `${from}ENTRY /bin/slop /usr/share/unknown /workspace/notes\n`,
    ]) await lint(rows);
    await assert.rejects(lint(`${from}${game}ENTRY /bin/foreground -i /usr/bin/game\n`),
      /Dollyfile: ENTRY program \/usr\/bin\/game .*add EXPORTS TOOL game or FILE \/usr\/bin\/game$/);
    await assert.rejects(lint(`${from}${game}ENTRY /usr/bin/game\n`), /add EXPORTS TOOL game/);
    await assert.rejects(lint(`INSTALL ${siteReference("Dollyfile-pkg")} ${digest(pkg)}\nENTRY /bin/foreground /usr/bin/rg\n`),
      /ENTRY program \/bin\/foreground /);
    await assert.rejects(lint(`${from}ENTRY /bin/foreground -i /tmp/game\n`), /\/tmp\/game is in scratch/);
    await assert.rejects(lint(`${from}ENTRY /bin/foreground -i game\n`), /absolute path of a program/);
    await assert.rejects(lint(`${from}ENTRY /bin/foreground -i\n`), /absolute path of a program/);
    // An image has one description, in the README beside its recipe: a second
    // row for it, or none, fails; a row in another README is not its own.
    const valid = `${from}ENTRY /bin/foreground -i /bin/slop /etc/dolly/init.slop\n`;
    const described = names => writeFile(resolve(directory, "README.md"), names.map(name => `- \`${name}\`: a fixture\n`).join(""));
    await mkdir(resolve(directory, "demos/other"));
    await writeFile(resolve(directory, "demos/other/README.md"), "- `pkg`: something else of that name\n");
    await lint(valid);
    await described(["default", "core", "base", "pkg", "pkg"]);
    await assert.rejects(lint(valid));
    await described(["default", "core", "base"]);
    await assert.rejects(lint(valid));
  } finally { await rm(directory, { recursive: true, force: true }); }
});

test("lint refuses an image a person opens with the file exchange's modules and no upload or download", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-lint-exchange-"));
  try {
    const exchange = "REQUIRES HOST upload@0\nREQUIRES HOST download@0\n";
    const core = "DOLLY 8\nPACKAGE core\nREQUIRES HOST runtime@0\nEXPORTS TOOL slop\nEXPORTS TOOL foreground\n";
    // A package that declares the modules opens nowhere: transfer itself.
    const transfer = `DOLLY 8\nPACKAGE transfer\nREQUIRES HOST runtime@0\n${exchange}EXPORTS TOOL upload\nEXPORTS TOOL download\n`;
    await writeFile(resolve(directory, "Dollyfile-core"), core);
    await writeFile(resolve(directory, "Dollyfile-transfer"), transfer);
    await mkdir(resolve(directory, "demos"));
    await writeFile(resolve(directory, "README.md"), ["default", "core", "transfer"].map(name => `- \`${name}\`: a fixture\n`).join(""));
    const lint = async rows => {
      await writeFile(resolve(directory, "Dollyfile"), `DOLLY 8\nAPPLICATION default\nREQUIRES HOST runtime@0\nREQUIRES HOST display@0\n${exchange}` +
        `INSTALL ${siteReference("Dollyfile-core")} ${digest(core)}\n${rows}ENTRY /bin/foreground -i /bin/slop\n`);
      return lintDollyfiles(directory);
    };
    await assert.rejects(lint(""), /declares upload@0 and download@0 and has no upload or download command: INSTALL \/Dollyfile-transfer$/);
    await lint(`INSTALL ${siteReference("Dollyfile-transfer")} ${digest(transfer)}\n`);
  } finally { await rm(directory, { recursive: true, force: true }); }
});

test("pin updates write the digests into operands only, not matching paths or comments", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-pin-operands-"));
  try {
    const old = "0".repeat(64), payload = "new source bytes\n";
    const base = "DOLLY 8\nTOOLCHAIN base\nENTRY /bin/slop\n";
    const child = "DOLLY 8\nPACKAGE child\nSLOP true\n";
    await mkdir(resolve(directory, "dist/static"), { recursive: true });
    await writeFile(resolve(directory, "dist/static", old), payload);
    await writeFile(resolve(directory, "Dollyfile-base"), base);
    await writeFile(resolve(directory, "Dollyfile-child"), child);
    const recipe = (sourcePin, basePin, childPin) => `DOLLY 8
APPLICATION default
FROM /Dollyfile-base '${basePin}' # /Dollyfile-base ${old}
SOURCE /dist/static/${old} \\ # ${old}
  "${sourcePin}" \\
  /tmp/${old} # ${old}
SOURCE https://example.invalid/source ${old} /tmp/upstream
COPY /Dollyfile-base ${basePin} /usr/share/${old} /usr/share/${old}
INSTALL /Dollyfile-child \\ # ${old}
  ${childPin}
FILE /usr/share/note
    FROM /Dollyfile-base ${old}
ENTRY /bin/slop
`;
    await writeFile(resolve(directory, "Dollyfile"), recipe(old, old, old));
    await updateRecipePins(directory, "all");
    const expected = recipe(digest(payload), digest(base), digest(child));
    assert.equal(await readFile(resolve(directory, "Dollyfile"), "utf8"), expected);
    await updateRecipePins(directory, "all");
    assert.equal(await readFile(resolve(directory, "Dollyfile"), "utf8"), expected, "second update is byte-identical");
    await loadDollyfileGraph(directory);
    await writeFile(resolve(directory, "Dollyfile"), expected.replace(
      `COPY ${siteReference("Dollyfile-base")} ${digest(base)} `, `COPY ${siteReference("Dollyfile-base")} ${old} `));
    await assert.rejects(loadDollyfileGraph(directory), /stale recipe pin/);
  } finally { await rm(directory, { recursive: true, force: true }); }
});

test("images separate reusable toolchains and packages from applications", async () => {
  const core = {
    "system-build": [], zlib: ["system-build"], curl: ["system-build"], gzip: ["system-build", "zlib"],
    "zig-build": ["system-build"], "ghostty-build": ["zig-build", "libdolly-display", "libdolly-input"], display: ["ghostty-build"],
    vi: ["system-build", "gzip"], git: ["system-build", "zlib", "vi"], "git-http": ["system-build", "zlib", "curl"],
    "system-tools": ["system-build", "zlib", "gzip", "vi", "git", "display"],
    system: ["system-tools", "session-recover", "tzdata", "core", "make", "cc", "posix", "ninja",
      "libdolly-display", "libdolly-input", "libdolly-threads"],
    default: ["tzdata", "core", "posix", "display", "dollyfile", "amy", "nena", "transfer", "ps"],
  };
  const files = await recipeFiles(project);
  const definitions = await discoverImageDefinitions(project);
  for (const definition of definitions) {
    const graph = await loadDollyfileGraph(project, definition.filename);
    const dependencies = [...new Set(graph.artifacts.map(artifact => artifact.image))];
    const records = recipeRecords(graph);
    if (core[definition.image]) {
      assert.deepEqual(dependencies, core[definition.image], definition.image);
      assert.deepEqual(records.filter(record => files.get(record.locator).startsWith("demos/")), [],
        `core image ${definition.image} uses demo recipes`);
    }
    assert.equal(graph.exporters.has("TOOL:zig"), ["zig-build", "ghostty-build", "zig", "zig-llvm"].includes(definition.image));
    // A package carries its builder's chain as provenance, nothing of its files.
    if (!graph.root.hostRequirements.includes("display@0") && definition.parsed.role !== "package") {
      assert.equal(graph.exporters.has("ENV:DOLLY_DISPLAY_LIBRARY"), false, definition.image);
      assert.equal(records.some(record => record.name === "ghostty-build"), false, definition.image);
    }
    assert.equal(records.at(-1).name, definition.image);
    assert.equal(new Set(records.map(record => record.locator)).size, records.length);
    const page = renderDollyfilePage(graph.root, graph);
    // The page links the rows of the recipe; a build also reads what those packages install.
    for (const { target } of graph.root.artifactTargets) {
      assert.ok(page.includes(`/view/${target.image}/"`), `${definition.image} must link its ${target.image} dependency`);
    }
    for (const dependency of dependencies) assert.ok(records.some(record => record.name === dependency));
  }
  assert.deepEqual((await selectImageDefinitions(definitions, "all")).map(item => item.image),
    definitions.map(item => item.image));
  // The site publishes the packages default's start-up text suggests and those the desktop's amy
  // offers as tiles: amy is the installer, whether or not an image of the site carries them.
  const suggested = [...(await readFile(resolve(project, "Dollyfile"), "utf8")).matchAll(/amy install ((?:[a-z0-9.+-]+ ?)+)/g)]
    .flatMap(([, names]) => names.trim().split(" "))
    .concat([...(await readFile(resolve(project, "demos/desktop/Dollyfile-amy-categories"), "utf8")).matchAll(/^ {4}([a-z0-9.+-]+) \| /gm)]
      .map(([, name]) => name));
  const published = await selectImageDefinitions(definitions,
    (await readFile(resolve(project, "config/domain-pages-images.txt"), "utf8")).trim().split("\n").join(","));
  assert.deepEqual(suggested.filter(name => !published.some(item => item.image === name)), []);
});

test("demo recipes are published at their checkout paths and names stay unique", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-demo-recipes-"));
  try {
    await mkdir(resolve(directory, "demos/example"), { recursive: true });
    const extra = "DOLLY 8\nPACKAGE extra\nEXPORTS ENV EXTRA 1\n";
    const base = "DOLLY 8\nAPPLICATION default\nENTRY /bin/slop\n";
    await writeFile(resolve(directory, "Dollyfile"), base);
    await writeFile(resolve(directory, "demos/example/Dollyfile-extra"), extra);
    await writeFile(resolve(directory, "demos/example/Dollyfile-example"),
      `DOLLY 8\nAPPLICATION example\nFROM ${siteReference("Dollyfile")} ${digest(base)}\nINSTALL ${siteReference("demos/example/Dollyfile-extra")} ${digest(extra)}\nENTRY /bin/slop\n`);
    assert.deepEqual((await discoverImageDefinitions(directory)).map(({ filename }) => filename),
      ["Dollyfile", "demos/example/Dollyfile-example", "demos/example/Dollyfile-extra"]);
    const graph = await loadDollyfileGraph(directory, "demos/example/Dollyfile-example");
    assert.deepEqual(recipeRecords(graph).map(record => record.locator),
      [siteReference("Dollyfile"), siteReference("demos/example/Dollyfile-extra"), siteReference("demos/example/Dollyfile-example")]);
    assert.deepEqual(graph.exporters.get("ENV:EXTRA").exported.details, ["1"]);
    await writeFile(resolve(directory, "Dollyfile-extra"), extra);
    await assert.rejects(recipeFiles(directory), /Dollyfile-extra is already/);
  } finally { await rm(directory, { recursive: true, force: true }); }
});

test("roles decide what FROM, INSTALL, USE and COPY import; host requirements are never inherited", async () => {
  const directory = await mkdtemp(resolve(tmpdir(), "dolly-roles-"));
  try {
    const base = "DOLLY 8\nTOOLCHAIN base\nREQUIRES HOST display@0\nEXPORTS ENV DOLLY_DISPLAY_LIBRARY /usr/lib/libdisplay.so\nEXPORTS TOOL cc\nENTRY /bin/slop\n";
    const pkg = `DOLLY 8\nPACKAGE pkg\nREQUIRES HOST threads@0\nFROM ${siteReference("Dollyfile-base")} ${digest(base)}\nEXPORTS TOOL rg\nEXPORTS ENV RG 1\n`;
    // addon's own declaration precedes the install and still wins.
    const addon = `DOLLY 8\nPACKAGE addon\nREQUIRES HOST threads@0\nEXPORTS TOOL rg\nINSTALL ${siteReference("Dollyfile-pkg")} ${digest(pkg)}\n`;
    // user builds with addon and pkg and names neither; its threads@0 are the build's.
    const user = `DOLLY 8\nPACKAGE user\nUSE ${siteReference("Dollyfile-addon")} ${digest(addon)}\nREQUIRES TOOL rg\nEXPORTS TOOL own\n`;
    const files = {
      "Dollyfile-base": base, "Dollyfile-pkg": pkg, "Dollyfile-addon": addon, "Dollyfile-user": user,
      "Dollyfile-on-user": `DOLLY 8\nAPPLICATION on-user\nINSTALL ${siteReference("Dollyfile-user")} ${digest(user)}\nENTRY /bin/slop\n`,
      "Dollyfile": `DOLLY 8\nAPPLICATION default\nREQUIRES HOST display@0\nREQUIRES HOST threads@0\nFROM ${siteReference("Dollyfile-base")} ${digest(base)}\nINSTALL ${siteReference("Dollyfile-addon")} ${digest(addon)}\nENTRY /bin/slop\n`,
      "Dollyfile-copier": `DOLLY 8\nTOOLCHAIN copier\nCOPY ${siteReference("Dollyfile-pkg")} ${digest(pkg)} /usr/bin/rg /usr/bin/rg\n`,
      "Dollyfile-on-pkg": `DOLLY 8\nAPPLICATION on-pkg\nFROM ${siteReference("Dollyfile-pkg")} ${digest(pkg)}\nENTRY /bin/slop\n`,
      "Dollyfile-installs-base": `DOLLY 8\nAPPLICATION installs-base\nINSTALL ${siteReference("Dollyfile-base")} ${digest(base)}\nENTRY /bin/slop\n`,
      "Dollyfile-undeclared": `DOLLY 8\nAPPLICATION undeclared\nREQUIRES HOST display@0\nFROM ${siteReference("Dollyfile-base")} ${digest(base)}\nINSTALL ${siteReference("Dollyfile-pkg")} ${digest(pkg)}\nENTRY /bin/slop\n`,
      "Dollyfile-silent": `DOLLY 8\nAPPLICATION silent\nFROM ${siteReference("Dollyfile-base")} ${digest(base)}\nENTRY /bin/slop\n`,
    };
    for (const [path, text] of Object.entries(files)) await writeFile(resolve(directory, path), text);
    const packageGraph = await loadDollyfileGraph(directory, "Dollyfile-pkg");
    assert.deepEqual([...packageGraph.exporters.keys()], ["TOOL:rg", "ENV:RG"], "a package keeps nothing of its base");
    const graph = await loadDollyfileGraph(directory);
    assert.deepEqual([...graph.exporters.keys()].sort(), ["ENV:DOLLY_DISPLAY_LIBRARY", "ENV:RG", "TOOL:cc", "TOOL:rg"]);
    assert.equal(graph.exporters.get("TOOL:rg").module.name, "addon");
    assert.deepEqual(graph.root.hostRequirements, ["display@0", "threads@0"]);
    // A build of default reads pkg too: addon names it and does not hold it.
    assert.deepEqual(graph.artifacts.map(({ operation, image }) => `${operation} ${image}`), ["from base", "install pkg", "install addon"]);
    assert.deepEqual([...(await loadDollyfileGraph(directory, "Dollyfile-addon")).exporters.keys()], ["TOOL:rg"]);
    const copier = await loadDollyfileGraph(directory, "Dollyfile-copier");
    assert.deepEqual([...copier.exporters.keys()], []);
    assert.deepEqual(copier.root.hostRequirements, []);
    // The base's display@0 is not inherited: silent declares nothing.
    assert.deepEqual((await loadDollyfileGraph(directory, "Dollyfile-silent")).root.hostRequirements, []);
    const used = await loadDollyfileGraph(directory, "Dollyfile-user");
    assert.deepEqual([...used.exporters.keys()], ["TOOL:own"]);
    assert.equal(used.root.imports.get("TOOL:rg").module.name, "addon");
    assert.deepEqual(used.artifacts.map(({ operation, image }) => `${operation} ${image}`), ["install pkg", "use addon"]);
    assert.deepEqual([used.root.installs, used.root.installTargets, used.root.hostRequirements], [[], [], []]);
    assert.deepEqual(recipeRecords(used).map(record => record.name), ["base", "pkg", "addon", "user"]);
    const onUser = await loadDollyfileGraph(directory, "Dollyfile-on-user");
    assert.deepEqual(onUser.artifacts.map(({ operation, image }) => `${operation} ${image}`), ["install user"]);
    assert.deepEqual([...onUser.exporters.keys()], ["TOOL:own"]);
    await assert.rejects(loadDollyfileGraph(directory, "Dollyfile-on-pkg"), /pkg is a package/);
    await assert.rejects(loadDollyfileGraph(directory, "Dollyfile-installs-base"), /base is a toolchain/);
    await assert.rejects(loadDollyfileGraph(directory, "Dollyfile-undeclared"), /pkg needs REQUIRES HOST threads@0/);
  } finally { await rm(directory, { recursive: true, force: true }); }
});
