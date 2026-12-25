// A browser whose own setting refuses the site all cookies and site data: Chrome's "block all", Firefox's
// cookieBehavior 2. Images start and install packages, nothing is kept; what needs storage says so in words.
// Usage: node test/refused-storage-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { chromium, firefox } from "playwright-core";
import { startBrowserServer } from "./browser-server.mjs";

const projectDir = new URL("..", import.meta.url).pathname;
const refused = /this browser keeps nothing for this site: its setting for cookies and site data refuses it/;
const names = process.argv.length > 2 ? process.argv.slice(2) : ["chromium", "firefox"];
const server = await startBrowserServer(projectDir, "default", { handle: async (request, response, path, headers) => {
  if (path === "/plain" || path.startsWith("/plain/")) { // The site as a host without isolation headers gives it.
    const file = await fetch(new URL(path.slice("/plain".length), server.origin));
    response.writeHead(file.status, { "content-type": file.headers.get("content-type") ?? "" }).end(Buffer.from(await file.arrayBuffer()));
    return true;
  }
  return false;
} });
for (const name of names) {
  const profile = await mkdtemp(join(existsSync("/dev/shm") ? "/dev/shm" : tmpdir(), "dolly-refused-"));
  await mkdir(join(profile, "Default"));
  await writeFile(join(profile, "Default/Preferences"), JSON.stringify({ profile: { default_content_setting_values: { cookies: 2 } } }));
  const context = await (name === "chromium"
    ? chromium.launchPersistentContext(profile, { channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"] })
    : firefox.launchPersistentContext(profile, { headless: true, firefoxUserPrefs: { "network.cookie.cookieBehavior": 2 } }));
  try {
    const page = await context.newPage();
    page.setDefaultTimeout(60_000);
    const ended = async path => {
      await page.goto(new URL(path, server.origin).href);
      await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus));
      return page.evaluate(() => [document.documentElement.dataset.dollyStatus, document.querySelector("#bootstrap-log")?.textContent].join(" "));
    };
    assert.match(await ended("/default/"), /^ready/);
    assert.equal(await page.evaluate(() => { try { return sessionStorage.length; } catch (error) { return error.name; } }), "SecurityError");
    await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "the shell"));
    assert.equal(await page.evaluate(() => __dolly.submit("amy install less && less --version > /workspace/kept")), 0);
    assert.match(await page.evaluate(() => __dolly.saveSession("kept").then(String, error => error.message)), refused);
    assert.match(await page.locator("body").innerText(), refused);
    assert.equal(await page.evaluate(() => __dolly.submit("test -s /workspace/kept")), 0, "the session goes on after a save that failed");

    assert.match(await ended("/session/?name=kept"), refused);
    await page.goto(new URL("/sessions/", server.origin).href);
    await page.locator("#status").filter({ hasText: refused }).waitFor();
    await page.goto(new URL("/custom/", server.origin).href);
    await page.locator("#status").filter({ hasText: refused }).waitFor();
    assert.match(await page.locator("#source").inputValue(), /^DOLLY 8\n/);
    assert.match(await ended("/custom/run/"), refused);
    assert.match(await ended("/plain/default/"), refused);
    console.log(`refused storage: ${name} passed`);
  } finally {
    await context.close();
    await rm(profile, { recursive: true, force: true });
  }
}
await server.close();
process.exit(0);
