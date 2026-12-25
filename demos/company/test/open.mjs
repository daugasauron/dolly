// An example's built site as a company's person has it in BROWSER: behind its gateway, behind a sign-on that
// knows people by a cookie and names them to the gateway, on port 9120, the address in the recipes' rows.
import { existsSync } from "node:fs";
import { mkdtemp, rm } from "node:fs/promises";
import { createServer, request as httpRequest } from "node:http";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { chromium } from "playwright-core";
import { launchHeadlessFirefox, launchInstalledFirefox } from "../../../test/browser.mjs";
import { gpuWindow } from "../../browser.mjs";
import { company, freePort } from "./company.mjs";

const here = resolve(import.meta.dirname, "..");
export const built = example => existsSync(join(here, example, example, "index.html"));
export const origin = "http://localhost:9120", person = "Ada Lind <ada@corp.example>";

export async function openWorkspace(browserName, example, model, { viewport = { width: 1280, height: 830 }, chromeArguments = [] } = {}) {
  const folder = await mkdtemp(join(tmpdir(), "dolly-company-"));
  const running = await company({ example, folder, site: join(here, example, example), port: await freePort(), personHeader: "X-Person",
    modelUrl: `${model.origin}/v1/chat/completions` });
  // The sign-on: /sign-in gives a cookie, and without a live one everything is a redirect there, as sign-ons do.
  let live = null, next = 0;
  const asked = [], outside = [];
  const signOn = createServer((request, response) => {
    if (request.url === "/sign-in") {
      live = `signed-in-${++next}`;
      return response.writeHead(200, { "set-cookie": `sign_on=${live}; HttpOnly; SameSite=Lax; Path=/`, "content-type": "text/html" }).end("Signed in");
    }
    const signedIn = live !== null && (request.headers.cookie ?? "").split("; ").includes(`sign_on=${live}`);
    const entry = { url: request.url, signedIn };
    asked.push(entry);
    if (!signedIn) return response.writeHead(302, { location: "/sign-in" }).end();
    const { cookie, "x-person": _, ...headers } = request.headers;
    request.pipe(httpRequest(`${running.gateway}${request.url}`, { method: request.method, headers: { ...headers, "x-person": person } }, answer => {
      entry.cleared = answer.headers["clear-site-data"];
      response.writeHead(answer.statusCode, answer.headers);
      answer.pipe(response);
    }).on("error", () => response.destroy()));
  });
  let browser, context;
  const close = async () => {
    await context?.close();
    await browser?.close();
    signOn.close();
    signOn.closeAllConnections();
    await running.close();
    await rm(folder, { recursive: true, force: true });
  };
  try {
    await new Promise((done, reject) => signOn.on("error", reject).listen(9120, "127.0.0.1", done));
    const window = Boolean(process.env.DISPLAY);
    if (browserName === "firefox") browser = await (window ? launchInstalledFirefox() : launchHeadlessFirefox());
    // Chrome with a profile on disk, as a person has: its private contexts keep a save in memory alone, and lose one
    // now and then whose page closes as soon as it is saved ("network error" as it opens).
    context = await (browser ? browser.newContext({ viewport })
      : chromium.launchPersistentContext(join(folder, "profile"), { channel: "chrome", headless: !window, viewport,
        args: ["--no-sandbox", ...window ? gpuWindow : ["--disable-gpu", "--enable-unsafe-webgpu"], ...chromeArguments] }));
    context.setDefaultTimeout(60_000);
    let page = context.pages()[0] ?? await context.newPage(), status = page.locator("#status");
    context.on("request", request => { if (/^(https?|wss?):/.test(request.url()) && new URL(request.url()).origin !== origin) outside.push(request.url()); });
    await page.goto(`${origin}/sign-in`);
    const until = async (what, holds, seconds = 120) => {
      for (const deadline = Date.now() + seconds * 1000; !await holds();) {
        if (Date.now() > deadline) throw new Error(`${what}; the page says "${await status.textContent().catch(() => "nothing")}", the last commands printed ${JSON.stringify(model.turns.at(-1)?.results)}`);
        await new Promise(done => setTimeout(done, 200));
      }
    };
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
    // A program opened beside the conversation leaves it the left half.
    let beside = false;
    const type = async (message, delay = 5) => {
      const stage = await page.locator("canvas").first().boundingBox();
      await page.mouse.click(stage.x + stage.width * (beside ? 0.25 : 0.6), stage.y + stage.height - 80);
      await page.keyboard.type(message, { delay });
      await page.keyboard.press("Enter");
    };
    // The tab closed and a new one opened, as the next morning.
    const renew = async () => {
      const before = page;
      page = await context.newPage();
      await before.close();
      beside = false;
      status = page.locator("#status");
    };
    const ready = () => until("the agent's field never came", async () => await accent() >= 300);
    return { get page() { return page; }, get status() { return status; }, context, folder, asked, outside, until, type, renew, ready, close,
      endSignOn() { live = null; },
      async open() {
        await page.goto(`${origin}/`);
        await until("the page never started", async () => /Not saved yet|Nothing here is kept/.test(await status.textContent()), 180);
        await ready();
      },
      // Save by the page's button and the address opened again in a new tab.
      async reopen() {
        await page.locator("#save").click();
        await until("the save never ended", async () => /Saved at/.test(await status.textContent()), 180);
        await renew();
        await page.goto(`${origin}/`);
        await until("the save never opened", async () => /Opened what you saved/.test(await status.textContent()), 180);
        await ready();
      },
      // What the commands of the script MESSAGE starts printed, once the model has given its answer.
      async say(message, delay) {
        const turns = model.turns.length, { calls } = model.scripts.find(({ says }) => message.includes(says));
        await type(message, delay);
        await until(`no answer to "${message}"`, () => model.turns.length >= turns + calls.length + 1, 300);
        beside ||= calls.some(([tool]) => tool === "open_program");
        return model.turns.at(-1).results;
      } };
  } catch (error) {
    await close();
    throw error;
  }
}
