// The guide says of packages that there are what the recipes bear out. Usage: node --test demos/enya/guide.test.mjs
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { discoverImageDefinitions, selectImageDefinitions } from "../../scripts/image-definitions.mjs";
import { packages, rows, withInstalled } from "./guide.mjs";

// Words a use may begin a command with that no package needs to bring.
const always = new Set([..."echo printf cat cd ls head".split(" "), ...packages.get("core").tools, ...packages.get("posix").tools]);

test("a row for each package, once", () => {
  assert.equal(new Set(rows.map(({ name }) => name)).size, rows.length);
  for (const { name } of rows) assert.ok(packages.has(name) || name === "terminal", `${name}: no recipe`);
});

test("each row is whole", () => {
  for (const { name, group, about, megabytes, use } of rows) {
    assert.match(group, /^(app|(tool|language|library): \S.*)$/, name);
    assert.ok(about.length > 2 && about.length <= 70, `${name}: ${about}`);
    if (group !== "app") assert.match(megabytes, /^\d+$/, name);
    assert.match(use, /^(|\$ \S.*|(#include <\S+>( |;))+ (cc a\.c|c\+\+ a\.cc)( -\S+)+)$/, name);
  }
});

test("every command of a use comes with the package", () => {
  for (const { name, use } of rows.filter(row => row.use.startsWith("$ "))) {
    const tools = new Set([...withInstalled(name)].flatMap(other => packages.get(other)?.tools ?? []));
    const commands = use.slice(2).replaceAll(/'[^']*'|"[^"]*"/g, "''").split(/[;|]/).map(part => part.trim().split(" ")[0]);
    for (const command of commands) assert.ok(tools.has(command) || always.has(command) || command === "./a", `${name}: ${command}`);
  }
});

// A package with a command or a library of its own that people may want and no row: write one, or name it here with those only others need.
const inner = new Set(`
  adwaita-icon-theme-legacy agents-repo amy amy-categories amy-gui amy-guide anykey babel-build bell-abbey boost-headers cbindgen cher-apps cher-build cher-session cimgui
  contourpy core cppy creature-church cycler desktop-file-utils desktop-wallpaper display dmenu dolly-docs dolly-window dollyfile dominoes-build draw-me-build draw-me-model enet enya et-xmlfile every-byte-build every-byte-tape
  fullscreen-bar ghostty-gtk glib glslang gmqcc gn gnu-config godot gorge-build gpu-window gravity-build gtk-runtime gtk4-check
  gtksourceview4 hedger icewm icu imgui-sdl2 imgui-x11 janis-install jumping-jack-build kernel kiwisolver ladybird-js ladybird-whitney landing-home lantern-build
  lean lean-meta lean-std libadwaita libdolly-aretha libdolly-audio libdolly-clipboard libdolly-display libdolly-download libdolly-gpu libdolly-http
  libdolly-input libdolly-microphone libdolly-nena libdolly-packages libdolly-threads libdolly-touch libdolly-upload libepoxy libevent libffi libhandy
  libmd libogg librsvg2.40 libsodium libterminfo libvorbis libxfont2 libxft libxkbcommon libxkbfile llama-cpp llvm22
  markupsafe max mesa meson-python minizip-ng mojo-terminal nena noto-sans-jp openal opencolorio openexr openjph opentelemetry-cpp packaging parakeet
  pi pi-pane pixman play posix premake protox pybind11 pyparsing pyproject-metadata pystring python-dateutil python-tzdata qt-check rise-build
  rise-git rise-projects rise-seen robin-map sdl2-x11 session-recover setuptools setuptools-scm shakira-apps shakira-build shakira-film shared-mime-info sleepers-models snow-globe-build
  spidermonkey spirv-wgsl stack-wrap sweep-build tina transcribe trash twm tzdata urw-base35-fonts vendor-crates versioneer voice wasm-sse whitney-fonts
  workspace-session world-build x11-clipboard x11-libs x11-locale x11-window xcb-util xclock xdotool xeyes xkbcomp xkeyboard-config xonotic-data
  xonotic-engine xonotic-shaders xorg-server xterm zenity zero-ad-data zero-ad-engine zsh`.trim().split(/\s+/));
test("a package without a row is one that others need", () => {
  const known = new Set(rows.map(({ name }) => name));
  assert.deepEqual([...packages.keys()].filter(name => !known.has(name) && !inner.has(name)), []);
  assert.deepEqual([...inner].filter(name => known.has(name) || !packages.has(name)), []);
});

// What cher and the guide offer, the site has: its images (config/domain-pages-images.txt) and what those bring.
test("nothing is offered that this version lacks", async () => {
  const root = fileURLToPath(new URL("../../", import.meta.url)), read = path => readFileSync(new URL(path, import.meta.url), "utf8");
  const published = new Set((await selectImageDefinitions(await discoverImageDefinitions(root),
    read("../../config/domain-pages-images.txt").trim().split("\n").join(","))).map(({ image }) => image));
  const apps = [...read("../cher/Dollyfile-cher-apps").matchAll(/^    [a-z0-9.+-]+\|([^|]+)\|[\d/]+\|/gm)].flatMap(([, installs]) => installs.split(" "));
  assert.ok(apps.length > 30);
  const offered = new Set([...apps, ...rows.map(({ name }) => name)]);
  assert.deepEqual([...offered].filter(name => name !== "-" && name !== "terminal" && !published.has(name)), []);
});
