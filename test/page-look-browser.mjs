// What the page itself says can be read: in every dialog and question of the page, and on the page of saves, the words
// stand out from what is behind them (4.5 to 1, WCAG AA), and the main button's from its accent. On the site's
// page, on a page that sets no colours (black text on white, the browser's), and in an embedding's own light ones.
// Usage: node test/page-look-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { answerAsk, browserTest } from "./browser.mjs";

const page = colours => `<!doctype html><meta charset="utf-8"><title>One's own</title>
<main id="dolly" style="position:absolute;left:40px;top:40px;width:860px;height:600px;${colours}"></main><script type="module">
import { boot } from "/page/browser.mjs";
const { images } = await (await fetch("/dist/dolly-images.json")).json();
const needed = new Set([...images.find(({ image }) => image === "system").hostRequirements, "snapshot@0"]);
window.__dolly = await boot(document.querySelector("#dolly"), { images: location.origin, image: "system",
  modules: [...needed].map(name => new URL("/host/" + name.replace(/@.*/, "") + "/module.json", location.href).href) });
</script>`;
const light = "--dolly-background:rgb(250,248,240);--dolly-color:rgb(30,30,40);--dolly-accent:rgb(0,80,160)";
const own = { "/fixture/bare.html": page(""), "/fixture/light.html": page(light) };

// Each text's contrast with the first background behind it, as the browser paints both: { least, words }.
const contrast = selector => {
  const context = new OffscreenCanvas(1, 1).getContext("2d", { willReadFrequently: true });
  const over = (color, below) => {
    context.fillStyle = `rgb(${below.join(" ")})`; context.fillRect(0, 0, 1, 1);
    context.fillStyle = color; context.fillRect(0, 0, 1, 1);
    return [...context.getImageData(0, 0, 1, 1).data].slice(0, 3);
  };
  const behind = node => {
    const chain = [];
    for (let at = node; at; at = at.parentElement) chain.unshift(getComputedStyle(at).backgroundColor);
    return chain.reduce((below, color) => over(color, below), [255, 255, 255]);
  };
  const light = rgb => rgb.map(value => (value /= 255) <= 0.03928 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4)
    .reduce((sum, value, index) => sum + value * [0.2126, 0.7152, 0.0722][index], 0);
  const ratio = node => {
    const below = behind(node), [bright, dark] = [light(over(getComputedStyle(node).color, below)), light(below)].sort((a, b) => b - a);
    return (bright + 0.05) / (dark + 0.05);
  };
  const root = document.querySelector(selector);
  const said = [root, ...root.querySelectorAll("*")].filter(node => node.checkVisibility() &&
    (node.tagName === "INPUT" || [...node.childNodes].some(child => child.nodeType === 3 && child.data.trim())));
  const all = said.map(node => ({ words: (node.value || node.textContent).trim().slice(0, 40), ratio: Math.round(ratio(node) * 10) / 10 }));
  return { count: all.length, unreadable: all.filter(({ ratio }) => ratio < 4.5), least: Math.min(...all.map(({ ratio }) => ratio)) };
};

