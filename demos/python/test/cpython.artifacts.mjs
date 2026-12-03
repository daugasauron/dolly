import assert from "node:assert/strict";
import test from "node:test";
import catalog from "../../../dist/dolly-images.json" with { type: "json" };

test("images retain neither CPython's test suite nor build-time bytecode", async () => {
  for (const { image } of catalog.images) {
    const { default: { manifest } } = await import(
      new URL(`../../../dist/dolly-${image}-system-snapshot.json`, import.meta.url), { with: { type: "json" } });
    assert.equal(manifest.some(path => path.startsWith("/usr/lib/python3.14/") &&
      (path.startsWith("/usr/lib/python3.14/test/") || /\/__pycache__(?:\/|$)|\.pyc$/.test(path))), false, image);
  }
});
