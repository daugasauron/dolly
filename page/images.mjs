// The images a page runs and where their files are. An image directory holds
// dist/dolly-images.json (its catalog), each image's metadata and packs under
// dist/, and the recipes and sources at their site paths. The site is one such
// directory; an embedding names its own (boot's `images`). The page and the
// Worker each load it once, before anything reads it, with the origin's
// credentials; packages@0 reads another directory with the fetch its Worker
// gives (host/packages/worker.mjs). An image's route carries the catalog records
// its session reads (`records`, scripts/generate-routes.mjs): the image's, and the
// terminal's where it declares display@0 (host/display/terminal.mjs). They are
// all its page and runtime Worker read: DOLLY_IMAGES is then those records, and
// what reads more of the catalog (a build) loads it. A catalog whose `packs` names another
// place, relative to its directory, has its packs there (packBase; scripts/dolly-build.mjs).
export let DOLLY_IMAGES = [], DOLLY_STATIC_SOURCES = [], imageBase, packBase, directoryFetch;
export async function loadImages(base, fetchRequest, records) {
  imageBase = new URL(base);
  directoryFetch = fetchRequest;
  let packs;
  ({ images: DOLLY_IMAGES, staticSources: DOLLY_STATIC_SOURCES, packs = "dist/packs/" } = records ? { images: records, staticSources: [] }
    : await directoryJSON("dist/dolly-images.json"));
  packBase = new URL(packs, imageBase);
}

// The JSON file at PATH of the image directory.
export async function directoryJSON(path) {
  const url = new URL(path, imageBase);
  if (!directoryFetch) return (await import(url.href, { with: { type: "json" } })).default;
  const response = await directoryFetch(url);
  if (!response.ok) throw new Error(`${url} returned HTTP ${response.status}`);
  return response.json();
}

// The catalog's record of an image, by name; undefined for one it lacks.
export const imageDefinition = name => DOLLY_IMAGES.find(definition => definition.image === name);
