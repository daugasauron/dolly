// How fast the GTK applications answer, printed and not judged, by the clock
// of demos/desktop/test/desktop-latency.mjs: from an input sent to the page to
// the display's next frame, to its last frame before a quiet quarter second,
// and the frames between. Each application is started from the session's
// terminal and made as large as the screen, so its widgets are where this
// file says: the pointer onto a widget and off it, a key, a notch of the wheel
// and a second of them, a menu and its items, a change of the window's size,
// and the frames of five seconds in which nothing is asked.
// IMAGE=desktop measures the desktop image (Ghostty, IceWM's Super+Up);
// IMAGE=default each application alone on the page, drawn by GDK's dolly
// backend (no X server), installed and started in the terminal of a page of its own;
// the default is x11-desktop, whose twm is started again with a key that
// zooms a window, and whose GTK reads the settings of GTK_CONFIG, a directory
// with a settings.ini and a gtk.css (the desktop image's, to compare). The text
// cursor does not blink while measuring: each blink is a frame.
// FRAMES=1 prints each frame's time. The machine's load average is printed first.
// Usage: [DOLLY_BROWSER=firefox] [IMAGE=desktop] [GTK_CONFIG=dir] [APPS=mousepad,evince] [TRACE=name] [FRAMES=1]
//   node demos/gtk-apps/test/gtk-apps-latency.mjs
// DOLLY_TREE names another checkout whose built image is measured.
// TRACE=name writes Chrome's trace of that application's measurements, with
// V8's samples, to build/gtk-apps-evidence/trace-name.json.
import { mkdir, readFile, writeFile } from "node:fs/promises";
import { loadavg } from "node:os";

const tree = process.env.DOLLY_TREE ?? new URL("../../..", import.meta.url).pathname;
const { delay, demoTest, framePoint } = await import(`${tree}/demos/browser.mjs`);
const browser = process.env.DOLLY_BROWSER ?? "chromium";
const evidence = new URL("../../../build/gtk-apps-evidence/", import.meta.url).pathname;
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);

const arm = (page, quiet = 250) => page.evaluate(quiet => {
  globalThis.answered = new Promise(resolve => {
    const start = performance.now();
    let first = null, last = null, frames = 0;
    const times = [];
    const done = () => { observer.disconnect(); resolve(first === null ? null : { first: first - start, settled: last - start, frames, times }); };
    let timer = setTimeout(done, 15_000);
    const observer = new MutationObserver(() => {
      last = performance.now();
      first ??= last;
      frames++;
      times.push(Math.round(last - start));
      clearTimeout(timer);
      timer = setTimeout(done, quiet);
      if (last - first > 8000) done();
    });
    observer.observe(document.documentElement, { attributes: true, attributeFilter: ["data-frame-sequence"] });
  });
}, quiet);
const answered = page => page.evaluate(() => answered);
const frameSequence = page => page.evaluate(() => Number(document.documentElement.dataset.frameSequence ?? 0));
const ms = value => value === null ? "no frame" : `${value.first.toFixed(0)} ms (settled ${value.settled.toFixed(0)} ms, ${value.frames} frames)` +
  (process.env.FRAMES && value.frames > 1 ? ` at ${value.times.join(" ")}` : "");
async function measured(page, act, quiet) {
  await arm(page, quiet);
  await act();
  return answered(page);
}
// The median of five by the first frame; the most frames and the longest settling of the five.
async function median(measure) {
  const values = [];
  for (let run = 0; run < 5; run++) { values.push(await measure(run)); await delay(400); }
  const seen = values.filter(Boolean).sort((a, b) => a.first - b.first);
  if (seen.length < 3) return null;
  return { ...seen[Math.floor(seen.length / 2)], settled: Math.max(...seen.map(value => value.settled)), frames: Math.max(...seen.map(value => value.frames)) };
}
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "&": "Digit7", ":": "Semicolon", "*": "Digit8", "$": "Digit4", "(": "Digit9", ")": "Digit0", "|": "Backslash", "\"": "Quote", "_": "Minus" };
async function type(page, text) {
  for (const character of text) {
    if (character === "\n") await page.keyboard.press("Enter");
    else if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.type(character);
    await delay(15);
  }
}

