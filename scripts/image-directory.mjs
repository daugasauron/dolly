import { sha256 } from "./sha256.mjs";
import { recipeRecords } from "./dollyfile-graph.mjs";
import { alphabetical } from "../site/alphabetical.mjs";
import { siteReference } from "../page/static-asset.mjs";
import { recipesDigest } from "../page/image-inputs.mjs";

// The generated files of an image directory (page/images.mjs): its catalog,
// dist/dolly-images.json, each image's metadata, dist/dolly-IMAGE-system-snapshot.json,
// its package index amy-index.txt, and the index.mjs of a directory boot() loads.
// The catalog's build, the npm packages and dolly-build (an npm user's image)
// write them here.

// An image's catalog record: its recipe, at FILENAME in the directory, and the
// recipe graph it roots, with the HTTP policy the recipe declares, which the page
// applies (page/network.mjs).
export function catalogRecord({ image, filename, source, parsed }, graph) {
  return {
    image,
    role: parsed.role,
    entry: parsed.entry,
    dollyfile: filename,
    byteLength: Buffer.byteLength(source),
    sha256: sha256(source),
    recipesSha256: recipesDigest(recipeRecords(graph)),
    artifacts: graph.artifacts,
    hostRequirements: graph.root.hostRequirements,
    ...parsed.httpPolicy && { httpPolicy: parsed.httpPolicy },
  };
}

// The catalog: its images' records and the files their recipes read by site path.
export const catalogJson = (images, staticSources = []) => `${JSON.stringify({ images, staticSources }, null, 2)}\n`;

// The catalog after a build of a few images: their records and sources (REBUILT, a catalog of its
// own) and every other record PREVIOUS (the catalog before it, if any) held with the sources those
// read, in ORDER, every image's name in the catalog's order. Tests, amy and the menu go on seeing
// the whole catalog while and after the build runs.
export function keptCatalog(previous, rebuilt, order) {
  const position = new Map(order.map((image, index) => [image, index]));
  const rebuiltNames = new Set(rebuilt.images.map(({ image }) => image));
  const kept = (previous?.images ?? []).filter(({ image }) => position.has(image) && !rebuiltNames.has(image));
  const images = [...kept, ...rebuilt.images].sort((left, right) => position.get(left.image) - position.get(right.image));
  const sources = new Map((previous?.staticSources ?? []).map(source => [source.path, source]));
  for (const source of rebuilt.staticSources) sources.set(source.path, source);
  const staticSources = [...sources.values()].sort((left, right) =>
    left.path < right.path ? -1 : left.path > right.path ? 1 : 0);
  return { images, staticSources };
}

// An image's metadata before it is packed: the snapshot SNAPSHOT (its bytes,
// decoded as PARSED, with the ENTRY it was checked for), built from GRAPH on
// INPUTS by the runtime whose identities are BUILD.
export function snapshotMetadata(image, graph, inputs, snapshot, parsed, entry, build) {
  return {
    image,
    buildId: build.imageBuildId,
    runtimeBuildId: build.buildId,
    formatVersion: 2,
    identityVersion: 2,
    inputs,
    recipes: recipeRecords(graph),
    hostRequirements: graph.root.hostRequirements,
    entry,
    manifest: parsed.manifest,
    byteLength: snapshot.length,
    sha256: sha256(snapshot),
  };
}

export const metadataJson = metadata => `${JSON.stringify(metadata, null, 2)}\n`;

// An image directory's index.mjs, for boot(): the directory, IMAGE, and the
// manifests of the host modules it declares at PATHS, relative to the directory,
// but one that switches others (nena), which the embedding adds itself.
export const indexSource = (image, paths) => `// The ${image} image for boot(): its directory, and the manifests of the host modules it
// declares, from the packages that hold them. A module that enables others (nena) is
// not among them: add its manifest to let the session enable modules (docs/embedding.md).
export const images = new URL("./", import.meta.url).href;
export const image = ${JSON.stringify(image)};
export const modules = ${JSON.stringify(paths)}
  .map(path => new URL(path, import.meta.url).href);
`;

// The package index people and amy read: "NAME RECIPE SHA256 DESCRIPTION" per
// package, the INSTALL row's operands and the description the menu shows, of
// PACKAGES ({ image, dollyfile, sha256 } records) described by DESCRIPTIONS.
// amy prints a description in a terminal: a README's Markdown link becomes its text.
export const plainText = description => description.replaceAll("`", "").replace(/\[([^\]]*)\]\([^)]*\)/g, "$1");
export const amyIndex = (packages, descriptions) => [...packages]
  .sort((left, right) => alphabetical(left.image, right.image))
  .map(({ image, dollyfile, sha256 }) => `${image} ${siteReference(dollyfile)} ${sha256} ${plainText(descriptions.get(image))}\n`)
  .join("");

// The packages an image of CATALOG holds, by name: those its build installs
// (its record's install rows, which name theirs too) and, but in a package, its base's.
export function heldPackages(catalog, image) {
  const record = catalog.find(candidate => candidate.image === image);
  return [...new Set(record.artifacts.flatMap(({ operation, image: name }) => operation === "install" ? [name]
    : operation === "from" && record.role !== "package" ? heldPackages(catalog, name) : []))];
}

// The descriptions of an amy-index.txt's packages, by name.
export const indexDescriptions = text => new Map(text.split("\n").filter(Boolean)
  .map(line => /^(\S+) \S+ \S+ (.*)$/.exec(line).slice(1)));
