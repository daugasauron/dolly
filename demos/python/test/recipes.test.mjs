import assert from "node:assert/strict";
import { readdir } from "node:fs/promises";
import { resolve } from "node:path";
import test from "node:test";
import { createDollyfileGraphLoader } from "../../../scripts/dollyfile-graph.mjs";

const projectDir = resolve(import.meta.dirname, "../../..");
const loadProjectGraph = createDollyfileGraphLoader(projectDir);
const requirements = (recipe, type) =>
  recipe.requirements.filter(item => item.type === type).map(({ name }) => name);

test("the python package builds CPython and pip with their licenses and exports, and installs libffi", async () => {
  const graph = await loadProjectGraph("demos/python/Dollyfile-python");
  const recipe = graph.root;
  assert.equal(recipe.role, "package");
  for (const path of ["/usr/share/licenses/cpython/LICENSE", "/etc/pip.conf"]) {
    assert.ok(recipe.files.some(file => file.path === path), path);
  }
  assert.ok(recipe.artifacts.some(({ operation, location }) => operation === "install" && location.endsWith("/Dollyfile-libffi")));
  assert.ok(recipe.exports.some(({ type, name, details }) =>
    type === "ENV" && name === "PYTHONDONTWRITEBYTECODE" && details[0] === "1"));
  assert.equal(recipe.slops.some(({ command }) => command[0] === "python" && command.includes("-B")), false);
  for (const tool of ["ar", "cc", "c++", "make"]) assert.ok(requirements(recipe, "TOOL").includes(tool), tool);
  for (const header of ["libc", "ffi", "ffitarget", "runtime", "zlib", "curl"]) {
    assert.ok(requirements(recipe, "HEADER").includes(header), header);
  }
  for (const key of ["TOOL:python", "TOOL:pip", "HEADER:python", "FOLDER:python-stdlib"]) {
    assert.ok(graph.exporters.has(key), key);
  }
  assert.deepEqual(recipe.hostRequirements, ["dso@0", "http@0", "runtime@0", "sockets@0", "threads@0"]);
});

test("each package of the demo holds its own build, none copies another image's files, and python-data installs the data libraries", async () => {
  for (const file of (await readdir(resolve(projectDir, "demos/python"))).filter(name => name.startsWith("Dollyfile-"))) {
    const recipe = (await loadProjectGraph(`demos/python/${file}`)).root;
    if (recipe.role === "package") assert.deepEqual(recipe.artifacts.filter(({ operation }) => operation === "copy"), [], file);
  }
  const packages = ["numpy", "python-dateutil", "pandas", "matplotlib", "seaborn"];
  const data = (await loadProjectGraph("demos/python/Dollyfile-python-data")).root;
  assert.equal(data.artifacts.filter(({ operation }) => operation === "copy").length, 0);
  const installed = new Set();
  const closure = async location => {
    for (const { location: next } of (await loadProjectGraph(location.replace(/^\//, ""))).root.installs) {
      if (!installed.has(next)) { installed.add(next); await closure(next); }
    }
  };
  await closure("/demos/python/Dollyfile-python-data");
  for (const name of packages) assert.ok(installed.has(`/demos/python/Dollyfile-${name}`), name);
});
