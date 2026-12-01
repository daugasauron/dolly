// The runtime Worker boot() starts: it restores an image of the image directory
// from its packs into a new kernel, or a saved session's whole filesystem, and
// runs its ENTRY (worker-image.mjs).
import { imageDefinition } from "./images.mjs";
import { loadImageMetadata, streamPackagedSystemSnapshot } from "./packaged-snapshot.mjs";
import { siteReference } from "./static-asset.mjs";
import { checkedMemoryRange, runImage } from "./worker-image.mjs";

await runImage(async ({ image, files: given = {}, required }, host) => {
  const definition = imageDefinition(image);
  if (!definition || !Array.isArray(required)) throw new Error("invalid Dolly image selection");
  // Fetched while the kernel compiles; a saved session restores no image.
  const loading = host.restoresFilesystem() ? null : loadImageMetadata(image);
  loading?.catch(() => {});
  // The image's modules that the page gave: all it declares, but a module
  // that switches others where the embedding left it out (browser.mjs).
  const declared = definition.hostRequirements.filter(value => required.includes(value));
  host.require(declared);
  await host.admit(declared);
  return {
    name: image,
    prepare({ files }) {
      files.write("/etc/dolly/recipe.locator", siteReference(definition.dollyfile));
    },
    async restore({ kernel, memory, files, stage }) {
      if (await host.restoreFilesystem({ kernel, memory, stage })) return { status: 0 };
      const metadata = await (loading ?? loadImageMetadata(image));
      // The kernel restores a snapshot against the list of its paths.
      files.write("/etc/dolly/image.manifest", `${metadata.manifest.join("\n")}\n`);
      stage("loading precompiled userspace snapshot...");
      const capacity = 1024 * 1024;
      const address = kernel.dolly_snapshot_restore_address(BigInt(capacity));
      const staging = () => {
        const range = checkedMemoryRange(memory, address, capacity);
        return new Uint8Array(memory.buffer, range.address, range.size);
      };
      if (kernel.dolly_bootstrap_snapshot_begin(BigInt(metadata.byteLength)) !== 0)
        throw new Error("Dolly snapshot stream initialization failed");
      let loaded = 0, reported = 0;
      await streamPackagedSystemSnapshot(metadata, bytes => {
        for (let offset = 0; offset < bytes.length; offset += capacity) {
          const chunk = bytes.subarray(offset, offset + capacity);
          staging().set(chunk);
          if (kernel.dolly_snapshot_stream_write(BigInt(chunk.length), 0) !== 0)
            throw new Error("Dolly rejected a snapshot stream record");
        }
        loaded += bytes.length;
        if (performance.now() - reported >= 1000) {
          const mib = 1024 * 1024;
          stage(`loading userspace: ${Math.min(Math.floor(loaded / mib), Math.ceil(metadata.byteLength / mib))} / ${Math.ceil(metadata.byteLength / mib)} MiB`);
          reported = performance.now();
        }
      }, () => {
        if (kernel.dolly_snapshot_stream_write(0n, 1) !== 0)
          throw new Error("Dolly rejected an incomplete snapshot part");
      });
      const status = kernel.dolly_bootstrap_snapshot_end();
      // The embedding's files (boot's `files`) lie over the image's.
      if (status === 0) for (const [path, contents] of Object.entries(given)) files.write(path, contents);
      return { status };
    },
  };
});
