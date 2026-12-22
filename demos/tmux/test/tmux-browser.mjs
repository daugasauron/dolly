// The tmux package in default, as a person installs it: a pane's shell runs what
// is sent to it, and ps lists the server tmux starts, with no parent once its
// client has ended, until tmux has ended it.
// Usage: [DOLLY_BROWSER=firefox] node demos/tmux/test/tmux-browser.mjs
import { demoTest } from "../../browser.mjs";

await demoTest("tmux", { image: "default", timeout: 300_000, browser: process.env.DOLLY_BROWSER }, async ({ open }) => {
  const { run } = await open();
  await run("amy install tmux");
  const server = "'^[0-9]* 0 running [^ ]*tmux -D -S /tmp/tmux-0/default$'";
  await run(`tmux new-session -d && ps | grep -q ${server}`);
  await run("tmux send-keys 'echo PACKAGE-$((6 * 7)) > /tmp/tmux-package' Enter");
  await run("until test -s /tmp/tmux-package; do sleep 0.1; done; grep -qx PACKAGE-42 /tmp/tmux-package");
  await run(`tmux kill-server; while ps | grep -q ${server}; do sleep 0.1; done`);
  // Its manual page was formatted when the package was built: text, no macros.
  await run("man tmux > /tmp/page && grep -q 'terminal multiplexer' /tmp/page && ! grep -Eq '^[.](Dd|Sh) ' /tmp/page");
});
