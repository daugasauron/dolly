// Files dropped on the page are in /workspace afterwards, whole, under their own names or a numbered one, and the
// terminal shows nothing of it; a program that waits for a file gets the first. A folder, a drop in excess and a page
// without upload@0 are refused, and the browser never leaves the page for a file. Two Dollys on one page keep apart.
// Chrome gets the files as the desktop gives them, by CDP; Firefox, which has no such way, a drop event that carries
// files of the disk.
// Usage: node test/upload-drop-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { createHash, randomBytes } from "node:crypto";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { browserTest, composed, workbench } from "./browser.mjs";

const scratch = await mkdtemp(join(tmpdir(), "dolly-drop-test-"));
const file = async (name, bytes) => { await writeFile(join(scratch, name), bytes); return join(scratch, name); };
const large = randomBytes(72 * 1024 * 1024 + 12345), digest = bytes => createHash("sha256").update(bytes).digest("hex");
const report = await file("report; rm -rf $(HOME) 日本語.pdf", "the report\n"), one = await file("one.txt", "one\n"),
  two = await file("two.txt", "two\n"), empty = await file("empty", ""), big = await file("big.bin", large);
await mkdir(join(scratch, "folder"));

async function dropper(name, page) {
  if (name === "chromium") {
    const client = await page.context().newCDPSession(page);
    const send = (type, [x, y], files) => client.send("Input.dispatchDragEvent", { type, x, y, data: { items: [], files, dragOperationsMask: 1 } });
    const over = async (at, files) => { await send("dragEnter", at, files); await send("dragOver", at, files); };
    return { over, async drop(at, files) {
      await over(at, files);
      // Where the page refuses, Chrome drops nothing and never answers this.
      await Promise.race([send("drop", at, files), page.waitForTimeout(3000)]);
    } };
  }
  const hand = async (at, files, types) => {
    await page.evaluate(() => document.body.append(Object.assign(document.createElement("input"), { type: "file", multiple: true, id: "hand" })));
    await page.setInputFiles("#hand", files);
    await page.evaluate(([[x, y], types]) => {
      const data = new DataTransfer(), hand = document.querySelector("#hand");
      for (const file of hand.files) data.items.add(file);
      hand.remove();
      let from = document, target = document.elementFromPoint(x, y);
      if (target.tagName === "IFRAME") {
        const { left, top } = target.getBoundingClientRect();
        from = target.contentDocument; target = from.elementFromPoint(x - left, y - top);
      }
      for (const type of types) target.dispatchEvent(new from.defaultView.DragEvent(type, { dataTransfer: data, bubbles: true, cancelable: true }));
    }, [at, types]);
  };
  return { over: (at, files) => hand(at, files, ["dragenter", "dragover"]), drop: (at, files) => hand(at, files, ["dragenter", "dragover", "drop"]) };
}

