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

// A build has stalled when it has printed nothing for WINDOW seconds and its processes used less
// than a tenth of one core's time over them: it waits for something that will not come, such as
// an answer at its terminal (zsh's compinit, round 16), and is ended with its last lines.
// SAMPLES are { at, cpu } in seconds, oldest first; QUIET is the seconds since its last output.
export function stalled(samples, quiet, window = 20 * 60) {
  if (quiet < window || samples.length < 2) return false;
  const last = samples.at(-1), first = samples.findLast(sample => last.at - sample.at >= window);
  return first !== undefined && last.cpu - first.cpu < window / 10;
}
