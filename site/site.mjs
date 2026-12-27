// The site's routes, on boot()'s run (browser.mjs): an image rebuilt from its
// recipe (mode "rebuild"), the custom images the site builds ("custom"), and a
// saved session (`loadSession`), which snapshot@0 selects. Building happens
// here and in the site's runtime Worker (build-worker.mjs), never in a page
// that only runs images: their code is imported by the routes that build or
// run a custom image, and by build@0's panel (imageBuilder).
import { hostManifests, switching } from "../host/manifests.mjs";
import { run } from "../page/browser.mjs";
import { imageBase, imageDefinition, loadImages } from "../page/images.mjs";

// The modules a route's page has (the registry loads those alone): an image of
// the directory run from its packs has its own and what they depend on; a route
// that builds, one that learns its image later (a custom image, a saved
// session) and an image that enables modules itself (a module that `switches`) have every module
// this repository builds. The route's page may name fewer (named, its data-modules).
async function pageModules({ image, mode, loadSession, images, records, named }) {
  await loadImages(images, undefined, records);
  const declared = imageDefinition(image)?.hostRequirements;
  const own = mode === "snapshot" && !loadSession && declared && !declared.some(value => switching.includes(value))
    ? new Set(declared) : null;
  for (const value of own ?? []) {
    for (const dependency of hostManifests.find(({ name, version }) => `${name}@${version}` === value)?.dependencies ?? []) own.add(dependency);
  }
  return hostManifests.filter(({ name, version }) => (!own || own.has(`${name}@${version}`)) && (!named || named.includes(`${name}@${version}`)))
    .map(({ url }) => url);
}

// The site's image builder, which the page gives build@0 (host/README.md): a
// Dollyfile's parse, the build of its custom image with every module the site
// builds, which resolves to the image's descriptor in the image cache, and the
// tab that opens a completed one. A build resolves its rows against the whole catalog, which an
// image's route does not load to start the image.
async function imageBuilder() {
  const [{ buildImage }, { prepareImageArtifacts }, { loadImageArtifactDescriptor }, { inspectDollyfile }, { openCustomImage }] =
    await Promise.all([import("./image-builder.mjs"), import("./image-build.mjs"), import("./image-artifact.mjs"),
      import("./dollyfile-view.mjs"), import("./custom-image.mjs"), loadImages(imageBase.href)]);
  const modules = hostManifests.map(({ url }) => url);
  async function build(source, network, report, signal) {
    const artifacts = await prepareImageArtifacts("custom", source,
      (image, artifacts) => buildImage(image, artifacts, network, report, { modules, signal }),
      text => report(text + "\n"), signal);
    signal.throwIfAborted();
    const artifact = await buildImage("custom", artifacts, network, report, { modules, signal, customSource: source });
    signal.throwIfAborted();
    const descriptor = await loadImageArtifactDescriptor(artifact.recipeSha256, artifact.inputs);
    if (!descriptor || descriptor.sha256 !== artifact.sha256) {
      throw new Error("Image built, but could not be saved for opening. Free browser storage and rebuild.");
    }
    return descriptor;
  }
  return { inspect: inspectDollyfile, build, open: openCustomImage };
}

export async function bootRoute(mount, { image: route, mode = "snapshot", loadSession = false, named, files = {}, ...options }) {
  // A directory that does not load names every module; run() then says why it failed.
  const modules = await pageModules({ image: route, mode, loadSession, images: options.images, records: options.records, named })
    .catch(() => hostManifests.map(({ url }) => url));
  return run(mount, { ...options, modules, imageBuilder }, async registry => {
    if (!["snapshot", "rebuild"].includes(mode) || typeof loadSession !== "boolean") {
      throw new Error("invalid Dolly boot options");
    }
    // A module may select what boots: a saved session names its image, its
    // module and the custom image record it was saved from.
    const selected = await registry.selectBoot({ image: route, mode, loadSession });
    const image = selected?.image ?? route;
    if (!(imageDefinition(image) || image === "custom")) {
      throw new Error("invalid Dolly boot options");
    }
    // The custom image this tab runs: its Dollyfile and, in snapshot mode, the
    // completed artifact and what the tab inherits from the page that built it.
    const customImages = image === "custom" ? await import("./custom-image.mjs") : undefined;
    const custom = image === "custom" ? selected?.custom ?? customImages.storedCustomImage() : undefined;
    if (image === "custom" && !custom) {
      throw new Error("No uploaded Dollyfile is available in this tab. Return to the Dolly menu.");
    }
    const source = custom?.source;
    const rebuild = mode === "rebuild";
    const recipe = source === undefined ? imageDefinition(image) : (await import("./dollyfile-view.mjs")).inspectDollyfile(source);
    const runnable = recipe.entry !== null;
    if (!runnable && !rebuild) throw new Error(`${image} has no ENTRY; it only builds`);
    // An image declares its modules itself; nothing is inherited from what it is built from.
    const required = [...recipe.hostRequirements, ...selected ? [selected.module] : []];
    // The image this tab restores: a completed custom image, or the one its rebuild built.
    let artifact;
    return {
      image,
      label: selected?.label ?? (rebuild ? "REBUILD FROM SOURCE" : "PRECOMPILED SYSTEM"),
      // An image runs with the modules it declares: a rebuild builds it beforehand
      // in a build host of its own (image-builder.mjs). One without ENTRY never runs.
      required: runnable ? required : [],
      enabled: runnable ? required : registry.buildHostFor(required),
      configuration: selected?.configuration,
      // A rebuild keeps the policies its tab inherited; a recipe typed into /custom/ in a fresh tab has none.
      inherited: rebuild && custom?.policies === undefined ? undefined : custom,
      declared: recipe.httpPolicy,
      worker: rebuild || image === "custom" ? new URL("./build-worker.mjs", import.meta.url) : undefined,
      async start(host, report, network) {
        if (rebuild) {
          // The site's builds have every module it builds, whatever the page enables.
          const site = hostManifests.map(({ url }) => url);
          const [{ buildImage }, { prepareImageArtifacts }] = await Promise.all([import("./image-builder.mjs"), import("./image-build.mjs")]);
          const build = (name, inputs, customSource) => buildImage(name, inputs, network.builder(), report, { modules: site, customSource });
          artifact = await build(image, await prepareImageArtifacts(image, source, build, text => report(`${text}\n`)), source);
          if (!runnable) {
            // An image without ENTRY has no program to run: keep the complete log and report the result.
            report(`\nBUILT ${source === undefined ? image : recipe.image} · ${(artifact.byteLength / 1024 / 1024).toFixed(1)} MiB · sha256 ${artifact.sha256}\n`);
            return null;
          }
        }
        // A saved session is the whole filesystem: its custom image is not loaded.
        else if (image === "custom" && !selected) artifact = await customImages.loadCustomImage(source, custom.artifact);
        return {
          message: { mode: "snapshot", files: selected ? {} : files, ...source === undefined ? {} : { customSource: source },
            ...artifact === undefined ? {} : { artifact } },
          transfers: [],
        };
      },
      // A save of a custom image carries its recipe and what the tab inherited.
      async running(host, network) {
        const identity = artifact && { buildId: artifact.buildId, recipeSha256: artifact.recipeSha256, sha256: artifact.sha256,
          byteLength: artifact.byteLength, inputs: artifact.inputs };
        const page = { get builtImage() { return rebuild ? identity : null; } };
        if (image !== "custom") return { page };
        return { page, context: { custom: { source, artifact: identity ?? custom.artifact, ...network.inherited() } } };
      },
    };
  });
}
