// musl's libc-test in its image: every program's status, as libc-test prints
// it, equals expected.txt beside this directory. A libc change that fixes or
// breaks a test shows here as the lines that differ; update the list with it.
// Usage: [DOLLY_BROWSER=firefox] node demos/libc-test/test/libc-test-browser.mjs
import { readFileSync } from "node:fs";
import { browsers } from "../../browsers.mjs";
import { demoTest, writeCommand } from "../../browser.mjs";

const expected = readFileSync(new URL("../expected.txt", import.meta.url), "utf8");
for (const browser of browsers) {
  await demoTest("libc-test", { image: "libc-test", timeout: 900_000, browser }, async ({ open }) => {
    const { run } = await open();
    await run(writeCommand("/tmp/expected.txt", expected));
    await run("libc-test > /tmp/got.txt; diff /tmp/expected.txt /tmp/got.txt");
  });
}
