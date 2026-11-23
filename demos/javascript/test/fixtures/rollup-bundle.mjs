// Rollup at its pin (@rollup/wasm-node, whose parser is a WebAssembly module)
// bundling fixtures/rollup/, under Node and then under Janis.
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";

const projectDir = resolve(import.meta.dirname, "../../../..");
const program = "node_modules/@rollup/wasm-node";

// Run in the tree's directory.
export const rollup = `${program}/dist/bin/rollup main.js --format esm --dir bundled --sourcemap --config rollup.config.mjs`;
export const bundled = ["bundled/main.js", "bundled/main.js.map"];

// Makes the tree under DIRECTORY and bundles it with Node: the tree as an
// archive (without the bundle), the bundle's files and Rollup's seconds.
export function bundleWithNode(directory) {
  const archive = execFileSync("bash", ["demos/javascript/fetch-rollup.sh"], { cwd: projectDir, encoding: "utf8" }).trim();
  cpSync(`${import.meta.dirname}/rollup`, directory, { recursive: true });
  mkdirSync(`${directory}/${program}`, { recursive: true });
  execFileSync("tar", ["-xzf", archive, "-C", `${directory}/${program}`, "--strip-components=1"]);
  const tree = `${directory}.tar`;
  execFileSync("tar", ["-cf", tree, "-C", directory, "."]);
  const started = performance.now();
  execFileSync("sh", ["-c", `${process.execPath} ${rollup}`], { cwd: directory, stdio: "ignore" });
  return { tree, files: bundled.map(path => `${directory}/${path}`), seconds: (performance.now() - started) / 1000 };
}
