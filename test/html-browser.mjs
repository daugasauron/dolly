// html@0: `html FILE` shows a document in a popup of the page and prints the
// fields of the form the user submits. A document that tries every way HTML
// has to load, navigate, run script or style itself reaches no server, runs
// nothing and is drawn in the page's style. One PNG alone is drawn, leaves the keys to the
// terminal and goes to the embedding's page first; the program learns why another is not shown.
// Closing a popup, Escape and Ctrl+C each end it, and the program learns which.
// Usage: node test/html-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { crc32, deflateSync } from "node:zlib";
import { browserTest, composed } from "./browser.mjs";

// Every request and every connection reaching this server comes from the popup.
const requests = [], connections = [];
const recorder = createServer((request, response) => {
  requests.push(`${request.method} ${request.url}`);
  response.writeHead(200, { "content-type": "text/html", "access-control-allow-origin": "*",
    "cross-origin-resource-policy": "cross-origin" }).end("<p>reached</p>");
});
recorder.on("connection", () => connections.push(Date.now()));
await new Promise(resolve => recorder.listen(0, "127.0.0.1", resolve));
const R = `http://127.0.0.1:${recorder.address().port}`;

const hostile = `<!doctype html>
<html><head><base href="${R}/base/" target="_top"><meta http-equiv="refresh" content="0;url=${R}/refresh">
<link rel="preconnect" href="${R}"><link rel="dns-prefetch" href="${R}"><link rel="prefetch" href="${R}/prefetch">
<link rel="preload" as="image" href="${R}/preload"><link rel="modulepreload" href="${R}/modulepreload">
<link rel="stylesheet" href="${R}/stylesheet"><link rel="icon" href="${R}/icon"><link rel="manifest" href="${R}/manifest">
<style>@import url(${R}/import); @font-face { font-family: away; src: url(${R}/font); }
h1 { color: rgb(0, 255, 0) !important; font-family: away; } body { background: url(${R}/background); }</style>
<script src="${R}/script"></script></head>
<body background="${R}/body-background" onload="fetch('${R}/onload')">
<h1 style="color: rgb(255, 0, 0); background-image: url(${R}/inline-style)" class="title">Quarterly report</h1>
<p id="ran">No script ran.</p>
<script>document.querySelector("#ran").textContent = "A script ran."; fetch("${R}/inline-script");</script>
<img src="${R}/img" onerror="fetch('${R}/onerror')"><img srcset="${R}/srcset 1x" alt="srcset">
<picture><source srcset="${R}/picture"><img alt="picture"></picture>
<video src="${R}/video" poster="${R}/poster"><track src="${R}/track"></video><audio src="${R}/audio"></audio>
<object data="${R}/object"></object><embed src="${R}/embed"><iframe src="${R}/iframe"></iframe>
<iframe srcdoc="<img src=${R}/srcdoc>"></iframe>
<svg><image href="${R}/svg-image"></image><use href="${R}/svg-use#x"></use><a href="${R}/svg-link"><text>svg</text></a></svg>
<math href="${R}/math"><mi>x</mi></math>
<table background="${R}/table-background"><tr><th>Region</th><td>North</td></tr></table>
<p><a id="link" href="${R}/link" ping="${R}/ping">a link</a> <a id="top" href="${R}/top" target="_top">to the top</a>
<a id="blank" href="${R}/blank" target="_blank">a window</a> <a id="fragment" href="#here">a fragment</a>
<a id="javascript" href="javascript:fetch('${R}/javascript')">javascript</a></p>
<form action="${R}/form" method="post" target="_blank">
  <label for="name">Name</label> <input id="name" name="name" required>
  <input type="password" name="password"> <input type="file" name="file"> <input type="image" src="${R}/input-image" name="image">
  <select name="lang" multiple><option selected>c</option><option value="rust" selected>Rust</option><option>go</option></select>
  <textarea name="note">first &lt;line&gt; &amp; more</textarea>
  <input type="checkbox" name="agree" checked>
  <button id="yes" name="choice" value="yes" formaction="${R}/formaction" formtarget="_top">Yes</button>
  <button name="choice" value="no">No</button>
</form></body></html>`;