try {
  await browserTest("upload drop", { image: "system", timeout: 400_000, server: { handle: (request, response, path, headers) => {
    if (path !== "/fixture/two.html") return false;
    response.writeHead(200, { ...headers, "content-type": "text/html" }).end(`<!doctype html><title>Two</title>
      <iframe src="/default/" style="position:fixed;left:0;top:0;width:500px;height:500px"></iframe>
      <iframe src="/default/" style="position:fixed;left:600px;top:0;width:500px;height:500px"></iframe>`);
    return true;
  } } }, async ({ name, browser, open }) => {
    const { page, submit } = await open(await workbench());
    const { over, drop } = await dropper(name, page), at = [300, 300], address = page.url();
    const said = text => page.locator("#dropped-files li").filter({ hasText: text }).first().waitFor({ timeout: 60_000 });
    const arrived = file => said(new RegExp(`${file.replace(/[()]/g, "\\$&")}( and \\d+ more are| is) in /workspace`));
    const idle = () => page.waitForFunction(() => !document.querySelector("#dropped-files progress"));
    const shot = what => process.env.DOLLY_SHOTS ? page.screenshot({ path: `${process.env.DOLLY_SHOTS}/${name}-drop-${what}.png` }) : undefined;
    const screen = async () => {
      const text = await page.evaluate(() => __dolly.visibleTerminalText());
      await page.mouse.click(600, 600); // Reading it selects it.
      return text;
    };

    // Nobody asked: the sign, the file, its place; the terminal as it was.
    assert.equal(await submit("clear; echo before"), 0);
    const before = await screen();
    await over(at, [report]);
    await page.locator("#drop-sign:popover-open").waitFor();
    assert.match(await page.locator("#drop-sign").textContent(), /\/workspace/);
    await shot("sign");
    await drop(at, [report]);
    await arrived("日本語.pdf");
    await page.locator("#drop-sign:popover-open").waitFor({ state: "detached" });
    await shot("in");
    assert.equal(await screen(), before, "the drop wrote to the terminal");
    assert.equal(await page.evaluate(() => document.activeElement.id), "keyboard");
    assert.equal(await submit("test \"$(cat '/workspace/report; rm -rf $(HOME) 日本語.pdf')\" = 'the report'"), 0);

    // The same name again, several at once, an empty one.
    await drop(at, [one, two, empty]);
    await arrived("empty");
    await drop(at, [one]);
    await arrived("one (1).txt");
    assert.equal(await submit("cmp /workspace/one.txt '/workspace/one (1).txt' && grep -qx two /workspace/two.txt && test -f /workspace/empty && test ! -s /workspace/empty"), 0);

    // A program is waiting for a file: the drop is its answer, and what is over goes the usual way.
    const waiting = submit("upload /tmp/given");
    await page.locator("#file-upload[open]").waitFor();
    await over(at, [one, two]);
    await page.locator("#drop-sign:popover-open").waitFor();
    assert.doesNotMatch(await page.locator("#drop-sign").textContent(), /workspace/);
    await shot("asked");
    await drop(at, [one, two]);
    assert.equal(await waiting, 0);
    await arrived("two (1).txt");
    assert.equal(await submit("grep -qx one /tmp/given"), 0);

    // A huge one, cancelled and then whole.
    await drop(at, [big, one]);
    await page.waitForFunction(() => document.querySelector("#dropped-files progress")?.value > 0);
    await shot("progress");
    await page.locator("#dropped-files").getByRole("button", { name: "Cancel" }).click();
    await said("big.bin was cancelled");
    await idle();
    assert.equal(await submit("test ! -e /workspace/big.bin && test ! -e '/workspace/one (2).txt' && test -z \"$(find /tmp -name 'dolly-upload-*')\""), 0);
    await drop(at, [big]);
    await arrived("big.bin");
    assert.equal(await submit(`test "$(sha256sum /workspace/big.bin | cut -d ' ' -f 1)" = ${digest(large)} && rm /workspace/big.bin`), 0);

    // Refused, each with a sentence: a folder, more than a hundred, and a drop where the directory is gone.
    if (name === "chromium") { await drop(at, [join(scratch, "folder"), one]); await said("folder is a folder"); await arrived("one (2).txt"); }
    await drop(at, Array.from({ length: 101 }, () => one));
    await said("More than 100 files at once");
    await idle();
    assert.equal(await submit("cd / && mv /workspace /elsewhere"), 0);
    await drop(at, [two]);
    await said("two.txt was not");
    await shot("refused");
    assert.equal(await submit("test ! -e /workspace && mv /elsewhere /workspace && cd /workspace"), 0);
    // An image whose command is gone: said, and nothing waits.
    assert.equal(await submit("mv /bin/upload /bin/upload-kept"), 0);
    await drop(at, [empty]);
    await said("empty was not taken");
    await idle();
    assert.equal(await submit("mv /bin/upload-kept /bin/upload"), 0);
    assert.equal(page.url(), address);
    await page.close();

    // A page without upload@0 stays where it is, and shows no sign.
    const without = await open(await composed(["display", "input"], [], { base: "system-tools" })), place = without.page.url();
    await (await dropper(name, without.page)).drop(at, [one]);
    await without.page.waitForTimeout(500);
    assert.equal(without.page.url(), place);
    assert.equal(await without.page.evaluate(() => typeof __dolly.submit), "function");
    assert.equal(await without.page.locator("#drop-sign").count(), 0);
    await without.page.close();

    // Two on one page: the one under the pointer takes it.
    const both = await browser.newPage({ viewport: { width: 1200, height: 600 } });
    await both.goto(new URL("/fixture/two.html", address).href);
    const frames = both.frames().slice(1);
    for (const frame of frames) await frame.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready", null, { timeout: 120_000 });
    await (await dropper(name, both)).drop([800, 200], [two]);
    const holds = [];
    await both.waitForFunction(() => [...document.querySelectorAll("iframe")].some(({ contentDocument }) => /is in/.test(contentDocument.querySelector("#dropped-files")?.textContent)));
    for (const element of await both.locator("iframe").elementHandles()) {
      holds.push(await (await element.contentFrame()).evaluate(() => __dolly.submit("test -e /workspace/two.txt")));
    }
    assert.deepEqual(holds.map(status => status === 0), [false, true]);
  });
} finally {
  await rm(scratch, { recursive: true, force: true });
}
