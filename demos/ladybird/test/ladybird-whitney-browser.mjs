// Ladybird on whitney (ladybird-whitney, no Qt, no X) under cher, on the CPU's display as on the
// landing. Its window shows a served page and gives it keys, clicks and the wheel: the page writes what
// it received into its title, which the window carries (its ctl's state line on /dev/win). The address
// line: Ctrl+L, an address typed, Enter, and the second page's blue. A file input: a click opens
// adele, cher's picker, in Ladybird's home, Enter picks the file there, and the page reads its name and
// text. A click makes a page fullscreen, which gives it the whole window (Ladybird's chrome hidden),
// and Escape gives the chrome back. Then a second `ladybird` hands its address to the first and ends,
// and the first opens it in a second window (one profile, one process: two processes would lock its
// database). On the GPU: demos/cher/test/cher-gpu-browser.mjs.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-whitney-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest } from "../../browser.mjs";
import { click, drawing, shows, windowSession } from "../../cher/test/windows.mjs";

const names = ["whitney-page.html", "whitney-second.html", "whitney-upload.html", "whitney-fullscreen.html"];
const fixtures = Object.fromEntries(names.map(name => [name, `demos/ladybird/test/fixtures/${name}`]));
const red = [0xe0, 0x20, 0x20], blue = [0x20, 0x50, 0xc0], green = [0x20, 0xa0, 0x50];

for (const browser of browsers) await demoTest("ladybird on whitney", { image: "system", server: { fixtures }, browser, timeout: 600_000 },
  async ({ server, open }) => {
  const { page, submit, text } = await open(await windowSession(server, ["ladybird-whitney", "whitney-fonts", "adele"], ["dso", "threads"]));
  // The shell keeps each title the window takes until the page is back from fullscreen, at most three
  // minutes, then runs the second ladybird (ended after thirty seconds if it has not ended) and waits,
  // at most a minute, for its window; it prints what it saw and ends them.
  const url = name => `${server.origin}/fixture/${name}`, titles = "cut -d' ' -f7- /dev/win/[0-9]*/ctl 2>/dev/null";
  const ended = submit(`export DOLLY_WINDOWS=/dev/win; HOME=/tmp/cher-home cher > /tmp/cher.out 2>&1 & s=$!; ` +
    `mkdir -p /tmp/lb && echo hello from adele > /tmp/lb/hello.txt; ` +
    `HOME=/tmp/lb ladybird ${url("whitney-page.html")} > /tmp/first.out 2>&1 & l=$!; i=0; seen=; picked=; ready=; full=; back=; ` +
    `while [ $i -lt 900 ]; do t=$(${titles}); case "$t" in *scroll:true*) seen=$t;; *"picked "*) picked=$t;; ` +
    `ready:*) ready=$t;; full:*) full=$t;; back:*) back=$t; break;; esac; sleep 0.2; i=$((i + 1)); done; ` +
    `HOME=/tmp/lb ladybird ${url("whitney-second.html")} > /tmp/second.out 2>&1 & m=$!; ` +
    `(sleep 30; kill $m 2>/dev/null) & k=$!; wait $m; second=$?; kill $k 2>/dev/null; i=0; ` +
    `while [ $i -lt 300 ]; do case "$(${titles})" in *second*) break;; esac; sleep 0.2; i=$((i + 1)); done; ` +
    `clear; echo "SEEN $seen"; echo "PICKED $picked"; echo "READY $ready"; echo "FULL $full"; echo "BACK $back"; echo "SECOND $second"; ` +
    `echo "WINDOWS $(ls -d /dev/win/[0-9]* | wc -l) $(${titles} | tr '\\n' '|')"; kill $l $s; wait; true`);
  ended.catch(() => {});
  await drawing(page, 0);
  const { width, height } = await page.evaluate(() => { const { width, height } = document.querySelector("#display"); return { width, height }; });
  const middle = [width / 2, height / 2];
  const visit = async (name, colour) => {
    await page.keyboard.press("Control+KeyL");
    await page.keyboard.type(url(name));
    await page.keyboard.press("Enter");
    await shows(page, ...middle, colour, name);
  };
  await shows(page, ...middle, red, "the first page");
  // A click, a key and the wheel, each in the page's title.
  await click(page, ...middle);
  await page.keyboard.press("KeyQ");
  for (let notch = 0; notch < 3; notch++) {
    await page.mouse.wheel(0, 200);
    await delay(300);
  }
  await delay(1000);  // The shell reads the title five times a second.
  await visit("whitney-second.html", blue);
  // The upload page, all of it its file input: adele's window, Enter on its one file.
  await visit("whitney-upload.html", green);
  await click(page, ...middle);
  await delay(4000);
  await page.keyboard.press("Enter");
  await delay(1000);
  await visit("whitney-fullscreen.html", red);
  await delay(1000);
  await click(page, ...middle);
  await delay(3000);
  await page.keyboard.press("Escape");
  assert.equal(await ended, 0, await text());
  const said = await text();
  const line = name => said.split("\n").reverse().find(line => line.startsWith(`${name} `))?.slice(name.length + 1).trim() ?? "";
  assert.match(line("SEEN"), /ready \d+x\d+/, said);
  assert.match(line("SEEN"), /click:\d+,\d+:1/, "the click");
  assert.match(line("SEEN"), /key:KeyQ:q/, "the key");
  assert.equal(line("PICKED"), "picked hello.txt hello from adele");
  const [ready, full, back] = ["READY", "FULL", "BACK"].map(name => line(name).match(/:(\d+)x(\d+)/)?.slice(1).map(Number) ?? [0, 0]);
  assert.ok(ready[1] > 0, `the page's first size: ${said}`);
  assert.ok(full[1] > ready[1] && full[0] >= ready[0], `fullscreen gives the page the chrome's rows too: ${ready} then ${full}; ${said}`);
  assert.deepEqual(back, ready, `Escape gives the chrome back: ${said}`);
  assert.equal(line("SECOND"), "0", `the second ladybird hands its address over and ends: ${said}`);
  assert.match(line("WINDOWS"), /^2 .*second/, `the first opens it in a second window: ${said}`);
});
