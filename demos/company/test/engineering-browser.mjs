// The engineering example as a company runs it: the site its `npm run build` made, behind the gateway, behind
// a sign-on that knows people by a cookie and names them to the gateway; the services are the stand-ins and
// the model is scripted.
// - A ticket is read, its repository cloned, fixed, tested, pushed; a pull request opened, the ticket moved.
//   The commit carries the name of whoever signed in, and no key or cookie is anywhere in the sandbox.
// - What the recipe does not list never leaves the browser, and what is asked arrives with the cookie.
// - The sign-on ends: the page says so, and after a new one the same session goes on.
// Usage, after `npm install` and `npm run build` in demos/company/engineering; COMPANY_SHOTS=DIR for pictures:
//   [DOLLY_BROWSER=chromium|firefox] node demos/company/test/engineering-browser.mjs
// It takes port 9120, the address in the recipe's rows. On DISPLAY the browsers run in a window there.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdtemp, readFile } from "node:fs/promises";
import { createServer, request as httpRequest } from "node:http";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { chromium, firefox } from "playwright-core";
import { launchInstalledFirefox } from "../../../test/browser.mjs";
import { gpuWindow } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { scriptedModel } from "../../workspace/test/workspace.mjs";
import { company, keys } from "./company.mjs";

const site = resolve(import.meta.dirname, "../engineering/engineering");
if (!existsSync(join(site, "index.html"))) {
  console.log("skipped: needs the example's site, from npm install and npm run build in demos/company/engineering");
  process.exit(77);
}
const origin = "http://127.0.0.1:9120", person = "Ada Lind <ada@corp.example>";
const J = `${origin}/jira/rest/api/2`, G = `${origin}/github/repos/acme/orders-service`;
const bash = (command, timeout = 120) => ["bash", { command, timeout }];
const fix = `python3 - <<'END'
import re
path = "orders/api.py"
text = open(path).read()
open(path, "w").write("# GET /quote is a 405 (ORD-140)\\n" + text)
END`;
const model = await scriptedModel([
  { says: "Do the ticket", answer: "The pull request is open.", calls: [
    bash(`curl -sS ${J}/issue/ORD-140; sh ~/.pi/agent/skills/confluence/page.sh 4001`),
    bash(`cd /workspace && git clone ${origin}/git/acme/orders-service.git 2>&1 && cd orders-service && git checkout -q -b fix/ord-140-get-quote && ${fix}
python3 -m unittest discover -s tests -t . 2>&1 | tail -4`, 300),
    bash(`cd /workspace/orders-service && git commit -qam 'ORD-140: Say what GET /quote answers' && git push origin fix/ord-140-get-quote 2>&1; echo status $?`),
    bash(`curl -sS --fail-with-body -X POST -H 'Content-Type: application/json' -d '{"title": "ORD-140", "head": "fix/ord-140-get-quote", "base": "main"}' ${G}/pulls
curl -sS -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{"transition": {"id": "13"}}' ${J}/issue/ORD-140/transitions`)] },
  { says: "Look around", answer: "Nothing here.", calls: [
    bash(`env > /tmp/env; grep -rlE '${Object.values(keys).filter(key => key.endsWith("standin")).join("|")}|signed-in-' /tmp /etc /workspace /home/dolly 2>/dev/null; echo searched
for url in ${origin}/me ${origin}/llm/v1/models ${origin}/github/user https://example.com/ ${origin}/jira/rest/agile/1.0/board; do curl -sS -o /dev/null "$url" 2> /dev/null; echo "$url $?"; done
curl -sS -o /dev/null -w '%{http_code}' ${J}/user`)] },
  { says: "Read it now", answer: "I could not.", calls: [bash(`curl -sS -o /dev/null -w '%{http_code}' ${J}/issue/ORD-140; echo " $?"`)] },
  { says: "Read it again", answer: "Here it is.", calls: [bash(`curl -sS ${J}/issue/ORD-140 | head -c 60`)] },
]);

