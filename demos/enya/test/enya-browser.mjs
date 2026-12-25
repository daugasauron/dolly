// enya, cher's launcher (demos/enya), under solo: two desktop entries ("Mark Run", whose Exec has a %U
// field code, and "Mark Walk") and a program on the PATH without one. "mrun" finds Mark Run by its
// name's letters in order, Tab puts its command in the line and "hello" follows, Enter runs it with
// that; "mark walk", an application's whole name, runs it, not a command "mark"; "mark" finds both,
// the down arrow then Enter runs the second, as a click on its row does; the program without an entry is not offered; Escape runs
// nothing. "bc", a package that is not here: Enter fetches it, a file of amy's words there meanwhile, and
// opens a terminal that has it; Control and x, twice, removes it.
// Under cher, a program that takes the page (page.c) opens from enya, from a shell, from a shell with `&` and by
// `cherctl open`, which has ended by then;
// one that ends at once with an error has its words shown in a terminal (a stand-in here).
// In Chrome alone, or in the browser DOLLY_BROWSER names: how keys reach a window in either browser is cher's tests'.
// Usage: node demos/enya/test/enya-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { click, frames, pixels, until, windowSession } from "../../cher/test/windows.mjs";

// The chosen row in the frame, a band drawn raised (#363636): { top, bottom }.
const chosen = page => page.evaluate(async () => {
  const { data, width, height } = await __dolly.frame();
  const raised = y => [0, 1, 2].every(channel => data[(y * width + width - 4) * 4 + channel] === 0x36);
  let top = 0;
  while (top < height && !raised(top)) top++;
  let bottom = top;
  while (bottom < height && raised(bottom)) bottom++;
  return { top, bottom };
});

async function overThePage(server, page, submit, text) {
  const scripts = { "zz-page-typed": "zz-mark-page", "zz-page-behind": "zz-mark-page &\\nwait", "zz-page-late": "sleep 2\\nzz-mark-page", "zz-page-asked": "cherctl open zz-late > /tmp/asked 2>&1",
    "zz-mark-bad": "echo no card here\\nexit 3",
    terminal: "grep -v ^exec \"$SHELL\" | sh > /tmp/said 2>&1" };
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/page.c -o /tmp/page.c && cc /tmp/page.c -ldolly-display -ldolly-input -o /tmp/bin/zz-mark-page && mkdir -p /tmp/home/.config/cher && ` +
    Object.entries(scripts).map(([name, script]) => `printf '#!/bin/slop\\n${script}\\n' > /tmp/bin/${name} && `).join("") + "chmod +x /tmp/bin/* && " +
    "echo 'zz-late|-|0|page|zz-page-late' >> /usr/share/cher/apps && " +
    ["Page", "Bad"].map(name => `printf '[Desktop Entry]\\nName=Mark ${name}\\nExec=zz-mark-${name.toLowerCase()}\\n' > /usr/share/applications/zz-mark-${name.toLowerCase()}.desktop && `).join("") +
    "printf 'F6 run enya\\nF7 run zz-page-typed\\nF8 run zz-page-behind\\nF9 run zz-page-asked\\n' > /tmp/home/.config/cher/keys"), 0, await text());
  const before = await frames(page);
  const ended = submit("export DOLLY_WINDOWS=/dev/win PATH=/tmp/bin:$PATH; HOME=/tmp/home cher > /tmp/cher.out 2>&1 & cher=$!; " +
    "until test -s /tmp/said; do sleep 0.2; done; sleep 1; kill $cher; wait $cher; true");
  ended.catch(() => {});
  // Its empty screen is one frame.
  await until("cher's screen", async () => await page.evaluate(() => __dolly.transport.graphicsActive()) && await frames(page) > before);
  const green = async () => (await pixels(page, [[0x10, 0xc0, 0x10]]))[0] > 100_000;
  const find = async name => {
    await page.keyboard.press("F6");
    await until("enya over cher", async () => (await pixels(page, [[0x36, 0x36, 0x36]]))[0] > 5000);
    await page.keyboard.type(name);
    await page.keyboard.press("Enter");
  };
  for (const [from, open] of [["enya", () => find("mark page")], ["a shell", () => page.keyboard.press("F7")], ["a shell with &", () => page.keyboard.press("F8")],
    ["cherctl open", () => page.keyboard.press("F9")]]) {
    await open();
    await until(`the page taken from ${from}`, green);
    // Its whole screen again, not only what has changed on it since.
    await until(`cher again after ${from}'s`, async () => (await pixels(page, [[0x10, 0xc0, 0x10]]))[0] === 0);
  }
  await find("mark bad");
  assert.equal(await ended, 0, await text());
  await submit("clear; cat /tmp/said /tmp/asked /tmp/pages");
  assert.match(await text(), /Mark Bad ended after \d+ s \(status 3\)[^]*no card here[^]*page\s+(shown\s+){3}shown/);
}

