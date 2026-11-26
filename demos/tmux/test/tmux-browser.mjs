// tmux in the tmux-panes image, in Chrome and Firefox: the image opens into
// two panes with a shell on a pseudo-terminal in each. Typing reaches the
// active pane; Ctrl+C ends the program in a pane and not its shell; a resize
// of the window reaches the program in a pane; detached, the shells keep
// running, and attach returns to them. Then the tmux package:
// installed into default, whose amy has nena enable pty@0 and sockets@0, and
// into an image built on default that declares them.
// Usage: [DOLLY_BROWSER=firefox] node demos/tmux/test/tmux-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, shellPrompt, writeCommand } from "../../browser.mjs";
import { siteReference } from "../../../page/static-asset.mjs";

// Prints its terminal's size, and again after each of two resizes.
const sizeProgram = `
#include <signal.h>
#include <stdio.h>
#include <sys/ioctl.h>
#include <unistd.h>
static volatile sig_atomic_t resizes;
static void resized(int number) { (void)number; ++resizes; }
int main(void) {
  struct sigaction action = {.sa_handler = resized};
  sigaction(SIGWINCH, &action, NULL);
  for (int count = 0; count < 3; ++count) {
    struct winsize size;
    if (!isatty(1) || ioctl(1, TIOCGWINSZ, &size) != 0) return 1;
    printf("SIZE-%d %dx%d\\n", count, size.ws_col, size.ws_row);
    fflush(stdout);
    while (count < 2 && resizes <= count) pause();
  }
  return 0;
}`;

