// The tmux package, in Chrome and Firefox: installed into default, and into an
// image built on default.
// Usage: [DOLLY_BROWSER=firefox] node demos/tmux/test/tmux-browser.mjs
import { browsers } from "../../browsers.mjs";
import { demoTest, shellPrompt } from "../../browser.mjs";
import { siteReference } from "../../../page/static-asset.mjs";

for (const browser of browsers) {
  const { default: catalog } = await import("../../../dist/dolly-images.json", { with: { type: "json" } });
  const pin = name => {
    const { dollyfile, sha256 } = catalog.images.find(definition => definition.image === name);
    return `${siteReference(dollyfile)} ${sha256}`;
  };
  // Host requirements are never inherited: the probe restates default's.
  const hosts = catalog.images.find(definition => definition.image === "default").hostRequirements;
  const recipe = ["DOLLY 8", "APPLICATION tmux-probe", ...hosts.map(host => `REQUIRES HOST ${host}`),
    `FROM ${pin("default")}`, `INSTALL ${pin("tmux")}`, "ENTRY /bin/foreground -i /bin/slop", ""].join("\n");
  await demoTest("tmux package", { image: "default", timeout: 300_000, browser }, async ({ open }) => {
    const session = await open();
    await session.run("amy install tmux && command -v tmux");

    const { run } = await open({ path: "/custom/rebuild/", prompt: shellPrompt,
      setup: page => page.addInitScript(recipe => sessionStorage.setItem("dolly-custom-source", recipe), recipe) });
    await run("tmux new-session -d");
    await run("tmux send-keys 'echo PACKAGE-$((6 * 7)) > /tmp/tmux-package' Enter");
    await run("until test -s /tmp/tmux-package; do sleep 1; done; grep -qx PACKAGE-42 /tmp/tmux-package");
    await run("tmux kill-server");
    // Its manual page was formatted when the package was built: text, no macros.
    await run("man tmux > /tmp/page && grep -q 'terminal multiplexer' /tmp/page && ! grep -Eq '^[.](Dd|Sh) ' /tmp/page");
  });
}

// In default, as a person installs it, and ps lists the server tmux starts,
// with no parent once its client has ended, until tmux has ended it.
for (const browser of browsers) {
  await demoTest("tmux in ps", { image: "default", timeout: 300_000, browser }, async ({ open }) => {
    const { run } = await open();
    await run("amy install tmux");
    const server = "'^[0-9]* 0 running [^ ]*tmux -D -S /tmp/tmux-0/default$'";
    await run(`tmux new-session -d && ps | grep -q ${server}`);
    await run(`tmux kill-server; while ps | grep -q ${server}; do sleep 1; done`);
  });
}
