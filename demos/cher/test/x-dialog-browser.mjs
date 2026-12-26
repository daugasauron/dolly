// An X program's later windows have the keyboard under cher, where its X server has no window manager
// (/usr/share/cher/run x, demos/x11/x-focus.c): Mousepad's Save As takes the file's name and Enter, its
// text takes keys again after it, and with a second window over the first a click in the first types there. Closed
// with text unsaved it asks. Opened as enya opens it, its window has its name and is not black until it has drawn. `run x alone` opens on a
// workspace of its own, or on the shown one if that is empty, as for a program that the page's address names; without its X server it says why and goes back.
// Usage: [DOLLY_BROWSER=firefox] node demos/cher/test/x-dialog-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { shell } from "../../landing/test/landing.mjs";
import { click, pixels, until, windowSession } from "./windows.mjs";

for (const browser of browsers) await demoTest("an X program's dialog under cher", { image: "system", browser, timeout: 300_000 }, async ({ server, open }) => {
  const { page, submit, text } = await open({ ...await windowSession(server, ["cher-apps", "enya", "xorg-server", "xdotool", "mousepad"], ["audio", "console", "dso"]),
    viewport: { width: 1280, height: 860 } });
  const output = async command => (await shell(page, `export DISPLAY=:1; ${command}`)).output;
  const window = async () => (await output("cat /tmp/cher/state 2> /dev/null")).match(/^window \d+ \d+ \S+ (-?\d+) (-?\d+) (\d+) (\d+) /m)?.slice(1).map(Number);
  // The window that has the keys, by its title, and its place on the X server's screen.
  const keys = (what, title) => until(`the keys in ${what}`, async () => {
    const [name, ...lines] = (await output("w=$(xdotool getwindowfocus); xdotool getwindowname $w; xdotool getwindowgeometry --shell $w; xdotool getdisplaygeometry")).trim().split("\n");
    return title.test(name) && [...lines.slice(1, 5).map(line => Number(line.split("=")[1])), ...lines.at(-1).split(" ").map(Number)];
  });
  const holds = lines => until(`the file holds ${JSON.stringify(lines)}`, async () => await output("cat /home/dolly/kept.txt 2> /dev/null") === lines);

  assert.equal(await submit("mkdir -p /tmp/home/.config/cher && printf 'windows tiled\\nF10 close\\n' > /tmp/home/.config/cher/keys"), 0);
  const ended = submit("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home cher & cher=$!; HOME=/tmp/home CHER_READY=/tmp/ready /usr/share/enya/start open mousepad '/usr/share/cher/run x mousepad'; " +
    "kill $cher; wait $cher; true");
  ended.catch(() => {});
  // The X server's screen is black until Mousepad has drawn, seconds later: cher shows its ground there, and the name it knows it by.
  let black = 0, title;
  await until("Mousepad's window, the screen's size", async () => {
    const there = (await window()) !== undefined, ready = await output("test -e /tmp/ready && echo ready") === "ready\n";
    title ??= (await output("cat /tmp/cher/state 2> /dev/null")).match(/^window (?:\S+ ){7}(.*)$/m)?.[1];
    if (there) black = Math.max(black, (await pixels(page, [[0, 0, 0]]))[0]);
    return ready;
  }, 120_000);
  assert.ok(black < 1280 * 100, `${black} black pixels while Mousepad started`);
  assert.equal(title, "mousepad");

  await page.keyboard.type("one");
  await page.keyboard.press("Control+KeyS");
  const inside = ([x, y, width, height, across, down]) => x >= 0 && y >= 0 && x + width <= across && y + height <= down;
  await until("Save As wholly on the screen", async () => inside(await keys("Save As", /^Save As$/)));
  // What is typed while GTK reads the folder leaves the first Enter without effect.
  await delay(2000);
  await page.keyboard.press("Control+KeyA");
  await page.keyboard.type("kept.txt");
  await delay(2000);
  await page.keyboard.press("Enter");
  await holds("one");
  await keys("the text again", /kept\.txt/);

  await page.keyboard.type(" two");
  await page.keyboard.press("Control+KeyS");
  await holds("one two");

  await page.keyboard.press("Control+Shift+KeyN");
  await keys("a second window", /^Untitled/);
  // It opens as large as the first, over it.
  await output("xdotool windowsize --sync $(xdotool getwindowfocus) 400 300");
  const [x, y, width, height] = await window();
  await click(page, x + width - 60, y + height - 80);
  await keys("the first again", /kept\.txt/);
  await page.keyboard.type(" three");
  await page.keyboard.press("Control+KeyS");
  await holds("one two three");

  // Closed with text that no file has, Mousepad asks: called off, the text is there still. Closed again
  // over its question, with nothing pressed, it ends.
  await page.keyboard.type(" four");
  const asks = () => until("the question about the text", async () => !/kept\.txt|Untitled/.test(await output("xdotool getwindowname $(xdotool getwindowfocus)")));
  await page.keyboard.press("F10");
  await asks();
  await page.keyboard.press("Escape");
  await keys("the text after its question", /kept\.txt/);
  await page.keyboard.type(" five");
  await page.keyboard.press("Control+KeyS");
  await holds("one two three four five");

  // One opened alone has a workspace and its whole size; closed, the one before is shown again.
  const shown = async () => (await output("cat /tmp/cher/state")).match(/^shown (\d+)$/m)[1];
  await output("export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home CHER_READY=/tmp/alone /usr/share/cher/run x alone mousepad > /tmp/alone.log 2>&1 &");
  await until("the second Mousepad's window", async () => await output("test -e /tmp/alone && echo ready") === "ready\n", 120_000);
  assert.equal(await shown(), "2");
  assert.equal((await output("DISPLAY=:2 xdotool getdisplaygeometry")).trim(), "1280 860");
  await page.keyboard.press("F10");
  await until("the first one's workspace", async () => await shown() === "1");
  assert.doesNotMatch(await output("cat /proc/processes"), /Xsdl :2/, "its server ended");
  const tell = command => output(`/usr/share/cher/run tell '${command}'`);
  // The shown workspace kept for it by its name: empty, and with a window that somebody has opened there meanwhile.
  for (const empty of [true, false]) {
    if (empty) await tell("new");
    await until("the workspace to keep", async () => await shown() === (empty ? "2" : "1"));
    await tell("await mousepad");
    await until("the workspace kept", async () => /^waits \d+ mousepad$/m.test(await output("cat /tmp/cher/state")));
    await output("rm -f /tmp/named; export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home CHER_NAME=mousepad CHER_READY=/tmp/named /usr/share/cher/run x alone mousepad > /tmp/alone.log 2>&1 &");
    await until("Mousepad on a workspace of its own", async () => await output("test -e /tmp/named && echo ready") === "ready\n", 120_000);
    assert.equal(await shown(), "2");
    assert.match(await output("cat /tmp/cher/state"), /^window \d+ 2 \S*focused/m);
    await page.keyboard.press("F10");
    await until("its server ended", async () => !/Xsdl/.test((await output("cat /proc/processes")).replace(/Xsdl :1/, "")));
    if (empty) await tell("workspace 1");
    await until("the first one's workspace", async () => await shown() === "1");
  }
  assert.match(await output("mkdir -p /tmp/broken; printf '#!/bin/slop\necho no screen >&2\nexit 1\n' > /tmp/broken/Xsdl; chmod +x /tmp/broken/Xsdl; " +
    "PATH=/tmp/broken:$PATH /usr/share/cher/run x alone mousepad"), /did not start: no screen/);
  await until("the first one's workspace after a failure", async () => await shown() === "1");
  // Closed at once, before its server listens; then at work and deaf to its server's end: it ends with its window all the same.
  const sleeps = "export DOLLY_WINDOWS=/dev/win; HOME=/tmp/home /usr/share/cher/run x alone sleep 3000 > /tmp/alone.log 2>&1 &";
  for (const begun of [false, true]) {
    await output(sleeps);
    await until("a window without a program's own", async () => await shown() === "2" && /^window \d+ 2 /m.test(await output("cat /tmp/cher/state")) &&
      (!begun || / (running|waiting) sleep 3000$/m.test(await output("cat /proc/processes"))));
    await page.keyboard.press("F10");
    await until("the first one's workspace again", async () => await shown() === "1");
  }
  await until("its program ended", async () => !(await output("cat /proc/processes")).includes("sleep 3000"));
  await keys("the first again", /kept\.txt/);
  await page.keyboard.type(" six");
  await page.keyboard.press("F10");
  await asks();
  await delay(1500);
  await page.keyboard.press("F10");
  assert.equal(await ended, 0, await text());
});
