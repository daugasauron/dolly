import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";

test("packaging the domain's site stops at a video that is missing or another, and downloads none", () => {
  const checkout = mkdtempSync(join(tmpdir(), "dolly-package-pages-")), agents = join(checkout, "sites/slopshare.dev/agents");
  cpSync(new URL("../scripts", import.meta.url), join(checkout, "scripts"), { recursive: true });
  mkdirSync(agents, { recursive: true });
  writeFileSync(join(agents, "videos.sha256"), `${createHash("sha256").update("a video").digest("hex")}  a.mp4\n`);
  mkdirSync(join(checkout, "bin"));
  // What packaging would reach: the network, and its first step once the videos are there.
  for (const program of ["curl", "node"]) execFileSync("sh", ["-c", `printf '#!/bin/sh\\ntouch "%s"\\nexit 9\\n' "$1" > "$2"; chmod +x "$2"`,
    "sh", join(checkout, `${program}-ran`), join(checkout, "bin", program)]);
  const ran = program => existsSync(join(checkout, `${program}-ran`));
  const run = () => spawnSync("bash", [join(checkout, "scripts/package-pages.sh"), join(checkout, "releases"), "slopshare.dev"],
    { encoding: "utf8", env: { ...process.env, PATH: `${join(checkout, "bin")}:${process.env.PATH}` } });
  const stops = () => {
    const { status, stderr } = run();
    assert.equal(status, 1);
    assert.ok(stderr.includes(join(agents, "videos")), stderr);
    assert.ok(!ran("curl") && !ran("node"));
  };
  stops();
  mkdirSync(join(agents, "videos"));
  stops();
  writeFileSync(join(agents, "videos/a.mp4"), "another");
  stops();
  writeFileSync(join(agents, "videos/a.mp4"), "a video");
  run();
  assert.ok(ran("node") && !ran("curl"));
});