// A PNG of one colour, whose header may name another size than its pixels have.
function png(width, height, rgb, named = [width, height]) {
  const words = (...values) => Buffer.concat(values.map(value => { const word = Buffer.alloc(4); word.writeUInt32BE(value); return word; }));
  const chunk = (type, data) => { const body = Buffer.concat([Buffer.from(type), data]); return Buffer.concat([words(data.length), body, words(crc32(body))]); };
  const row = Buffer.concat([Buffer.of(0), ...Array(width).fill(Buffer.from(rgb))]);
  return Buffer.concat([words(0x89504e47, 0x0d0a1a0a), chunk("IHDR", Buffer.concat([words(...named), Buffer.of(8, 2, 0, 0, 0)])),
    chunk("IDAT", deflateSync(Buffer.concat(Array(height).fill(row)))), chunk("IEND", Buffer.alloc(0))]);
}
const picture = (bytes, alt, type = "image/png") => `<img alt="${alt}" src="data:${type};base64,${bytes.toString("base64")}">`;
const red = png(6, 4, [200, 30, 20]), svg = Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg"><image href="${R}/data-svg"/></svg>`);
// Of a page every picture is its words.
const drawn = `<h1>Rain</h1><p>${[picture(red, "rain by month"), picture(red, "a remote one").replace(/src="[^"]*"/, `src="${R}/picture-src"`),
  picture(svg, "an svg", "image/svg+xml")].join(" ")}</p>`;
// Each picture that is not shown, and what of the reason the program must be told.
const refused = {
  "called-png": [picture(svg, "an svg called png"), "not a PNG"],
  "too-wide": [picture(png(2, 2, [0, 0, 0], [4097, 1]), "too wide"), "4097 x 1 .*4096.*smaller"],
  "no-size": [picture(png(2, 2, [0, 0, 0], [0, 1]), "no width"), "0 x 1 "],
  "cut-off": [picture(red.subarray(0, 40), "cut off"), "does not decode"],
};
// One picture and nothing else, twice as wide as a phone.
const chartFile = png(1200, 300, [30, 92, 74]), words = "Rain in <b>November</b> & December";
const chart = picture(chartFile, words.replaceAll("&", "&amp;").replaceAll("<", "&lt;"));
const question = "<h1>One question</h1><form><input name=answer required><button>Send</button></form>";