for (const browser of browsers) {
  // Chrome compiles an executable lazily and can be done before the runtime's
  // quarter second is up: it is asked to compile all of one on one thread, as
  // a slower machine does, so that the notice below is always given.
  const launch = browser === "chromium" ? ["--js-flags=--no-wasm-lazy-compilation --wasm-num-compilation-tasks=1"] : undefined;
  await demoTest("tmux", { image: "tmux-panes", timeout: 300_000, browser, launch }, async ({ open }) => {
    const { page, run, submit, text, start, prompt, waitText, input } = await open({ prompt: null });
    const prefix = async key => { await page.keyboard.press("Control+b"); await page.keyboard.press(key); };
    // In a line of the screen: left of the panes' border, or right of it.
    const left = text => new RegExp(`^${text}[^│\\n]*│`, "m"), right = text => new RegExp(`│${text}`);

    // The image's entry: the status line, and the welcome typed into the right pane.
    await waitText(/│tmux inside Dolly[\s\S]*\[0\] 0:slop\*/);
    const results = () => page.evaluate(() => __dolly.terminal.currentResultSequence());
    const published = await results();
    await input("tmux display -p RIGHT-#{pane_tty}\r");
    await waitText(right("RIGHT-/dev/pts/1"));
    await prefix("o");
    await input("tmux display -p LEFT-#{pane_tty}; only=left\r");
    await waitText(left("LEFT-/dev/pts/0"));

    // Extended keys as CSI u, which Pi asks of tmux at its start and warns without (its docs/tmux.md).
    await input("tmux show -gv extended-keys; tmux show -gv extended-keys-format\r");
    await waitText(/^on[^│\n]*│[\s\S]*^csi-u[^│\n]*│/m);

    // Each pane is its own shell: a variable of one is not the other's.
    await input("echo SEES-$only-\r");
    await waitText(left("SEES-left-"));
    await prefix("o");
    await input("echo SEES-$only-\r");
    await waitText(right("SEES--"));

    // The mouse: a click makes the pane under it the active one, and the
    // wheel scrolls the pane under the pointer, active or not, back in copy
    // mode, which shows how far, and forward out of it again.
    const cell = (column, row) => page.evaluate(([column, row]) => {
      const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
      const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
      return [bounds.left + (paddingX + cellWidth * (column + 0.5)) * bounds.width / canvas.width,
        bounds.top + (paddingY + cellHeight * (row + 0.5)) * bounds.height / canvas.height];
    }, [column, row]);
    const { cols } = await page.evaluate(() => __dolly.transport.dimensions());
    await input("awk 'BEGIN { for (i = 0; i < 80; i++) print \"SCROLLED-\" i }'\r");
    await waitText(right("SCROLLED-79"));
    await page.mouse.click(...await cell(2, 1));
    await input("echo CLICKED-$only-\r");
    await waitText(left("CLICKED-left-"));
    // Reading the screen moves the pointer to the first cell: it comes back.
    await page.mouse.move(...await cell(cols - 3, 1));
    await page.mouse.wheel(0, -300);
    await waitText(/│[^\n]*\[[1-9]\d*\/\d+\]/);
    await page.mouse.move(...await cell(cols - 3, 2));
    await page.mouse.wheel(0, 30000);
    await waitText(/^(?![\s\S]*\[\d+\/\d+\])[\s\S]*SCROLLED-79/);
    // The secondary button held opens tmux's menu of the pane, and Escape
    // closes it. Released first, it would close the menu wherever tmux had
    // drawn it by then: the release of the opening press lands on its border.
    await page.mouse.move(...await cell(cols - 3, 3));
    await page.mouse.down({ button: "right" });
    await waitText(/Horizontal Split/);
    await page.keyboard.press("Escape");
    await waitText(/^(?![\s\S]*Horizontal Split)[\s\S]*SCROLLED-79/);
    await page.mouse.up({ button: "right" });
    await page.mouse.click(...await cell(cols - 3, 1));

    // Ctrl+C is for the program in the pane; its shell reads the next line.
    await input("sleep 100\r");
    await waitText(right("[^\\n]*\\$ sleep 100"));
    await page.keyboard.press("Control+c");
    await input("echo INTERRUPTED-$?\r");
    await waitText(right("INTERRUPTED-130"));

    // The session's first cc, which amy installs into the pane: the runtime
    // says that it prepares the compiler, in the pane that asked. The other
    // pane's screen is not written on.
    await input(`amy install cc > /dev/null 2>&1 && ${writeCommand("/tmp/size.c", sizeProgram)} && cc /tmp/size.c -o /tmp/size; echo BUILT-$?-\r`);
    const built = await waitText(right("BUILT-0-"), 180_000);
    assert.match(built, right("dolly: preparing [^\\n]* executable"), built);
    assert.doesNotMatch(built, /^[^│\n]*dolly: [^\n]*│/m, built);

    // A new window can start where the program in a pane stands: here in
    // /tmp, where it writes what pwd says.
    await prefix("o");
    await input("cd /tmp && tmux new-window -d -c '#{pane_current_path}' 'pwd > where'; " +
      "until test -s /tmp/where; do sleep 1; done; echo WHERE-$(cat /tmp/where)-; cd /\r");
    await waitText(left("WHERE-/tmp-"));

    // An editor in the other pane draws in its pane: its text on the pane's
    // first row, and the status line still the screen's last, where the
    // window is named after it while it runs.
    await input("amy install vi > /dev/null 2>&1; vi /tmp/edited\r");
    await waitText(left("~"));
    await page.keyboard.type("ihello from the left pane");
    const edited = (await waitText(left("hello from the left pane"))).trimEnd().split("\n");
    assert.match(edited[0], /^hello from the left pane\s*│/, edited.join("\n"));
    assert.match(edited.at(-1), /^\[0\] 0:/, edited.join("\n"));
    await waitText(/\n\[0\] 0:vi\*/);
    await page.keyboard.press("Escape");
    await input(":q!\r");
    await waitText(/^dolly:[^│\n]*\$\s*│[^\n]*\n\[0\] 0:/m);
    await prefix("o");

    // The window resized: the program in the pane takes SIGWINCH and reads its new size.
    await input("clear && /tmp/size\r");
    const [, columns, rows] = /│SIZE-0 (\d+)x(\d+)/.exec(await waitText(right("SIZE-0 \\d+x\\d+")));
    await page.setViewportSize({ width: 1000, height: 600 });
    const [, narrower, shorter] = /│SIZE-1 (\d+)x(\d+)/.exec(await waitText(right("SIZE-1 \\d+x\\d+")));
    assert.ok(Number(narrower) < Number(columns) && Number(shorter) < Number(rows), `${columns}x${rows} to ${narrower}x${shorter}`);
    await page.setViewportSize({ width: 1280, height: 800 });
    await waitText(right(`SIZE-2 \\d+x${rows}`));

    // What a shell in a pane ran is not a result of the page's terminal.
    assert.equal(await results(), published);

    // Detached, the shells keep running: one writes a file meanwhile.
    await input("sleep 2; echo KEPT > /tmp/tmux-kept\r");
    await prefix("d");
    await prompt(shellPrompt);
    await waitText(/\[detached \(from session 0\)\][\s\S]*tmux attach returns/);
    await run("test \"$(tmux list-panes -F '#{pane_tty}:#{pane_dead}' | tr '\\n' ' ')\" = '/dev/pts/0:0 /dev/pts/1:0 '");
    await run("until test -s /tmp/tmux-kept; do sleep 1; done; grep -qx KEPT /tmp/tmux-kept");

    // The server outlived the client that started it, beside this shell:
    // Ctrl+C for a command of the shell does not reach it or its panes.
    const sleeping = start("sleep 50");
    await waitText(/\$ sleep 50\s*$/);
    await page.keyboard.press("Control+c");
    assert.equal(await sleeping.done, 130);
    await run("test \"$(tmux list-panes -F '#{pane_dead}' | tr '\\n' ' ')\" = '0 0 '");

    // Jobs start by spawn: run-shell prints what its command wrote, if-shell
    // takes the branch its command's status chooses, and #() puts a command's
    // output in the status line. pipe-pane forks by itself, and says so.
    await run("test \"$(tmux run-shell 'echo JOB-$((6 * 7))')\" = JOB-42");
    await run("tmux if-shell 'test -d /tmp' 'set -g @chosen yes' 'set -g @chosen no' && test \"$(tmux show -gv @chosen)\" = yes");
    await run("tmux if-shell 'test -d /nowhere' 'set -g @chosen yes' 'set -g @chosen no' && test \"$(tmux show -gv @chosen)\" = no");
    await run("tmux set -g status-right '#(echo STATUS-$((6 * 7))) #S'");
    assert.equal(await submit("tmux pipe-pane 'cat > /tmp/piped' 2> /tmp/refused"), 1, await text());
    await run("grep -q 'fork error' /tmp/refused");

    // Attached again, the panes are as they were left and take input.
    const attached = start("tmux attach");
    await waitText(right(`SIZE-2 \\d+x${rows}`));
    await waitText(/STATUS-42/);
    await input("echo ATTACHED-$((6 * 7))\r");
    await waitText(right("ATTACHED-42"));

    // A pane goes with its shell, and the session with its last pane.
    await input("exit\r");
    await waitText(/^(?![\s\S]*│)[\s\S]*\[0\] 0:slop\*/);
    await input("exit\r");
    assert.equal(await attached.done, 0);
    await waitText(/\[exited\]/);
  });
}

for (const browser of browsers) {
  const { default: catalog } = await import("../../../dist/dolly-images.json", { with: { type: "json" } });
  const pin = name => {
    const { dollyfile, sha256 } = catalog.images.find(definition => definition.image === name);
    return `${siteReference(dollyfile)} ${sha256}`;
  };
  // Host requirements are never inherited: the probe restates default's, and
  // adds the two tmux needs that default does not declare.
  const hosts = [...catalog.images.find(definition => definition.image === "default").hostRequirements, "pty@0", "sockets@0"];
  const recipe = ["DOLLY 8", "APPLICATION tmux-probe", ...hosts.map(host => `REQUIRES HOST ${host}`),
    `FROM ${pin("default")}`, `INSTALL ${pin("tmux")}`, "ENTRY /bin/foreground -i /bin/slop", ""].join("\n");
  await demoTest("tmux package", { image: "default", timeout: 300_000, browser }, async ({ open }) => {
    // default declares neither pty@0 nor sockets@0: amy has nena enable them.
    const session = await open();
    await session.run("amy install tmux && grep -qx pty@0 /etc/dolly/enabled && grep -qx sockets@0 /etc/dolly/enabled && command -v tmux");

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
