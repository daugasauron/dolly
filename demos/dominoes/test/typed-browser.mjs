// The second chain types a command: the shell runs it, its answer is there, and its end chooses the way. The third is a name.
import assert from "node:assert/strict";
import { demoTest, shellPrompt } from "../../browser.mjs";

await demoTest("dominoes typed", { image: "dominoes", webgpu: "window", browser: process.env.DOLLY_BROWSER ?? "chromium", timeout: 600_000 }, async ({ open }) => {
  const { page, prompt, run, submit, text } = await open({ prompt: null, viewport: { width: 640, height: 400 } });
  await page.waitForFunction(() => {  // Its picture: the display is its own before it reads keys.
    const picture = document.querySelector("#gpu-display");
    return __dolly.transport.graphicsActive() && picture?.checkVisibility() && picture.width === 640 && picture.height === 400;
  }, null, { timeout: 60_000 });
  await page.keyboard.press("F10");
  await prompt(shellPrompt);

  const typed = async (command, status) => {
    assert.equal(await submit(`dominoes -r -c '${command}' > /tmp/typed 2>&1`), 0, `${command}\n${await text()}`);
    await run("clear; grep 'ended with' /tmp/typed");
    const [, ended, said] = (await text()).replace(/\n/g, " ").match(/ended with status (\d+) and said: (\S*)/) ?? [];
    assert.equal(Number(ended), status, `${command}\n${await text()}`);
    return said;
  };
  const from = Date.now(), told = await typed("date +%H:%M", 0), to = Date.now();
  const clock = at => new Date(at).toTimeString().slice(0, 5), minutes = [clock(to)];
  for (let at = from; at < to; at += 60_000) minutes.push(clock(at));
  assert.ok(minutes.includes(told), `${told} is none of ${minutes}`);
  await typed("cat nothing", 1);
  // The longest command there is room for, and one letter more.
  await run(`clear; dominoes -t -c ': ${"x".repeat(38)}'`);
  await run(`clear; dominoes -t -c ': ${"x".repeat(39)}'`, 2);
  // An answer of thousands of letters: the field shows what it has room for, and that is said.
  assert.equal(await submit("dominoes -r -c 'seq -s, 900' > /tmp/typed 2>&1"), 0);
  await run("clear; grep -c 'The answer goes on: the field has room for [0-9]* letters' /tmp/typed");
  assert.equal(await submit("dominoes -t -n Zoë > /tmp/name 2>&1"), 0, await text());
  assert.equal(await submit("dominoes -t -n 日本 > /tmp/none 2>&1"), 2, "a name the type has no letters for");
  // One that never ends is ended after ten seconds, one that writes much is read to its end, and what one leaves behind ends with the chain.
  await run("clear; dominoes -t -c 'while :; do echo y; done'");
  await run("clear; dominoes -t -c 'seq 200000'");
  await run("rm -f /tmp/left; clear; dominoes -t -c 'sh -c \"sleep 8; >/tmp/left\" &'");
  await run("sleep 9; test ! -e /tmp/left");
});
