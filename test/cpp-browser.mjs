import { browserTest, runSteps } from "./browser.mjs";
import cpp from "./cases/cpp.json" with { type: "json" };

// The C and C++ toolchain's cases (test/cases/cpp.json).
await browserTest("cpp", { image: "system", server: { fixtures: cpp.fixtures }, browsers: ["chromium"] }, async ({ open }) => {
  const { submit } = await open();
  await runSteps(submit, cpp);
});
