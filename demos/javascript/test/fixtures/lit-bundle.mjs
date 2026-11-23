// Lit's bundle as Chromium's build makes it (//third_party/lit/v3_0:build_bundle):
// the release's Rollup, whose parser is a WebAssembly module, with Lit's own
// rollup.config.mjs, on what the release's TypeScript compiles lit.ts to.
// Sources are Chromium's pinned archive (demos/chromium/source-pins.sh).
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

const projectDir = resolve(import.meta.dirname, "../../../..");
const modules = "third_party/node/node_modules", lit = "third_party/lit/v3_0", generated = `gen/${lit}`;
const packages = ["@rollup", "lit", "lit-html", "lit-element", "@lit"];

// Rollup's arguments in bundle_js.py, run in the build directory (out/).
export const rollup = `../${modules}/@rollup/wasm-node/dist/bin/rollup ${generated}/lit.js --format esm --dir ${generated}/bundled ` +
  `--entryFileNames '[name].rollup.js' --sourcemap --sourcemapExcludeSources --importAttributesKey with --config ../${lit}/rollup.config.mjs`;
export const bundled = ["lit.rollup.js", "lit.rollup.js.map"].map(name => `${generated}/bundled/${name}`);

// Makes the build's tree under DIRECTORY, compiles and bundles it with Node,
// and returns the tree as an archive (without the bundle), the bundle's files
// and Rollup's seconds.
export function bundleWithNode(directory) {
  const source = execFileSync("bash", ["demos/chromium/prepare-component.sh", "lit", "", "package.json", lit, "tools/typescript/tsconfig_base.json",
    ...[...packages, "typescript", "@types/trusted-types"].map(name => `${modules}/${name}`)], { cwd: projectDir, encoding: "utf8" }).trim();
  cpSync(source, directory, { recursive: true });
  const out = `${directory}/out`, toSource = "../../../../..";
  mkdirSync(`${out}/${generated}`, { recursive: true });
  // //tools/typescript:copy_package_json: the tree's package.json makes its modules ES modules.
  cpSync(`${directory}/package.json`, `${out}/package.json`);
  // The project ts_library.py writes for build_ts, from the target's lists in BUILD.gn.
  const target = readFileSync(`${directory}/${lit}/BUILD.gn`, "utf8");
  const definitions = [...new Set([...target.matchAll(/"\$\{node_modules\}\/([^"]+\.d\.ts)",/g)].map(match => match[1]))];
  const mappings = [...target.matchAll(/"([^"|]+)\|" \+\s*rebase_path\(\s*"\$\{node_modules\}\/([^"]+)"/g)];
  writeFileSync(`${out}/${generated}/tsconfig_build_ts.json`, JSON.stringify({
    extends: `${toSource}/${lit}/tsconfig_base.json`,
    compilerOptions: { rootDir: `${toSource}/${lit}`, outDir: ".", composite: true, declaration: true, tsBuildInfoFile: "tsconfig_build_ts.tsbuildinfo",
      paths: Object.fromEntries(mappings.map(([, from, to]) => [from, [`./${toSource}/${modules}/${to}`]])) },
    files: [...["cr_lit_element.ts", "deduping_mixin.ts", "lit.ts"].map(name => `${toSource}/${lit}/${name}`),
      ...definitions.map(name => `${toSource}/${modules}/${name}`)],
  }));
  execFileSync(process.execPath, [`../${modules}/typescript/bin/tsc`, "--project", `${generated}/tsconfig_build_ts.json`], { cwd: out, stdio: "inherit" });
  const tree = `${directory}/lit.tar`;
  execFileSync("tar", ["-cf", tree, "-C", directory, "package.json", "out", lit, ...packages.map(name => `${modules}/${name}`)]);
  const started = performance.now();
  execFileSync("sh", ["-c", `${process.execPath} ${rollup}`], { cwd: out, stdio: "ignore" });
  return { tree, files: bundled.map(path => `${out}/${path}`), seconds: (performance.now() - started) / 1000 };
}
