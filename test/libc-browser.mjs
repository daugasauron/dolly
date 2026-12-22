import { browserTest, runSteps } from "./browser.mjs";
import libc from "./cases/libc.json" with { type: "json" };

// The libc's cases (test/cases/libc.json), compiled by the image's cc.
await browserTest("libc", { image: "system", browsers: ["chromium"] }, async ({ open }) => {
  const { submit } = await open();
  await runSteps(submit, libc);
});
