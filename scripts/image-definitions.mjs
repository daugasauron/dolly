import { readFile, stat } from "node:fs/promises";
import { basename, resolve } from "node:path";

import { inspectDollyfile, imageFileName } from "../site/dollyfile-view.mjs";
import { validName } from "../page/image-names.mjs";
import { createDollyfileGraphLoader } from "./dollyfile-graph.mjs";
import { catalogJson, catalogRecord } from "./image-directory.mjs";
import { recipeFiles } from "./recipe-files.mjs";
import { publishedHostFiles, publishedDocument } from "./host-modules.mjs";
import { siteReference, sitePath } from "../page/static-asset.mjs";
import { sha256File } from "./sha256.mjs";
import { terminalPackage } from "../host/display/terminal.mjs";

// `filename` is the recipe's checkout path, which is also its published path.
export async function discoverImageDefinitions(projectDir) {
  const definitions = [];
  for (const filename of (await recipeFiles(projectDir)).values()) {
    const source = await readFile(resolve(projectDir, filename), "utf8");
    const parsed = inspectDollyfile(source, filename);
    if (imageFileName(basename(filename)) !== parsed.image) {
      throw new Error(`${filename}: must declare the image ${imageFileName(basename(filename))}`);
    }
    definitions.push({
      projectDir,
      image: parsed.image,
      filename,
      source,
      parsed,
    });
  }
  if (!definitions.length) throw new Error("No Dollyfile image definitions found");
  definitions.sort((left, right) => {
    if (left.image === "default") return -1;
    if (right.image === "default") return 1;
    return left.image < right.image ? -1 : left.image > right.image ? 1 : 0;
  });
  return definitions;
}

export async function selectImageDefinitions(definitions, selection = process.env.DOLLY_BUILD_IMAGES) {
  if (selection === undefined || selection.trim() === "" || selection.trim() === "all") {
    return definitions;
  }
  const requested = selection.split(",").map((name) => name.trim());
  if (!requested.every(validName) || new Set(requested).size !== requested.length) {
    throw new Error("DOLLY_BUILD_IMAGES must be a comma-separated list of unique image names");
  }
  const byName = new Map(definitions.map((definition) => [definition.image, definition]));
  const selected = requested.map((name) => byName.get(name));
  const missing = requested.filter((_, index) => selected[index] === undefined);
  if (missing.length !== 0) {
    throw new Error(`DOLLY_BUILD_IMAGES names unknown images: ${missing.join(", ")}`);
  }
  const closure = new Map();
  const loadGraph = createDollyfileGraphLoader(selected[0].projectDir);
  const byReference = new Map(definitions.map(definition => [siteReference(definition.filename), definition]));
  async function include(definition) {
    if (closure.has(definition.image)) return;
    closure.set(definition.image, definition);
    const graph = await loadGraph(definition.filename);
    for (const reference of graph.artifacts) {
      const dependency = byReference.get(reference.location);
      if (!dependency) throw new Error(`missing artifact recipe ${reference.location}`);
      await include(dependency);
    }
    // An image a person opens runs with display@0's terminal (host/display/terminal.mjs), which
    // is none of its inputs: a selection holds it beside the image.
    if (definition.parsed.entry && byName.has(terminalPackage)) await include(byName.get(terminalPackage));
  }
  for (const definition of selected) await include(definition);
  return definitions.filter(definition => closure.has(definition.image));
}

export async function inspectStaticSources(projectDir, definitions) {
  const sources = new Map();
  const loadGraph = createDollyfileGraphLoader(projectDir);
  for (const definition of definitions) {
    const graph = await loadGraph(definition.filename);
    for (const record of graph.records) {
      const path = sitePath(record.location);
      const previous = sources.get(path);
      if (previous && previous.sha256 !== record.sha256) {
        throw new Error(`${definition.filename}: conflicting recipe ${path}`);
      }
      if (!previous) {
        sources.set(path, Object.freeze({
          path,
          sha256: record.sha256,
          byteLength: Buffer.byteLength(record.source),
        }));
      }
    }
    for (const record of graph.records) for (const source of record.sources) {
      const path = sitePath(source.location);
      if (path === null) continue;
      if (!(path.startsWith("/dist/static/") || publishedHostFiles.has(path) || publishedDocument(path)) || path.includes("..")) {
        throw new Error(
          `${record.location}:${source.line}: ${source.location} is outside trusted build inputs`,
        );
      }
      const previous = sources.get(path);
      if (previous && previous.sha256 !== source.sha256) {
        throw new Error(
          `${definition.filename}:${source.line}: conflicting metadata for ${source.location}`,
        );
      }
      if (previous) continue;
      const diskPath = resolve(projectDir, path.slice(1));
      const metadata = await stat(diskPath);
      if (!metadata.isFile()) throw new Error(`${diskPath}: static source is not a file`);
      const sha256 = await sha256File(diskPath);
      if (sha256 !== source.sha256) {
        throw new Error(
          `${record.location}:${source.line}: ${source.location} has SHA256 ${sha256}, ` +
          `expected ${source.sha256}`,
        );
      }
      sources.set(path, Object.freeze({
        path,
        sha256,
        byteLength: metadata.size,
      }));
    }
  }
  return [...sources.values()].sort((left, right) =>
    left.path < right.path ? -1 : left.path > right.path ? 1 : 0);
}

export async function imageRegistryJson(projectDir, definitions, staticSources = []) {
  const loadGraph = createDollyfileGraphLoader(projectDir);
  return catalogJson(await Promise.all(definitions.map(async definition =>
    catalogRecord(definition, await loadGraph(definition.filename)))), staticSources);
}