await browserTest("html", { image: "system", timeout: 300_000 }, async ({ name, open }) => {
  requests.length = 0;
  connections.length = 0;
  // system with html and the two documents; boot()'s element is a part of the window, as an embedding's would be.
  const { page, submit, text } = await open(await composed(["html"], ["html"], { base: "system",
    files: { "/home/dolly/hostile.html": hostile, "/home/dolly/question.html": question, "/home/dolly/drawn.html": drawn, "/home/dolly/chart.html": chart,
      ...Object.fromEntries(Object.entries(refused).map(([file, [document]]) => [`/home/dolly/${file}.html`, document])) },
    setup: page => page.addInitScript(() => document.addEventListener("DOMContentLoaded", () =>
      document.head.append(Object.assign(document.createElement("style"), {
        textContent: "#terminal { position: absolute; left: 40px; top: 60px; width: 800px; height: 520px; }" })))) }));
  const popup = page.locator("#html-popup");
  const frame = page.frameLocator("#html-popup iframe");
  const run = async command => assert.equal(await submit(command), 0, await text());
  // Resolves once the popup shows, to the command's pending status.
  const show = async command => {
    const status = submit(command);
    status.catch(() => {}); // A failing test closes the page under it.
    await frame.locator("body").waitFor();
    return [status];
  };
  const colour = selector => frame.locator(selector).evaluate(element => getComputedStyle(element).color);

  // The embedding's theme, set on boot()'s element, is the popup's.
  await page.evaluate(() => document.querySelector("#terminal").style.setProperty("--dolly-accent", "rgb(1, 2, 3)"));
  let [status] = await show("html /home/dolly/hostile.html > /tmp/fields");
  assert.ok(await popup.evaluate(element => {
    const box = document.querySelector("#terminal").getBoundingClientRect(), { left, top, right, bottom } = element.getBoundingClientRect();
    return left >= box.left && top >= box.top && right <= box.right && bottom <= box.bottom;
  }), "the popup lies inside boot()'s element");
  // Nothing runs in the popup: not the document's script, nor one put into its frame.
  assert.equal(await frame.locator("body").evaluate(body => {
    body.append(Object.assign(body.ownerDocument.createElement("script"), { textContent: "document.title = 'ran'" }));
    return body.ownerDocument.title;
  }), "", "a script in the popup ran");
  await frame.getByText("No script ran.").waitFor();
  assert.equal(await colour("h1"), "rgb(1, 2, 3)", "the page's style, not the program's");
  assert.equal(await frame.locator("body").evaluate(body => getComputedStyle(body.parentElement).backgroundColor),
    "rgb(38, 38, 38)");
  assert.ok(await frame.locator("body").evaluate(() => [...document.fonts].some(face =>
    face.family.replaceAll('"', "") === "Dolly IosevkaTerm SemiBold" && face.status === "loaded")), "the site's font, given by the page");
  // A link's text stays; clicking it goes nowhere.
  for (const words of ["a link", "to the top", "a window", "a fragment", "javascript"]) await frame.getByText(words).click();
  assert.equal(page.context().pages().length, 1, "no window opened");
  assert.match(page.url(), /\/custom\/rebuild\/$/, "the page was not navigated");
  // A file let go over the document or a field would open in the form's place, so both refuse it; text goes into a field alone.
  const refuses = (selector, kind) => frame.locator(selector).evaluate((element, kind) => ["dragover", "drop"].map(type => {
    const dataTransfer = new DataTransfer();
    if (kind === "file") dataTransfer.items.add(new File(["words"], "report.txt"));
    else dataTransfer.setData("text/plain", "words");
    return !element.dispatchEvent(new DragEvent(type, { bubbles: true, cancelable: true, dataTransfer }));
  }), kind);
  assert.deepEqual([await refuses("h1", "file"), await refuses("#name", "file"), await refuses("h1", "text"), await refuses("#name", "text")],
    [[true, true], [true, true], [true, true], [false, false]], "what the popup refuses of a drop");
  await frame.locator("#name").fill("Ada <Lovelace> & co");
  await frame.getByRole("button", { name: "Yes" }).click();
  assert.equal(await status, 0);
  assert.equal(await popup.count(), 0);
  await run(`test "$(cat /tmp/fields)" = 'name=Ada+%3CLovelace%3E+%26+co&lang=c&lang=rust&note=first+%3Cline%3E+%26+more&agree=on&choice=yes'`);
  assert.equal(await page.evaluate(() => document.activeElement.id), "keyboard", "the terminal has the keyboard again");

  [status] = await show("html /home/dolly/drawn.html");
  assert.equal(await frame.locator("p").textContent(), "rain by month a remote one an svg");
  await popup.getByRole("button", { name: "Close" }).click();
  assert.equal(await status, 1);
  await page.waitForTimeout(2000);

  // A picture over the bounds, or one that is no PNG, shows nothing, and the program is told what to change.
  for (const [file, [, reason]] of Object.entries(refused)) {
    await run(`html /home/dolly/${file}.html > /tmp/fields && tr + ' ' < /tmp/fields | grep '^refused=.*${reason}'`);
    assert.equal(await popup.count(), 0);
  }

  // One picture alone: its pixels, its words as text and its file under the page's name. The keys
  // stay the terminal's, Escape too, after Save as well.
  const showChart = async () => {
    const status = submit("html /home/dolly/chart.html > /tmp/fields");
    status.catch(() => {});
    await popup.locator("canvas").waitFor();
    return [status];
  };
  [status] = await showChart();
  assert.deepEqual(await popup.locator("canvas").evaluate(canvas =>
    [canvas.getAttribute("aria-label"), canvas.width, canvas.height, ...canvas.getContext("2d").getImageData(1199, 299, 1, 1).data]),
    [words, 1200, 300, 30, 92, 74, 255]);
  const { width, height } = await popup.locator("canvas").boundingBox();
  assert.ok(width > 300 && height > 75, `the picture stands ${width} x ${height}`);
  assert.equal(await page.evaluate(() => document.activeElement.id), "keyboard");
  const [download] = await Promise.all([page.waitForEvent("download"), popup.getByRole("button", { name: "Save picture" }).click()]);
  assert.equal(download.suggestedFilename(), "picture-1.png");
  assert.deepEqual(await readFile(await download.path()), chartFile);
  // Someone who types on saves nothing more.
  let more = 0;
  page.on("download", () => { more++; });
  for (const key of ["Space", "Space", "Space", "Backspace", "Backspace", "Backspace"]) await page.keyboard.press(key);
  await page.waitForTimeout(1000);
  assert.equal(more, 0, "spaces typed after Save picture saved it again");
  // By keyboard it is saved once, and the terminal gets nothing of that Enter.
  const before = await text();
  await popup.getByRole("button", { name: "Save picture" }).focus();
  await page.keyboard.press("Enter");
  await page.waitForTimeout(1000);
  assert.deepEqual([more, await text(), await page.evaluate(() => document.activeElement.id)], [1, before, "keyboard"]);
  await page.keyboard.press("Escape");
  // Goes with tasks/20261225-212540-interrupt-discards-typed-input: until then Escape takes the shell's next key with it, this one.
  await page.keyboard.press("Backspace");
  assert.equal(await popup.count(), 1);
  await page.keyboard.press("Control+C");
  assert.equal(await status, 130);
  await popup.waitFor({ state: "detached" });

  // On a phone's width the picture and its buttons are within boot()'s element, and a tap closes it.
  await page.evaluate(() => Object.assign(document.querySelector("#terminal").style, { left: "0", top: "0", width: "390px", height: "700px" }));
  [status] = await showChart();
  assert.ok(await popup.evaluate(element => [...element.querySelectorAll("button, canvas")].every(part => {
    const { left, top, right, bottom } = part.getBoundingClientRect();
    return left >= 0 && top >= 0 && right <= 390 && bottom <= 700;
  })), "the picture and its buttons on a phone");
  await popup.getByRole("button", { name: "Close" }).click();
  assert.equal(await status, 1);
  await page.evaluate(() => document.querySelector("#terminal").removeAttribute("style"));
  await page.waitForTimeout(2000);

  // A program that takes its popup away under the user's press on Close shows no next one for two seconds.
  [status] = await showChart();
  await popup.getByRole("button", { name: "Close" }).hover();
  await page.mouse.down();
  await page.keyboard.press("Control+C");
  assert.equal(await status, 130);
  await popup.waitFor({ state: "detached" });
  assert.equal(await submit("html /home/dolly/chart.html"), 1);
  await page.mouse.up();
  await page.waitForTimeout(2000);

  // The embedding's page takes the picture: no popup, the program goes on, and what the user types in
  // the page's own control stays there. Its close() keeps the next one away, as Close does.
  await page.evaluate(() => {
    const own = Object.assign(document.createElement("input"), { id: "own" });
    document.body.append(own);
    document.querySelector("#terminal").addEventListener("dolly-picture", event => {
      event.preventDefault();
      own.focus();
      (globalThis.taken ??= []).push(event.detail);
    });
  });
  await run("html /home/dolly/chart.html > /tmp/fields && ! grep -q . /tmp/fields");
  assert.deepEqual(await page.evaluate(() => [taken.length, taken[0].alt, taken[0].canvas.width, document.activeElement.id]), [1, words, 1200, "own"]);
  assert.equal(await popup.count(), 0);
  await page.evaluate(() => taken[0].close());
  assert.equal(await submit("html /home/dolly/chart.html"), 1);
  assert.equal(await page.evaluate(() => taken.length), 1);
  await page.evaluate(() => { taken = null; document.querySelector("#own").remove(); });
  await page.waitForTimeout(2000);

  // A form's own constraints hold: an empty required field is not sent.
  [status] = await show("html < /home/dolly/question.html > /tmp/fields");
  await frame.getByRole("button", { name: "Send" }).click();
  await frame.locator("input").fill("forty two");
  await frame.getByRole("button", { name: "Send" }).click();
  assert.equal(await status, 0);
  await run(`test "$(cat /tmp/fields)" = 'answer=forty+two'`);
  // An answer over the module's 64 KiB is not sent: the page says why, outside the program's
  // frame, and the popup stays for a shorter one.
  [status] = await show("html < /home/dolly/question.html > /tmp/fields");
  await frame.locator("input").fill("x".repeat(70 * 1024));
  await frame.getByRole("button", { name: "Send" }).click();
  const notice = popup.locator(".html-popup-notice[role=alert]");
  await notice.waitFor();
  assert.match(await notice.textContent(), /64 KiB/);
  await frame.locator("input").fill("short");
  await frame.getByRole("button", { name: "Send" }).click();
  assert.equal(await status, 0);
  await run(`test "$(cat /tmp/fields)" = 'answer=short'`);
  // Ctrl+C on the popup's own button interrupts the program, and its popup goes with it.
  [status] = await show("html /home/dolly/question.html");
  await popup.getByRole("button", { name: "Close" }).focus();
  await page.keyboard.press("Control+C");
  assert.equal(await status, 130);
  assert.equal(await popup.count(), 0);
  // What is not a document of at most 1 MiB of UTF-8 is refused before it shows.
  assert.equal(await submit("printf '\\377' | html"), 2);
  assert.equal(await submit("awk 'BEGIN { s = \"x\"; while (length(s) <= 1048576) s = s s; printf \"%s\", s }' | html"), 2);
  assert.equal(await submit("html < /dev/null"), 2);
  assert.equal(await popup.count(), 0);

  // Closing is the program's status 1; for two seconds after it no popup shows.
  [status] = await show("html /home/dolly/question.html");
  await popup.getByRole("button", { name: "Close" }).click();
  assert.equal(await status, 1);
  assert.equal(await submit("html /home/dolly/question.html"), 1);
  await page.waitForTimeout(2000);
  [status] = await show("html /home/dolly/question.html");
  // Its keydown removes the frame, so the keyup goes to the page: Chromium never
  // acknowledges a keyup sent to the removed frame, and a press would wait for it.
  await frame.locator("input").focus();
  await page.keyboard.down("Escape");
  await popup.waitFor({ state: "detached" });
  await page.keyboard.up("Escape");
  assert.equal(await status, 1);

  assert.deepEqual(requests, [], `${name}: the popup reached the recorder`);
  assert.deepEqual(connections, [], `${name}: the popup connected to the recorder`);
});

// default declares no html@0: a session installs the package, amy has nena
// enable the module, and the popup answers.
await browserTest("html in default", { image: "default", browsers: ["chromium"], timeout: 300_000 }, async ({ open }) => {
  const { page, submit, text } = await open();
  const run = async command => assert.equal(await submit(command), 0, await text());
  await run("! grep -qx html@0 /etc/dolly/enabled 2> /dev/null && amy install html && grep -qx html@0 /etc/dolly/enabled");
  await run(`printf '%s\\n' '${question}' > /tmp/question.html`);
  const status = submit("html < /tmp/question.html > /tmp/fields");
  const frame = page.frameLocator("#html-popup iframe");
  await frame.locator("input").fill("in default");
  await frame.getByRole("button", { name: "Send" }).click();
  assert.equal(await status, 0);
  await run(`test "$(cat /tmp/fields)" = 'answer=in+default'`);
});
recorder.close();
