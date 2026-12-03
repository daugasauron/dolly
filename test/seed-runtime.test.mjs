import assert from "node:assert/strict";
import test from "node:test";
import { DOLLY_SNAPSHOT_RECORD_DIRECTORY as DIRECTORY, DOLLY_SNAPSHOT_RECORD_FILE as FILE } from "../host/runtime/abi.mjs";
import { encodeSnapshotRecords } from "../page/snapshot-records.mjs";
import { encodeSeedRuntime, seedRuntimeFiles } from "../site/seed-runtime.mjs";

const seed = `sha256:${"1".repeat(64)}`, engine = new Uint8Array([0, 97, 115, 109]), libc = new Uint8Array([33, 60]);

test("the seed's built C runtime gives its files to a build of that seed alone", () => {
  const files = new Map([["/bin/dollyfile", engine], ["/usr/lib/dolly/process/libc.a", libc]]);
  const bytes = encodeSeedRuntime(files, seed);
  assert.deepEqual(seedRuntimeFiles(bytes, seed), files);
  assert.equal(seedRuntimeFiles(bytes, `sha256:${"2".repeat(64)}`), null);
});

test("the seed's built C runtime holds the engine and files of the process SDK, nothing else", () => {
  const file = data => ({ kind: FILE, data }), key = file(new TextEncoder().encode(seed));
  for (const records of [
    { "/bin/dollyfile": file(engine), "/etc/dolly/recipe.locator": file(libc) },
    { "/usr/lib/dolly/process/libc.a": file(libc) },
    { "/bin/dollyfile": file(engine), "/usr/lib/dolly/process/lib": { kind: DIRECTORY, data: new Uint8Array() } },
  ]) {
    const bytes = encodeSnapshotRecords(new Map(Object.entries({ "/etc/dolly/seed-runtime": key, ...records })));
    assert.throws(() => seedRuntimeFiles(bytes, seed), JSON.stringify(Object.keys(records)));
  }
});
