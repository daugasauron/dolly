// Builds IMAGES in their order (the caller's), each once those DEPENDENCIES(image) names are
// built: at most JOBS at a time, each on a builder number of its own (0 to JOBS - 1), and only
// while the memory PEAK(image) says each running build takes, its own added, fits in MEMORY. A
// build that runs alone always starts. BUILD(image, builder) builds one; a failure skips only the
// images that depend on it. Resolves to the images that failed or were skipped.
export async function buildInOrder(images, { dependencies, build, jobs, memory, peak }) {
  const waiting = [...images], running = new Set(), idle = [...Array(jobs).keys()], done = new Set(), failed = [];
  let used = 0;
  while (waiting.length || running.size) {
    for (const image of [...waiting]) {
      const needed = dependencies(image);
      const blocked = needed.find(dependency => failed.includes(dependency));
      if (!blocked && (!idle.length || !needed.every(dependency => done.has(dependency)) ||
          (running.size && used + peak(image) > memory))) continue;
      waiting.splice(waiting.indexOf(image), 1);
      if (blocked) {
        console.log(`dolly: skipped ${image}: ${blocked} failed`);
        failed.push(image);
        continue;
      }
      const builder = idle.shift();
      used += peak(image);
      const task = build(image, builder).then(() => done.add(image), error => {
        console.error(`dolly: ${image} failed: ${error.message}`);
        failed.push(image);
      }).finally(() => { running.delete(task); idle.push(builder); used -= peak(image); });
      running.add(task);
    }
    if (running.size) await Promise.race(running);
    else if (waiting.length) throw new Error(`dependencies of ${waiting.join(", ")} did not finish`);
  }
  return failed;
}
