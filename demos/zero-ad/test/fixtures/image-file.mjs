// The engine's data for headless games, which zero-ad-data built inside Dolly, as a fixture file.
import { mkdir, rename, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { readSnapshot } from "../../../../scripts/image-snapshot.mjs";
import { decodeSystemSnapshot, resolveSnapshotFile } from "../../../../scripts/system-snapshot-format.mjs";

const root = new URL("../../../../", import.meta.url);
// Returns the fixture's path relative to the checkout.
export async function headlessData() {
  const snapshot = decodeSystemSnapshot(await readSnapshot(fileURLToPath(new URL("dist", root)), "zero-ad-data"));
  const output = "build/0ad/zero-ad-headless-data.tar", partial = new URL(`${output}.${process.pid}`, root);
  await mkdir(new URL("build/0ad/", root), { recursive: true });
  await writeFile(partial, resolveSnapshotFile(snapshot, "/usr/share/zero-ad/headless-data.tar"));
  await rename(partial, new URL(output, root));
  return output;
}
