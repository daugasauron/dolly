// How each of home's tiles opens on cher, measured: not a pass/fail test. In Chrome with the GPU's
// adapter, a window on DISPLAY, on a desktop's page (a click) and a phone's (Pixel 7, a finger's tap):
// for each tile a page of its own (nothing kept from another tile), the tile pressed, and the
// seconds until it shows: a window of cher's that was not there (its title from /dev/win/*/ctl; for
// an X client, its own window on the X server; for a terminal's program, that program running) or
// gpu@0's frames (a program that takes the page); with the MiB fetched meanwhile. Then its
// programs ended and the tile pressed again, timed. A tile that fails gives home's reason. Prints a
// line of JSON a tile as it goes, then a Markdown table.
// Usage: DISPLAY=:N node demos/landing/test/apps-measure.mjs [desktop|phone ...] [NAME ...]
import { writeFileSync } from "node:fs";
import { loadavg } from "node:os";
import { devices } from "playwright-core";
import { delay, demoTest } from "../../browser.mjs";
import { phone } from "../../../test/browser.mjs";
import { arrive, fetched, home, mebibytes, openTile, parseTiles, seconds, shell, until } from "./landing.mjs";

const devicesAsked = process.argv.slice(2).filter(word => ["desktop", "phone"].includes(word));
const namesAsked = process.argv.slice(2).filter(word => !["desktop", "phone"].includes(word));
// Too large to fetch for a measurement (MiB of packs): kept as tiles, listed as not measured.
const unmeasured = { "Xonotic": 900, "0 A.D.": 1801, "Lean": 768 };
const shots = process.env.LANDING_SHOTS;

// Each tile's package, name and how it runs (/usr/share/landing/apps), read from the image itself.
async function catalog(page) {
  const { output } = await shell(page, "cat /usr/share/landing/first /usr/share/amy-categories/categories; echo '%%'; cat /usr/share/landing/apps");
  const [lists, apps] = output.split("%%\n");
  const names = new Map();
  for (const line of lists.split("\n")) {
    const [package_, name] = line.split("|").map(field => field?.trim());
    if (name && !names.has(package_)) names.set(package_, name);
  }
  const tiles = [];
  for (const line of apps.split("\n")) {
    const [package_, install, megabytes, kind, command] = line.split("|").map(field => field?.trim());
    if (!command || !names.has(package_)) continue;
    const how = kind === "page" ? "page" : /\/run x /.test(command) ? "X" : /\/run (term|shell)\b/.test(command) ? "terminal" : "native";
    tiles.push({ package: package_, name: names.get(package_), install, megabytes: Number(megabytes), kind, command, how });
  }
  return tiles;
}

// home's tiles and cher's windows (ID W H FILL CURSOR SURFACE TITLE a line), in one shell.
async function look(page) {
  const { output } = await shell(page, "cat /tmp/landing/home; echo '%%'; cat /dev/win/*/ctl 2> /dev/null");
  const [tiles, windows] = output.split("%%\n");
  return {
    tiles: parseTiles(tiles),
    windows: windows.split("\n").filter(Boolean).map(line => {
      const [id, , , , , , ...title] = line.split(" ");
      return { id, title: title.join(" ") };
    }),
  };
}

// The processes under home, the bar and the console's shell aside: what its tiles started.
async function tileProcesses(page) {
  const lines = (await shell(page, "cat /proc/processes")).output.trim().split("\n").map(line => {
    const [pid, parent, , ...argv] = line.split(" ");
    return { pid: Number(pid), parent: Number(parent), argv };
  });
  const homes = lines.filter(process => process.argv[0]?.split("/").pop() === "home").map(process => process.pid);
  const under = new Set();
  for (let grew = true; grew;) {
    grew = false;
    for (const process of lines) {
      if ((homes.includes(process.parent) || under.has(process.parent)) && !under.has(process.pid)) under.add(process.pid), grew = true;
    }
  }
  return { under: [...under], lines };
}

// Everything a tile started, ended at once; then its tile ready again and its window gone.
async function endTiles(page, name) {
  const { under } = await tileProcesses(page);
  if (under.length) await shell(page, `kill -9 ${under.join(" ")} 2> /dev/null; true`);
  await until(`${name} ended`, async () => {
    const { tiles, windows } = await look(page);
    return (!name || ["ready", "failed"].includes(tiles[name]?.state)) && windows.every(({ title }) => ["home", "bar"].includes(title));
  }, 30_000);
  await page.waitForFunction(() => !__dolly.gpu?.active, undefined, { timeout: 30_000, polling: 50 }).catch(() => {});
}

