import assert from "node:assert/strict";
import test from "node:test";
import { buildInOrder, stalled } from "../scripts/image-schedule.mjs";

// Builds IMAGES (name -> { needs, peak, fails }) with buildInOrder, each taking a few turns of the
// event loop; what ran beside what, in the order builds started, and what failed.
async function replay(images, jobs, memory) {
  const running = new Map(), started = [], builders = new Set();
  const failed = await buildInOrder(Object.keys(images), {
    dependencies: image => images[image].needs ?? [], jobs, memory, peak: image => images[image].peak ?? 1,
    async build(image, builder) {
      assert.ok(!builders.has(builder), `builder ${builder} is busy`);
      builders.add(builder);
      for (const need of images[image].needs ?? []) assert.ok(started.some(entry => entry.image === need) && !running.has(need));
      started.push({ image, beside: [...running.keys()] });
      running.set(image, builder);
      for (let turn = 0; turn < 3; turn++) await new Promise(resolve => setImmediate(resolve));
      running.delete(image);
      builders.delete(builder);
      if (images[image].fails) throw new Error("failed");
    },
  });
  return { started, failed };
}

test("image builds wait for their dependencies and run at most `jobs` at a time", async () => {
  const { started, failed } = await replay({ a: {}, b: {}, c: {}, d: { needs: ["a", "b"] } }, 2, 100);
  assert.deepEqual(failed, []);
  assert.ok(started.every(({ beside }) => beside.length < 2));
  assert.deepEqual(started.map(({ image }) => image).sort(), ["a", "b", "c", "d"]);
});

test("image builds run side by side only while their last peaks fit in the memory", async () => {
  const { started } = await replay({ big: { peak: 6 }, large: { peak: 6 }, small: { peak: 1 }, huge: { peak: 20 } }, 4, 10);
  const beside = image => started.find(entry => entry.image === image).beside;
  assert.ok(!beside("large").includes("big") && !beside("big").includes("large"));
  assert.ok(beside("small").length > 0);
  // Larger than the memory, a build still runs, alone.
  assert.deepEqual(beside("huge"), []);
});

test("a failed image build skips only the images that depend on it", async () => {
  const { started, failed } = await replay({ a: { fails: true }, b: {}, c: { needs: ["a"] }, d: { needs: ["c"] }, e: { needs: ["b"] } }, 2, 100);
  assert.deepEqual(failed.sort(), ["a", "c", "d"]);
  assert.deepEqual(started.map(({ image }) => image).sort(), ["a", "b", "e"]);
});

test("a build that prints nothing and uses almost no CPU for the window has stalled", () => {
  const samples = (seconds, cpuPerSecond) => Array.from({ length: seconds / 5 + 1 }, (_, index) =>
    ({ at: index * 5, cpu: index * 5 * cpuPerSecond }));
  assert.equal(stalled(samples(1500, 0.02), 1500), true, "an idle browser waiting at a question");
  assert.equal(stalled(samples(1500, 1), 1500), false, "a quiet link using a core");
  assert.equal(stalled(samples(1500, 0.02), 600), false, "printed ten minutes ago");
  assert.equal(stalled(samples(600, 0.02), 1500), false, "not yet sampled for the window");
});
