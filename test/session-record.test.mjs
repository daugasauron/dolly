import assert from "node:assert/strict";
import test from "node:test";
import { DOLLY_SESSION_FORMAT_VERSION, customSessionIdentity, sessionCompatible, validateSessionRecord, validSessionName } from "../host/snapshot/session-store.mjs";

// A record comes from a file someone else may have written (/sessions/ imports one).
const custom = { source: "FROM scratch\n", artifact: { buildId: "b", recipeSha256: "a".repeat(64), sha256: "b".repeat(64), byteLength: 1, inputs: [] } };
const record = { name: "work.1", formatVersion: DOLLY_SESSION_FORMAT_VERSION, buildId: "build", image: "default", imageIdentity: "default:x",
  updatedAt: 1, bytes: new Blob(["x"]), encoding: "gzip" };

test("a save's record is taken only whole and of its own shape", () => {
  validateSessionRecord(record);
  for (const change of [{ name: ".." }, { name: "a/b" }, { name: "" }, { name: "x".repeat(65) }, { formatVersion: DOLLY_SESSION_FORMAT_VERSION + 1 },
    { buildId: 1 }, { buildId: "x".repeat(129) }, { image: "../x" }, { image: 1 }, { imageIdentity: 1 }, { imageIdentity: "x".repeat(257) },
    { updatedAt: 0.5 }, { updatedAt: "1" }, { bytes: new Uint8Array(1) }, { bytes: new Blob() }, { encoding: "identity" }, { customImage: custom }]) {
    assert.throws(() => validateSessionRecord({ ...record, ...change }), TypeError, JSON.stringify(change));
  }
  assert.throws(() => validateSessionRecord(null), TypeError);
  assert.equal(validSessionName("a".repeat(64)), true);
});

test("a custom save names the image it carries, and policies a tab can inherit", () => {
  const imageIdentity = customSessionIdentity(custom), saved = { ...record, image: "custom", customImage: custom, imageIdentity };
  validateSessionRecord(saved);
  assert.throws(() => validateSessionRecord({ ...saved, imageIdentity: "custom:other" }), /identity/);
  assert.equal(sessionCompatible(saved, [], "build"), true);
  assert.equal(sessionCompatible(saved, [], "another"), false);
  assert.equal(sessionCompatible({ ...saved, imageIdentity: "custom:other" }, [], "build"), false);
  for (const artifact of [{ buildId: "" }, { buildId: "x".repeat(129) }, { recipeSha256: "A".repeat(64) }, { sha256: "b" }, { byteLength: 0 }, { byteLength: 2 ** 53 }]) {
    assert.throws(() => customSessionIdentity({ ...custom, artifact: { ...custom.artifact, ...artifact } }), TypeError, JSON.stringify(artifact));
  }
  for (const policies of [{}, [], Array(17).fill({}), ["x".repeat(65536)]]) assert.throws(() => customSessionIdentity({ ...custom, policies }), TypeError);
  assert.throws(() => customSessionIdentity({ ...custom, source: undefined }), TypeError);
});