// The tile pressed, then the seconds to the first sign that it shows, and what showed.
async function openOnce(page, box, tile, fingers, server, timeout) {
  const before = await look(page), seen = new Set(before.windows.map(({ id }) => id));
  const drawn = await page.evaluate(() => __dolly.gpu?.stats?.frames ?? 0), bytes = fetched(server).all, asked = Date.now();
  await openTile(page, box, tile.name, fingers);
  // A program that takes the page and draws it on the CPU shows as the display's frames, counted
  // from its tile's open (home draws its fetch before).
  const sequence = () => page.evaluate(() => Number(document.documentElement.dataset.frameSequence));
  let opened;
  const shown = await until(`${tile.name} shown`, async () => {
    if (await page.evaluate(drawn => !!__dolly.gpu?.active && (__dolly.gpu.stats?.frames ?? 0) > drawn, drawn)) return { by: "gpu@0" };
    const { tiles, windows } = await look(page);
    if (tiles[tile.name]?.state === "failed") return { failed: tiles[tile.name].why || "failed" };
    const window = windows.find(({ id, title }) => !seen.has(id) && !["home", "bar"].includes(title));
    if (window) return { by: "window", title: window.title };
    if (tile.how === "page" && tiles[tile.name]?.state === "open") opened ??= await sequence();
    return opened !== undefined && await sequence() > opened + 10 && { by: "display@0" };
  }, timeout).catch(async error => ({ failed: `${error.message}; ${JSON.stringify((await look(page).catch(() => ({ tiles: {} }))).tiles[tile.name])}` }));
  if (shown.failed) return { ...shown, seconds: seconds(Date.now() - asked) };
  // An X client's window on its server; a terminal's program running.
  const program = tile.how === "terminal" && tile.command.match(/ term (\S+)/)?.[1];
  const ready = tile.how === "X" ? () => shell(page, "for socket in /tmp/.X11-unix/X*; do DISPLAY=:${socket##*X} xdotool search --onlyvisible --name . 2> /dev/null; DISPLAY=:${socket##*X} xdotool search --onlyvisible --class . 2> /dev/null; done").then(({ output }) => output.trim())
    : program && program !== "slop" ? () => tileProcesses(page).then(({ under, lines }) =>
      // The program itself, or an interpreter running it: not the commands that start it.
      lines.some(process => under.includes(process.pid) && process.argv[1] !== "-c" && !process.argv.includes("/usr/share/landing/run") &&
        process.argv.some(word => word.split("/").pop().startsWith(program))))
    : null;
  if (ready) {
    const known = await until(`${tile.name}'s program`, ready, 120_000).then(() => true, () => false);
    if (!known) shown.note = tile.how === "X" ? "no X client window" : `${program} never ran`;
  }
  // The host's 1-minute load beside the time: a number taken under load is a bound, not the rule.
  return { ...shown, seconds: seconds(Date.now() - asked), fetched: mebibytes(fetched(server).all - bytes), load: loadavg()[0].toFixed(1) };
}

const results = [];
await demoTest("the landing's tiles, measured", { image: "landing", webgpu: "window", browser: process.env.DOLLY_BROWSER ?? "chromium",
  timeout: 6 * 3600_000 }, async ({ server, open }) => {
  let list;
  for (const device of devicesAsked.length ? devicesAsked : ["desktop", "phone"]) {
    const context = device === "phone" ? { device: devices["Pixel 7"] } : { viewport: { width: 1600, height: 900 } };
    for (let index = 0; list === undefined || index < list.length; index++) {
      const started = Date.now();
      const { page } = await open({ prompt: null, ...context });
      const result = { device, name: list?.[index].name, how: list?.[index].how };
      try {
        const { box, homeTab } = await arrive(page, started, server);
        list ??= (await catalog(page)).filter(tile => !namesAsked.length || namesAsked.includes(tile.name));
        const tile = list[index];
        if (!tile) break;
        Object.assign(result, { name: tile.name, how: tile.how });
        if (unmeasured[tile.name]) {
          Object.assign(result, { skipped: `not measured: ${unmeasured[tile.name]} MiB` });
          continue;
        }
        // The Terminal arrive() opened, ended: home's tiles start nothing else.
        await endTiles(page, "Terminal");
        await home(page, homeTab);
        const fingers = device === "phone" ? await phone("chromium", page) : null;
        result.first = await openOnce(page, box, tile, fingers, server, tile.megabytes > 200 ? 900_000 : 300_000);
        if (shots && !result.first.failed) {
          await delay(1500);
          await page.screenshot({ path: `${shots}/${device}-${tile.package}.png` });
        }
        const memory = (await shell(page, "cat /proc/memory")).output;
        result.kernel = mebibytes(Number(/^kernel (\d+)/m.exec(memory)?.[1] ?? 0));
        await endTiles(page, tile.name);
        await home(page, homeTab);
        result.second = await openOnce(page, box, tile, fingers, server, 120_000);
      } catch (error) {
        if (list === undefined) throw error;
        result.error = error.message.split("\n")[0];
      } finally {
        await page.context().close();
        if (result.name) {
          results.push(result);
          console.log(JSON.stringify(result));
        }
      }
    }
  }
});

const row = (tile, device) => results.find(result => result.name === tile && result.device === device);
const opens = result => !result ? "" : result.skipped ? "not measured" : result.error ? `no: ${result.error}`
  : result.first?.failed ? `no: ${result.first.failed}` : result.first?.note ? `partly: ${result.first.note}` : "yes";
const firstOpen = result => result?.first && !result.first.failed ? `${result.first.seconds} s, ${result.first.fetched} MiB (load ${result.first.load})` : "";
const secondOpen = result => result?.second && !result.second.failed ? `${result.second.seconds} s (load ${result.second.load})` : result?.second?.failed ? `no: ${result.second.failed}` : "";
const table = ["| Tile | How it runs | Opens on PC | Opens on phone | First open, PC | Second open, PC | First open, phone | Second open, phone | Shown as |",
  "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"];
for (const name of [...new Set(results.map(result => result.name))]) {
  const pc = row(name, "desktop"), phoneRow = row(name, "phone"), any = pc ?? phoneRow;
  const shownAs = any.first?.by === "window" ? `window "${any.first.title}"` : any.first?.by ?? "";
  table.push(`| ${name} | ${any.how} | ${opens(pc)} | ${opens(phoneRow)} | ${firstOpen(pc)} | ${secondOpen(pc)} | ${firstOpen(phoneRow)} | ${secondOpen(phoneRow)} | ${shownAs} |`);
}
console.log(table.join("\n"));
if (process.env.LANDING_TABLE) writeFileSync(process.env.LANDING_TABLE, `${table.join("\n")}\n`);
