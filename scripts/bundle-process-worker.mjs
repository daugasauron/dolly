#!/usr/bin/env node
import { build } from "esbuild";
import { randomUUID } from "node:crypto";
import { rename, writeFile } from "node:fs/promises";
import { resolve } from "node:path";
import { hostManifests } from "../host/manifests.mjs";

// dist/dolly-process-worker.mjs, and beside it dist/dolly-process-NAME.mjs for
// each module whose manifest names a processWorker: code that only the Worker
// of an executable recording the module imports.
export async function bundleProcessWorker(projectDir = resolve(import.meta.dirname, "..")) {
  const once = randomUUID(); // two boxes may give their servers one process number
  const modules = hostManifests.filter(manifest => manifest.processWorker);
  for (const [name, entry] of [["worker", "page/process-worker.mjs"],
    ...modules.map(manifest => [manifest.name, `host/${manifest.name}/${manifest.processWorker}`])]) {
    const outfile = resolve(projectDir, `dist/dolly-process-${name}.mjs`);
    const result = await build({
      entryPoints: [entry], absWorkingDir: projectDir, outfile, write: false,
      bundle: true, platform: "browser", format: "esm", target: "es2022", metafile: true,
    });
    if (Object.values(result.metafile.outputs).some(output => output.imports.length)) {
      throw new Error(`${entry}: a process Worker bundle must have no external imports`);
    }
    const inherited = name === "worker" && Object.keys(result.metafile.inputs)
      .find(input => modules.some(manifest => input.startsWith(`host/${manifest.name}/`)));
    if (inherited) throw new Error(`every process Worker would load ${inherited}`);
    // Concurrent image builds serve this file while another server starts.
    await writeFile(`${outfile}.${once}.tmp`, result.outputFiles[0].contents);
    await rename(`${outfile}.${once}.tmp`, outfile);
  }
  // dist/dolly-runtime-worker.mjs: the runtime Worker's code in one file, fetched at once, not an
  // import level a round trip. The providers it imports by their manifests stay files of their own,
  // and so do the build's generated modules (the image build ID among them), which a later step of
  // the build writes: from dist/ their ../dist/ paths name the same files as from page/.
  const runtime = resolve(projectDir, "dist/dolly-runtime-worker.mjs");
  const bundled = await build({
    entryPoints: ["page/runtime-worker.mjs"], absWorkingDir: projectDir, write: false, external: ["../dist/*"],
    // esnext keeps the JSON imports' attributes, which es2022 has not.
    bundle: true, platform: "browser", format: "esm", target: "esnext",
  });
  await writeFile(`${runtime}.${once}.tmp`, bundled.outputFiles[0].contents);
  await rename(`${runtime}.${once}.tmp`, runtime);
}

if (process.argv[1] === import.meta.filename) await bundleProcessWorker();