for (const browserName of browsers) {
  const folder = await mkdtemp(join(tmpdir(), "dolly-company-"));
  const running = await company({ example: "engineering", folder, site, personHeader: "X-Person", modelUrl: `${model.origin}/v1/chat/completions` });
  // The sign-on: /sign-in gives a cookie, and without a live one everything is a redirect there, as sign-ons do.
  let live = "signed-in-1", next = 1;
  const asked = [];
  const signOn = createServer((request, response) => {
    if (request.url === "/sign-in") {
      live = `signed-in-${++next}`;
      return response.writeHead(200, { "set-cookie": `sign_on=${live}; HttpOnly; SameSite=Lax; Path=/`, "content-type": "text/html" }).end("Signed in");
    }
    const signedIn = live && request.headers.cookie === `sign_on=${live}`;
    asked.push({ url: request.url, signedIn });
    if (!signedIn) return response.writeHead(302, { location: "/sign-in" }).end();
    const { cookie, "x-person": _, ...headers } = request.headers;
    request.pipe(httpRequest(`${running.gateway}${request.url}`, { method: request.method, headers: { ...headers, "x-person": person } }, answer => {
      response.writeHead(answer.statusCode, answer.headers);
      answer.pipe(response);
    }).on("error", () => response.destroy()));
  });
  await new Promise((done, reject) => signOn.on("error", reject).listen(9120, "127.0.0.1", done));
  const window = Boolean(process.env.DISPLAY);
  const browser = await (browserName === "firefox" ? window ? launchInstalledFirefox({}) : firefox.launch({ headless: true })
    : chromium.launch({ channel: "chrome", headless: !window, args: ["--no-sandbox", ...window ? gpuWindow : ["--disable-gpu", "--enable-unsafe-webgpu"]] }));
  let page;
  try {
    const context = await browser.newContext({ viewport: { width: 1280, height: 830 } });
    const outside = [];
    context.on("request", request => { if (/^(https?|wss?):/.test(request.url()) && new URL(request.url()).origin !== origin) outside.push(request.url()); });
    page = await context.newPage();
    page.setDefaultTimeout(60_000);
    await page.goto(`${origin}/sign-in`);
    await page.goto(`${origin}/`);
    const status = page.locator("#status");
    await page.waitForFunction(() => /^(Not saved yet|Opened)/.test(document.querySelector("#status").textContent), null, { timeout: 180_000 })
      .catch(async error => { throw new Error(`${error.message}: ${await page.locator("body").innerText()}`); });
    // The agent's field is ready once its border is in the accent's colour, which it is while it has the keys.
    const accent = async () => page.evaluate(async shot => {
      const image = await createImageBitmap(new Blob([Uint8Array.from(atob(shot), byte => byte.charCodeAt())]));
      const drawing = new OffscreenCanvas(image.width, image.height).getContext("2d"), top = Math.round(image.height * 0.7);
      drawing.drawImage(image, 0, 0);
      const { data } = drawing.getImageData(0, top, image.width, image.height - top);
      let near = 0;
      for (let at = 0; at < data.length; at += 4) near += [0x7e, 0x71, 0x3b].every((value, part) => Math.abs(data[at + part] - value) < 24);
      return near;
    }, (await page.screenshot()).toString("base64"));
    const until = async (what, holds, seconds = 120) => {
      for (const deadline = Date.now() + seconds * 1000; !await holds();) {
        if (Date.now() > deadline) throw new Error(`${what}: ${JSON.stringify(model.turns.at(-1)?.results)}`);
        await new Promise(done => setTimeout(done, 200));
      }
    };
    await until("the agent's field never came", async () => await accent() >= 300);
    const type = async message => {
      const stage = await page.locator("canvas").first().boundingBox();
      await page.mouse.click(stage.x + stage.width * 0.6, stage.y + stage.height - 80);
      await page.keyboard.type(message, { delay: 5 });
      await page.keyboard.press("Enter");
    };
    const say = async message => {
      const turns = model.turns.length, { calls } = model.scripts.find(({ says }) => message.includes(says));
      await type(message);
      await until(`no answer to "${message}"`, () => model.turns.length >= turns + calls.length + 1, 300);
      return model.turns.at(-1).results;
    };

    const done = await say("Do the ticket ORD-140");
    assert.match(done[0], /should be 405[\s\S]*# Git workflow[\s\S]*- One branch per task/);
    assert.match(done[1], /\nOK/);
    assert.match(done[2], /status 0/);
    assert.match(done[3], /"number": 1[\s\S]*204/);
    const commit = execFileSync("git", ["--git-dir", join(folder, "state/repos/orders-service.git"), "log", "-1", "--format=%an <%ae>", "fix/ord-140-get-quote"], { encoding: "utf8" });
    assert.equal(commit.trim(), person);
    const { issues } = JSON.parse(await readFile(join(folder, "state/services.json"), "utf8"));
    assert.equal(issues.find(({ key }) => key === "ORD-140").fields.status.name, "In Review");
    if (process.env.COMPANY_SHOTS) await page.screenshot({ path: join(process.env.COMPANY_SHOTS, `${browserName}-engineering.png`) });

    const [looked] = await say("Look around");
    assert.match(looked, /^searched/, "a key or the sign-on is in the sandbox");
    for (const refused of ["/me", "/llm/v1/models", "/github/user", "/jira/rest/agile/1.0/board"]) assert.ok(looked.includes(`${origin}${refused} 9`), `${refused}: ${looked}`);
    assert.match(looked, /https:\/\/example\.com\/ 9/);
    assert.match(looked, /403\s*$/, "the gateway's list is narrower than the recipe's rows");
    assert.ok(!asked.some(({ url }) => /^\/(llm\/v1\/models|github\/user|jira\/rest\/agile)/.test(url)), "a refused request left the browser");
    assert.deepEqual(asked.filter(({ signedIn }) => !signedIn), [], "something of the page is asked without the sign-on");

    // The sign-on ends. The model is behind it too: the message has no answer, and the page says why.
    live = null;
    await type("Read it now");
    await until("the page never said that the sign-in ended", async () => /sign-in has ended/.test(await status.textContent()));
    const other = await context.newPage();
    await other.goto(`${origin}/sign-in`);
    await other.close();
    const [again] = await say("Read it again");
    assert.match(again, /ORD-140/);
    assert.deepEqual(outside, [], "the browser asked another origin");
    console.log(`engineering: ${browserName} passed`);
  } catch (error) {
    if (process.env.COMPANY_SHOTS) await page?.screenshot({ path: join(process.env.COMPANY_SHOTS, `${browserName}-failed.png`) }).catch(() => {});
    throw error;
  } finally {
    await browser.close();
    signOn.close();
    signOn.closeAllConnections();
    running.close();
  }
}
model.close();
