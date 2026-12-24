// The kernel's table has 56 places (page/process-supervisor.mjs processPlaces). A spawn waits for one, the last are kept
// for the processes that let others end, and only a table where nothing can move any more refuses, with EAGAIN.
import assert from "node:assert/strict";
import { browserTest, putFixture } from "./browser.mjs";

await browserTest("process places", { image: "system", timeout: 600_000 }, async ({ open }) => {
  const { page, submit, text } = await open();
  page.setDefaultTimeout(120_000);
  const run = async command => assert.equal(await submit(command), 0, `${command}\n${await text()}`);
  await putFixture(submit, "/tmp/process-places.c", "test/fixtures/process-places.c");
  await run("cd /tmp && cc process-places.c -o places");
  // Jobs of three processes each, 32 at once.
  await run("./places tree 32");
  // Children that stand still leave no place to come.
  await run("./places full 0");
  await run("./places tree 2");

  // ninja's default on 16 processors, 18 jobs of a shell, cc and its compiler: refused at once before.
  await run(`i=0; while [ $i -lt 60 ]; do echo "int f$i;" > f$i.c; i=$((i+1)); done
    { echo 'rule cc'; echo '  command = cc -c $in -o $out'; for f in f*.c; do echo "build \${f%.c}.o: cc $f"; done; } > build.ninja`.replaceAll("\n    ", "; "));
  await run("ninja -j18 > log 2>&1; built=$?; cat log | tail -3; test $built = 0 && ! grep retrying log");
  // Killed with jobs that wait for places, it leaves none of them.
  await run("rm -f *.o .ninja_log; ninja -j32 > log 2>&1 & until ls *.o > /dev/null 2>&1; do :; done; kill $!; wait $!; test $? != 0");
  await run("while grep -qE ' (ninja|cc|/bin/sh -c cc) ' /proc/processes; do sleep 0.1; done; ./places tree 32");
});