await demoTest("enya", { image: "system", server: { fixtures: { "page.c": "demos/enya/test/page.c" } }, browser: process.env.DOLLY_BROWSER ?? "chromium" }, async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["enya", "whitney-fonts", "amy", "libdolly-display", "libdolly-input", "cher-apps"], ["packages"]));
  assert.equal(await submit("mkdir -p /tmp/bin /usr/share/applications && " +
    "printf '#!/bin/sh\\necho ran $* > /tmp/ran\\n' > /tmp/bin/zz-mark-run && " +
    "printf '#!/bin/sh\\necho walked > /tmp/ran\\n' > /tmp/bin/zz-mark-walk && " +
    "printf '#!/bin/sh\\necho hidden > /tmp/ran\\n' > /tmp/bin/zz-mark-hidden && " +
    "printf '[Desktop Entry]\\nName=Mark Run\\nExec=zz-mark-run %%U\\n' > /usr/share/applications/zz-mark-run.desktop && " +
    "printf '[Desktop Entry]\\nName=Mark Walk\\nExec=zz-mark-walk\\n' > /usr/share/applications/zz-mark-walk.desktop"), 0, await text());
  // What enya runs is here, and amy's answer comes to where enya reads it.
  assert.equal(await submit("/usr/share/enya/start list && test -s /tmp/enya/.list"), 0, await text());
  // enya under solo, the keys typed once its window shows its first row selected (raised, #363636);
  // what ran, if anything.
  const launch = async keys => {
    const before = await frames(page);
    const ended = submit("rm -f /tmp/ran; export DOLLY_WINDOWS=/dev/win PATH=/tmp/bin:$PATH; solo > /tmp/solo.out 2>&1 & s=$!; " +
      "enya; n=0; until test -s /tmp/ran || test $n = 50; do sleep 0.1; n=$((n + 1)); done; echo $n > /tmp/waited; kill $s; wait $s; true");
    ended.catch(() => {});
    await until("enya's window", async () => await page.evaluate(() => __dolly.transport.graphicsActive()) &&
      await frames(page) > before && (await pixels(page, [[0x36, 0x36, 0x36]]))[0] > 5000, 60_000);
    for (const key of keys) {
      if (typeof key === "function") await key();
      else if (key.length > 1 && !/^[A-Z]/.test(key)) await page.keyboard.type(key);
      else await page.keyboard.press(key);
    }
    assert.equal(await ended, 0, await text());
    await submit("clear; echo RAN $(cat /tmp/ran 2>/dev/null || echo nothing); echo WAITED $(cat /tmp/waited)");
    const said = await text(), ran = said.match(/RAN (.*)/)?.[1].trim();
    console.log(`enya: ${ran}, ${said.match(/WAITED (\d+)/)?.[1]} tenths of a second after it closed`);
    return ran;
  };
  assert.equal(await launch(["mrun", "Tab", "hello", "Enter"]), "ran hello");
  assert.equal(await launch(["mark walk", "Enter"]), "walked");
  assert.equal(await launch(["mark", "ArrowDown", "Enter"]), "walked");
  assert.equal(await launch(["mark", async () => {
    const { top, bottom } = await chosen(page);
    await click(page, 100, top + 1.5 * (bottom - top));
  }]), "walked");
  // Nothing of the name: enya stays.
  assert.equal(await launch(["hidden", "Enter", "Escape"]), "nothing");
  assert.equal(await launch(["mark", "Escape"]), "nothing");
  // amy's list, which enya would else ask for as it opens; an install and a removal outlive enya.
  assert.equal(await submit("/usr/share/enya/start list"), 0, await text());
  const here = async () => { await submit("clear; echo HERE $(amy installed | grep -c '^bc ')"); return (await text()).match(/HERE (\d)/)?.[1]; };
  await launch(["bc", "Enter", "Escape"]);
  await until("bc installed", async () => await here() === "1", 60_000);
  await launch(["bc", "Control+x", "Control+x", "Escape"]);
  await until("bc removed", async () => await here() === "0", 60_000);
  await overThePage(server, page, submit, text);
});