// A page of sixty lines for NetSurf and a document of twenty pages for Evince, from this test's server.
const html = `<!DOCTYPE html><html><head><title>Long</title></head><body>${
  Array.from({ length: 400 }, (_, line) => `<p>Paragraph ${line} of a long page, with <a href="#${line}">a link</a> and <b>bold</b> words to lay out.</p>`).join("\n")}</body></html>`;
function pdfDocument(pages) {
  const objects = ["<< /Type /Catalog /Pages 2 0 R >>", `<< /Type /Pages /Kids [${Array.from({ length: pages }, (_, page) => `${4 + page * 2} 0 R`).join(" ")}] /Count ${pages} >>`,
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"];
  for (let page = 0; page < pages; page++) {
    const text = `BT /F1 11 Tf 50 800 Td 14 TL ${Array.from({ length: 50 }, (_, line) => `(Page ${page + 1}, line ${line + 1}: text of a document to scroll and lay out.) Tj T*`).join(" ")} ET`;
    objects.push(`<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents ${5 + page * 2} 0 R /Resources << /Font << /F1 3 0 R >> >> >>`,
      `<< /Length ${text.length} >>\nstream\n${text}\nendstream`);
  }
  let body = "%PDF-1.4\n";
  const offsets = objects.map((object, index) => { const offset = body.length; body += `${index + 1} 0 obj\n${object}\nendobj\n`; return offset; });
  const xref = body.length;
  body += `xref\n0 ${objects.length + 1}\n0000000000 65535 f \n${offsets.map(offset => `${String(offset).padStart(10, "0")} 00000 n \n`).join("")}`;
  return `${body}trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;
}
const gtkConfig = async name => process.env.GTK_CONFIG ? readFile(`${process.env.GTK_CONFIG}/${name}`, "utf8") : name === "settings.ini" ? "[Settings]\n" : "";
const fixtures = { "long.html": ["text/html", html], "long.pdf": ["application/pdf", pdfDocument(20)],
  "settings.ini": ["text/plain", `${await gtkConfig("settings.ini")}gtk-cursor-blink=0\n`], "gtk.css": ["text/css", await gtkConfig("gtk.css")],
  // twm puts a new window where it likes and F12 makes the window under the pointer the screen's size, or its own again.
  "twmrc": ["text/plain", 'RandomPlacement\nBorderWidth 1\n"F12" = : window|title|frame : f.fullzoom\n'] };
async function serve(request, response, path, headers) {
  const [, name] = path.match(/^\/fixture\/latency\/([a-z.]+)$/) ?? [];
  if (!fixtures[name]) return false;
  response.writeHead(200, { ...headers, "content-type": fixtures[name][0] }).end(fixtures[name][1]);
  return true;
}

// The two sessions: where the terminal takes keys, how a window is made the
// screen's size and half of it, and where a full window's first menu is.
const desktop = process.env.IMAGE === "desktop", alone = process.env.IMAGE === "default";
const session = desktop ? { image: "desktop", full: "Meta+ArrowUp", half: "Meta+ArrowLeft", first: [22, 61] }
  : alone ? { image: "default", first: [22, 12] }
  : { image: "x11-desktop", shell: [300, 625], full: "F12", half: "F12", first: [22, 36] };
// Places are those of a full window on the desktop image; another session's are moved by its first menu's place.
const here = ([x, y]) => [x + session.first[0] - 22, y + session.first[1] - 61];
// hover names two widgets the pointer goes between, body the middle of what scrolls,
// item where a menu's first item is from the place that opens it.
const menuBar = { menu: [22, 61], hover: [[22, 61], [66, 61]] };
const applications = {
  mousepad: { start: "mousepad /tmp/long.txt", ...menuBar, body: [800, 500], types: true },
  pcmanfm: { start: "pcmanfm /tmp/many", menu: [22, 61], hover: [[60, 95], [170, 95]], body: [900, 500] },
  evince: { start: "evince /tmp/long.pdf", menu: [1575, 61], item: [-120, 35], hover: [[22, 61], [120, 61]], body: [800, 500] },
  "emacs-gtk": { start: "emacs-gtk /tmp/long.txt", ...menuBar, body: [800, 500], types: true, install: "emacs-gtk" },
  netsurf: { start: origin => `netsurf-gtk ${origin}/fixture/latency/long.html`, menu: [1577, 66], item: [-120, 35], hover: [[117, 65], [1577, 66]], body: [800, 500], install: "netsurf" },
  galculator: { start: "galculator", ...menuBar, body: [800, 500] },
  gpicview: { start: "gpicview /usr/share/pixmaps/netsurf.png", hover: [[700, 880], [760, 880]], body: [800, 400], install: "gpicview netsurf" },
  mtpaint: { start: "mtpaint", ...menuBar, body: [800, 500], install: "mtpaint" },
  geany: { start: "geany /tmp/long.txt", ...menuBar, body: [900, 400], types: true, install: "geany" },
  // GTK 4 and libadwaita: its menu is a button at the header bar's right, its body a view that marks keys.
  // GSK_RENDERER=cairo draws it on X as GDK's dolly backend always does; GTK chooses GL otherwise.
  "gtk4-check": { start: `${process.env.GSK_RENDERER ? `GSK_RENDERER=${process.env.GSK_RENDERER} ` : ""}gtk4-check`, menu: [1463, 71], item: [-30, 51], hover: [[23, 71], [1463, 71]], body: [800, 500], types: true },
};
const chosen = (process.env.APPS ?? "mousepad,pcmanfm,evince,netsurf,emacs-gtk").split(",");

// What one application answers, once its window is the screen's size and has the keys.
async function measure(page, name, say) {
  const { types, item = [20, 30] } = applications[name];
  const [menu, body] = [applications[name].menu, applications[name].body].map(place => place && here(place)), hover = applications[name].hover.map(here);
  const idle = await frameSequence(page);
  await delay(5000);
  say(name, "five idle seconds", `${await frameSequence(page) - idle} frames`);
  // Onto a widget and on to its neighbour: what the pointer's coming and going redraws.
  await page.mouse.move(...await at(page, hover[0][0], hover[0][1] + 200));
  await delay(600);
  say(name, "the pointer onto a widget", await median(run => measured(page, async () => page.mouse.move(...await at(page, ...hover[run % 2])))));
  await page.mouse.move(...await at(page, ...body));
  await delay(600);
  const swept = await frameSequence(page), sweepStarted = performance.now();
  for (let step = 0; step < 60; step++) { await page.mouse.move(...await at(page, body[0] - 300 + step * 10, body[1] + (step % 2) * 3)); await delay(16); }
  say(name, "a second of pointer moves over its body", `${await frameSequence(page) - swept} frames in ${((performance.now() - sweepStarted) / 1000).toFixed(1)} s`);
  await page.mouse.move(...await at(page, ...body));
  await delay(600);
  if (types) say(name, "a key", await median(() => measured(page, () => page.keyboard.press("e"))));
  say(name, "a notch of the wheel", await median(() => measured(page, () => page.mouse.wheel(0, 100))));
  const wheeled = await frameSequence(page), wheelStarted = performance.now();
  await arm(page);
  for (let notch = 0; notch < 30; notch++) { await page.mouse.wheel(0, 100); await delay(33); }
  const wheelSent = performance.now() - wheelStarted, after = await answered(page);
  say(name, "thirty notches in a second", `${await frameSequence(page) - wheeled} frames, the last ${after ? (after.settled - wheelSent).toFixed(0) : "?"} ms after the last notch`);
  if (menu) {
    await page.mouse.move(...await at(page, ...menu));
    await delay(800);
    // Released at once: a button's menu opens at the release, a menu bar's at the press.
    say(name, "a menu, by a press", await measured(page, async () => { await page.mouse.down(); await page.mouse.up(); }));
    await delay(300);
    say(name, "a menu's next item, Down", await median(() => measured(page, () => page.keyboard.press("ArrowDown"))));
    // The pointer down the open menu, an item a move.
    say(name, "the pointer onto a menu's item", await median(async run => measured(page, async () => page.mouse.move(...await at(page, menu[0] + item[0], menu[1] + item[1] + run * 26)))));
    await page.keyboard.press("Escape");
    await delay(800);
  }
}

const say = (name, what, value) => console.log(`latency ${browser} ${name}: ${what}: ${typeof value === "string" ? value : ms(value)}`);
const viewport = { width: 1600, height: 900 };
const policy = server => ({ rules: [{ origin: server.origin, pathPrefix: "/fixture/latency/", methods: ["GET"] }] });

// Each application alone on a page: the terminal installs and starts it, and GDK's dolly backend draws it.
if (alone) await demoTest("gtk-apps latency", { image: session.image, timeout: 1_800_000, browser, server: { handle: serve } }, async ({ open, server }) => {
  await mkdir(evidence, { recursive: true });
  for (const name of chosen) {
    const { page, run, start } = await open({ viewport, policy: policy(server) });
    const { start: command, install = name } = applications[name], body = here(applications[name].body);
    const fetched = (file, path) => `curl -s -o ${path} ${server.origin}/fixture/latency/${file}`;
    await run(`amy install curl ${install} > /tmp/amy.log 2>&1 && mkdir -p /home/dolly/.config/gtk-3.0 /home/dolly/.config/gtk-4.0 /tmp/many && ${fetched("settings.ini", "/home/dolly/.config/gtk-3.0/settings.ini")} && ` +
      `${fetched("settings.ini", "/home/dolly/.config/gtk-4.0/settings.ini")} && ` +
      `${fetched("gtk.css", "/home/dolly/.config/gtk-3.0/gtk.css")} && ${fetched("long.pdf", "/tmp/long.pdf")} && cat /usr/share/man/cat1/* > /tmp/long.txt && ` +
      `for n in $(seq 400); do echo $n > /tmp/many/file$n; done`);
    console.log(`latency ${browser}: load average ${loadavg()[0].toFixed(1)}`);
    await arm(page, 1000);
    const running = start(`GDK_BACKEND=dolly ${typeof command === "function" ? command(server.origin) : command} > /tmp/${name}.log 2>&1`);
    say(name, "start", await answered(page));
    await delay(1500);
    await page.mouse.move(...await at(page, ...body));
    await delay(1000);
    await page.mouse.down();
    await delay(80);
    await page.mouse.up();
    await delay(1500);
    await page.screenshot({ path: `${evidence}latency-alone-${browser}-${name}.png` });
    await measure(page, name, say);
    if (running.status !== null) throw new Error(`${name} ended with status ${running.status}`);
    await page.close();
  }
});
else await demoTest("gtk-apps latency", { image: session.image, timeout: 1_800_000, browser, server: { handle: serve } }, async ({ open, server }) => {
  await mkdir(evidence, { recursive: true });
  const { page } = await open({ prompt: null, viewport, policy: policy(server) });
  await page.waitForFunction(() => __dolly.transport.graphicsActive() && document.querySelector("#display").width === 1600, null, { timeout: 120_000, polling: 100 });
  await delay(6000);
  console.log(`latency ${browser}: load average ${loadavg()[0].toFixed(1)}`);
  const toShell = async () => { if (session.shell) { await page.mouse.move(...await at(page, ...session.shell)); await delay(400); } };
  const fetched = (name, path) => `curl -s -o ${path} ${server.origin}/fixture/latency/${name}`;
  const installs = new Set(chosen.flatMap(name => (applications[name].install ?? (desktop ? "" : name)).split(" ")).filter(Boolean));
  if (desktop) {
    // Ghostty, maximized, is the shell the applications start from.
    await page.keyboard.press("Meta+Enter");
    await delay(5000);
    await page.keyboard.press("Meta+ArrowUp");
    await delay(1500);
    await type(page, "echo gtk-cursor-blink=0 >> /home/dolly/.config/gtk-3.0/settings.ini\n");
  } else {
    await toShell();
    await type(page, `amy install curl ps > /tmp/amy.log 2>&1; mkdir -p /home/dolly/.config/gtk-3.0 /home/dolly/.config/gtk-4.0; ${fetched("settings.ini", "/home/dolly/.config/gtk-3.0/settings.ini")}; ` +
      `${fetched("settings.ini", "/home/dolly/.config/gtk-4.0/settings.ini")}; ` +
      `${fetched("gtk.css", "/home/dolly/.config/gtk-3.0/gtk.css")}; ${fetched("twmrc", "/home/dolly/.twmrc")}; kill $(ps | grep twm | cut -d " " -f 1); twm &\n`);
    await delay(15_000);
  }
  // A directory of four hundred files for the file manager.
  await type(page, "mkdir /tmp/many; for n in $(seq 400); do echo $n > /tmp/many/file$n; done\n");
  await type(page, `cat /usr/share/man/cat1/* > /tmp/long.txt; amy install curl ${[...installs].join(" ")} > /tmp/amy.log 2>&1; ${fetched("long.pdf", "/tmp/long.pdf")}; echo ready\n`);
  await delay(installs.size ? 45_000 : 15_000);

  for (const name of chosen) {
    const { start } = applications[name], body = here(applications[name].body);
    await toShell();
    await type(page, `${typeof start === "function" ? start(server.origin) : start} > /tmp/${name}.log 2>&1 &`);
    say(name, "start", await measured(page, () => page.keyboard.press("Enter"), 1000));
    await delay(1500);
    // twm puts its new windows near the top left corner; the pointer in one gives it the keys.
    if (!desktop) { await page.mouse.move(...await at(page, 300, 200)); await delay(800); }
    say(name, "made the screen's size", await measured(page, () => page.keyboard.press(session.full), 500));
    await delay(1500);
    await page.mouse.move(...await at(page, ...body));
    await delay(1000);
    await page.mouse.down();
    await delay(80);
    await page.mouse.up();
    await delay(1500);
    await page.screenshot({ path: `${evidence}latency-${browser}-${name}.png` });
    const tracing = process.env.TRACE === name && browser === "chromium" ? await page.context().browser().startTracing(page, {
      categories: ["v8", "disabled-by-default-v8.cpu_profiler", "disabled-by-default-v8.cpu_profiler.hires", "devtools.timeline", "toplevel"] }) ?? true : false;

    await measure(page, name, say);
    await page.mouse.move(...await at(page, ...body));
    await delay(600);
    say(name, "made smaller", await measured(page, () => page.keyboard.press(session.half), 500));
    await delay(800);
    say(name, "made the screen's size again", await measured(page, () => page.keyboard.press(session.full), 500));
    await delay(800);
    if (tracing) await writeFile(`${evidence}trace-${name}.json`, await page.context().browser().stopTracing());
    if (desktop) await page.keyboard.press("Meta+q");
    else {
      // Its own size again leaves the terminal in sight below it.
      await page.keyboard.press(session.full);
      await delay(1500);
      await toShell();
      await type(page, `kill $(ps | grep "${name}" | cut -d " " -f 1)\n`);
    }
    await delay(2500);
  }
});
