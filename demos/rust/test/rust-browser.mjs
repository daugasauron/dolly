// rustc, Cargo and a Tokio HTTP client in the rust-tools image. In Firefox:
// images are built with rustc and Cargo in Chrome.
// Usage: [DOLLY_BROWSER=chromium] node demos/rust/test/rust-browser.mjs (Tokio needs the Codex sources:
// python3 demos/codex/prepare-codex-sources.py)
import { execFileSync } from "node:child_process";
import { demoTest } from "../../browser.mjs";
import { composed } from "../../../test/browser.mjs";
import { createCargoGitRepository, createCargoRegistry, runCargo, runCargoTest } from "./fixtures/cargo.mjs";
import { rustToolSources, runRustTools } from "./fixtures/rust-tools.mjs";
import { createTokioFixture } from "./fixtures/tokio.mjs";

execFileSync("python3", ["demos/rust/test/fixtures/prepare-tokio.py"], { cwd: new URL("../../..", import.meta.url), stdio: "inherit" });
const tokio = createTokioFixture(), registry = createCargoRegistry(), repository = createCargoGitRepository();
await demoTest("rust", { image: "rust-tools", timeout: 900_000, browser: process.env.DOLLY_BROWSER ?? "firefox", server: { fixtures: rustToolSources,
  handle: async (request, response, path, headers) => {
    const url = new URL(request.url, "http://fixture");
    return registry.handle(request, response, url, headers) || await tokio.handle(request, response, url) ||
      repository.handle(request, response, url);
  } } },
async ({ server, open }) => {
  // rust-tools holds no curl, which fetches the fixtures.
  const { submit, waitText } = await open({ ...await composed([], ["curl"], { base: "rust-tools" }), policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] },
    { origin: server.origin, pathPrefix: "/fixture/cargo-git/", methods: ["POST"] },
    ...["/tokio/stream", "/tokio/slow"].map(path => ({ origin: server.origin, path, methods: ["GET"] })),
  ] } });
  await runRustTools(submit, server.origin);
  await runCargo(submit, server.origin, registry);
  await runCargoTest(submit);
  await tokio.run(submit, server.origin, run => waitText(new RegExp(`TOKIO-HTTP-FIRST-${run}`)));
});
