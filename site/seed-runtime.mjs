// What a seed's bootstrap (programs/bootstrap.c) adds to the seed, built once a seed
// (scripts/build-seed-runtime.mjs) and laid over it by a root build (build-worker.mjs):
// dist/dolly-seed-runtime.data, a snapshot (abi/dolly-image-0.wat) of FILE records, the
// engine and the C runtime, and a key, the image build ID of the seed it was built from.
import { decodeSnapshotRecords, encodeSnapshotRecords } from "../page/snapshot-records.mjs";
import { DOLLY_SNAPSHOT_RECORD_FILE as FILE } from "../host/runtime/abi.mjs";

const KEY = "/etc/dolly/seed-runtime", ENGINE = "/bin/dollyfile", PROCESS_SDK = "/usr/lib/dolly/process/";
const encoder = new TextEncoder(), decoder = new TextDecoder();

// FILES (path -> bytes) as the artifact of the seed BUILDID names.
export function encodeSeedRuntime(files, buildId) {
  return encodeSnapshotRecords(new Map([[KEY, { kind: FILE, data: encoder.encode(buildId) }],
    ...[...files].map(([path, data]) => [path, { kind: FILE, data }])]));
}

// The artifact BYTES' files (path -> bytes), or null when it is another seed's than BUILDID's.
// Throws for one of this seed that holds anything but the engine and files under the process SDK.
export function seedRuntimeFiles(bytes, buildId) {
  const records = decodeSnapshotRecords(bytes), key = records.get(KEY);
  if (key?.kind !== FILE || decoder.decode(key.data) !== buildId) return null;
  records.delete(KEY);
  const files = new Map();
  for (const [path, { kind, data }] of records) {
    if (kind !== FILE || (path !== ENGINE && !path.startsWith(PROCESS_SDK))) throw new Error(`the seed's C runtime holds ${path}`);
    files.set(path, data);
  }
  if (!files.has(ENGINE)) throw new Error(`the seed's C runtime has no ${ENGINE}`);
  return files;
}