await browserTest("page look", { image: "system", timeout: 300_000, server: { handle: (request, response, path, headers) => {
  if (!own[path]) return false;
  response.writeHead(200, { ...headers, "content-type": "text/html" }).end(own[path]);
  return true;
} } }, async ({ name, browser, server }) => {
  const context = await browser.newContext();
  for (const [where, path] of [["site", "/system/"], ["bare", "/fixture/bare.html"], ["light", "/fixture/light.html"]]) {
    const tab = await context.newPage();
    tab.setDefaultTimeout(60_000);
    const readable = async (what, selector) => {
      if (process.env.DOLLY_SHOTS) await tab.screenshot({ path: `${process.env.DOLLY_SHOTS}/${name}-look-${where}-${what}.png` });
      const { count, unreadable, least } = await tab.evaluate(contrast, selector);
      console.log(`${name} ${where} ${what}: ${count} texts, least contrast ${least}`);
      assert.ok(count > 1, `${where} ${what} says nothing`);
      assert.deepEqual(unreadable, [], `${where} ${what}`);
    };
    await tab.goto(server.origin + path);
    await tab.waitForFunction(() => document.documentElement.dataset.dollyStatus === "ready");
    // The save: its dialog, what it says of a name that cannot be, and the question before one is replaced.
    await tab.locator("#keyboard").focus();
    await tab.keyboard.press("Control+Shift+S");
    await tab.locator("#session-dialog[open]").waitFor();
    await readable("save", "#session-dialog");
    if (where === "light") {
      assert.deepEqual(await tab.locator("#session-save").evaluate(node => [getComputedStyle(node).backgroundColor, getComputedStyle(node).color]),
        ["rgb(0, 80, 160)", "rgb(250, 248, 240)"], "the embedding's accent and background");
    }
    await assert.rejects(tab.evaluate(() => __dolly.saveSession("no such/name")));
    assert.equal(await tab.locator("#session-detail").getAttribute("data-state"), "failed");
    await readable("save-failed", "#session-dialog");
    await tab.locator("#session-close").click();
    const taken = `look-${where}`;
    assert.equal(await tab.evaluate(name => __dolly.saveSession(name), taken), taken);
    assert.equal(await tab.evaluate(name => __dolly.saveSession(name), `${taken}-2`), `${taken}-2`);
    const replaced = tab.evaluate(name => __dolly.saveSession(name), taken);
    await tab.locator(".dolly-ask[open]").waitFor();
    await readable("replace", ".dolly-ask");
    // A key meant for the program replaces nothing.
    await tab.keyboard.press("Enter");
    assert.equal(await replaced, null);
    // The file picker, and a program's question for a device.
    await tab.evaluate(async () => {
      const mount = document.querySelector(".dolly-terminal"), { chooseUploadFile } = await import("/host/upload/transport.mjs");
      const { answersOnlyWhenStill } = await import("/page/look.mjs");
      window.picking = new AbortController();
      // Without the page's guard there is no dialog, not an unguarded one.
      if (await chooseUploadFile(mount, picking).then(() => true, () => false) || document.querySelector("#file-upload")) throw new Error("a dialog without a guard");
      void chooseUploadFile(mount, picking, answersOnlyWhenStill);
    });
    await readable("upload", "#file-upload");
    await tab.evaluate(async () => {
      picking.abort();
      const { question } = await import("/page/question.mjs");
      question({ mount: document.querySelector(".dolly-terminal"), keyboard: document.querySelector("#keyboard") }, "microphone",
        "A program in this session asks to use the microphone.", () => {});
    });
    await readable("question", "#microphone-question");
    await tab.close();
  }
  const saves = await context.newPage();
  await saves.goto(`${server.origin}/sessions/`);
  await saves.waitForFunction(() => document.documentElement.dataset.sessionsStatus === "ready");
  const { unreadable, least } = await saves.evaluate(contrast, "main");
  console.log(`${name} saves: least contrast ${least}`);
  assert.deepEqual(unreadable, []);
  if (process.env.DOLLY_SHOTS) await saves.screenshot({ path: `${process.env.DOLLY_SHOTS}/${name}-look-saves.png` });
  const row = saves.locator("#sessions li").filter({ has: saves.getByText("look-bare", { exact: true }) });
  for (const [button, answer] of [["Delete", null], ["Rename", "look-renamed"]]) {
    await row.getByRole("button", { name: button }).click();
    await saves.locator(".dolly-ask[open]").waitFor();
    if (process.env.DOLLY_SHOTS) await saves.screenshot({ path: `${process.env.DOLLY_SHOTS}/${name}-look-${button}.png` });
    assert.deepEqual((await saves.evaluate(contrast, ".dolly-ask")).unreadable, [], button);
    await answerAsk(saves, answer);
  }
  await saves.getByText("look-renamed", { exact: true }).waitFor();
  assert.equal(await saves.locator("#sessions li").count(), 6);
  await context.close();
});
