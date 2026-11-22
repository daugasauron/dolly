// Mousepad, galculator, GPicView, PCManFM, Emacs, Evince, mtPaint, Geany and NetSurf on x11-desktop:
// amy installs them from xterm's shell, with their desktop entries and icons, and twm places each window
// where the pointer clicks. The page's keyboard reaches galculator through
// the X server and GTK 3: 6*7 is displayed as the number 42 is. Mousepad
// opens a file the shell wrote; a click of the pointer puts its caret at the
// end of the line, where the keyboard types, and Ctrl+S saves, without a
// question about its own change. GPicView shows a picture and enlarges it at
// a key. PCManFM shows a directory, starts Mousepad for its text file at a
// double click and makes a directory. Emacs's GTK window edits and saves a
// file. Evince shows a PDF document's page and makes it smaller at a key.
// mtPaint paints a line at a drag and saves the picture as PNG. Geany builds
// a C file with Dolly's compiler and learns that the build ended. NetSurf
// fetches a page of this test's server with its style sheet and pictures
// through the HTTP broker, and shows its error page for a refused address.
// The shell then ends the server, and the terminal's shell reads the files,
// finds the directory and has Poppler's tools read the document.
// Usage: [DOLLY_BROWSER=firefox] node demos/gtk-apps/test/gtk-apps-browser.mjs
import { mkdir, readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import assert from "node:assert/strict";
import { delay, demoTest, framePoint, shellPrompt, snapshotDisplay, writeCommand } from "../../browser.mjs";

const evidence = new URL("../../../build/gtk-apps-evidence/", import.meta.url).pathname;
const width = 1600, height = 900;
// Where twm puts each window's frame, and a box inside each window's contents.
const calculator = { place: [560, 30], inside: [570, 60, 320, 150] };
// asked is where its question about a changed file would be drawn, below the text.
const editor = { place: [860, 30], inside: [870, 60, 400, 320], text: [870, 88], asked: [960, 250, 300, 100] };
// picture is the middle of the viewer's window, where it draws a small picture on white.
const viewer = { place: [560, 420], inside: [570, 450, 300, 100], picture: [760, 560, 260, 200] };
// file is the first icon of the manager's folder view and blank a place below the icons;
// launched is the window of the program it starts.
const manager = { place: [900, 360], inside: [1120, 560, 380, 200], file: [1105, 480], blank: [1340, 700] };
const launched = { place: [560, 640], inside: [570, 700, 300, 150] };
// word is where Evince draws the page's one word, at the size it opens the page with.
const reader = { place: [960, 250], inside: [980, 620, 400, 150], word: [1000, 400, 320, 160] };
// mtPaint's window goes over the calculator's; stroke is a line across its canvas, which is black.
const painter = { place: [560, 30], inside: [580, 80, 400, 60], stroke: [700, 200, 900, 300] };
// Geany's window goes over mtPaint's; inside is its editor, and ended the second line of its
// compiler messages, where it writes in blue that the build succeeded once the compiler has ended.
const ide = { place: [560, 30], inside: [860, 220, 400, 180], ended: [650, 512, 500, 16] };
// NetSurf's window is the largest; inside is the page below its tool bar.
const web = { place: [560, 30], inside: [580, 620, 400, 100] };
// Emacs's window covers the top of xterm's: line is the first line of its buffer, below the tool bar.
const emacs = { place: [40, 30], inside: [60, 110, 300, 150], line: [340, 123] };
// A PDF document of one page with one word; Poppler rebuilds the cross-reference table it leaves out.
const pdf = `%PDF-1.4
1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
2 0 obj << /Type /Pages /Kids [3 0 R] /Count 1 >> endobj
3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >> endobj
4 0 obj << /Length 36 >>
stream
BT /F1 24 Tf 20 40 Td (Dolly) Tj ET
endstream
endobj
5 0 obj << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> endobj
trailer << /Root 1 0 R >>
%%EOF
`;

// A digest of the frame's pixels in a box, and how many are not the root window's black.
const region = async (page, [x, y, w, h]) => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
  const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
  let lit = 0, digest = 0;
  for (let i = 0; i < data.length; i += 4) {
    if (data[i] + data[i + 1] + data[i + 2] > 0) lit++;
    digest = (digest * 31 + data[i] + 7 * data[i + 1] + 13 * data[i + 2]) >>> 0;
  }
  return { lit, digest };
}, [x, y, w, h]); };
async function until(condition, tries, failure) {
  for (let tried = 0; !await condition(); tried++) {
    if (tried > tries) throw new Error(await failure());
    await delay(500);
  }
}
// Where the page shows the middle of the X frame's pixel (x, y).
const at = (page, x, y) => framePoint(page, x + 0.5, y + 0.5);
// X maps keys, not characters: a shifted character is Shift and its key.
const shifted = { ">": "Period", "<": "Comma", "$": "Digit4", "%": "Digit5", "(": "Digit9", ")": "Digit0", "*": "Digit8", "&": "Digit7", "+": "Equal", ":": "Semicolon", "{": "BracketLeft", "}": "BracketRight", "\"": "Quote" };
async function type(page, text) {
  for (const character of text) {
    if (shifted[character]) await page.keyboard.press(`Shift+${shifted[character]}`);
    else if (/[A-Z]/.test(character)) await page.keyboard.press(`Shift+Key${character}`);
    else await page.keyboard.press(character === " " ? "Space" : character === "\n" ? "Enter" : character);
  }
}
// twm names a new window at the screen's corner until a click places it.
async function placed(page, { place, inside }, name) {
  const corner = [0, 0, 70, 22], unplaced = (await region(page, corner)).digest;
  return async () => {
    await until(async () => (await region(page, corner)).digest !== unplaced, 240, () => `twm never asked where ${name}'s window goes`);
    await page.mouse.move(...await at(page, ...place));
    await delay(300);
    await page.mouse.click(...await at(page, ...place));
    // GTK has drawn its window when it is lit and a second later the same.
    let last;
    await until(async () => {
      const before = last;
      last = await region(page, inside);
      await delay(500);
      return last.lit > inside[2] * inside[3] / 2 && last.digest === before?.digest;
    }, 240, () => `${name} drew no window`);
  };
}

// NetSurf's pages are the Wine demo's fixtures (demos/wine/test/fixtures/netsurf), each request noted.
const requests = [];
async function serveFixtures(request, response, path, headers) {
  const [, name, kind] = path.match(/^\/fixture\/netsurf\/([a-z]+\.(html|css|png|jpg))$/) ?? [];
  if (!name) return false;
  requests.push(`${request.method} ${name}`);
  response.writeHead(200, { ...headers, "content-type": { html: "text/html", css: "text/css", png: "image/png", jpg: "image/jpeg" }[kind] });
  response.end(await readFile(new URL(`../../wine/test/fixtures/netsurf/${name}`, import.meta.url)));
  return true;
}
// How many pixels of the frame are near a colour.
const coloured = async (page, colour, tolerance = 0) => { await snapshotDisplay(page); return page.evaluate(([[r, g, b], tolerance]) => {
  const data = displaySnapshot.getContext("2d").getImageData(0, 0, displaySnapshot.width, displaySnapshot.height).data;
  let count = 0;
  for (let i = 0; i < data.length; i += 4) {
    if (Math.abs(data[i] - r) <= tolerance && Math.abs(data[i + 1] - g) <= tolerance && Math.abs(data[i + 2] - b) <= tolerance) count++;
  }
  return count;
}, [colour, tolerance]); };

for (const browser of browsers) await demoTest("gtk-apps", { image: "x11-desktop", timeout: 900_000, browser, server: { handle: serveFixtures } }, async ({ open, server }) => {
  await mkdir(evidence, { recursive: true });
  // The HTTP policy admits the fixtures alone: every other address is refused.
  const { page, run, prompt } = await open({ prompt: null, policy: { rules: [
    { origin: server.origin, pathPrefix: "/fixture/netsurf/", methods: ["GET"] }] } });
  await page.waitForFunction(([width, height]) => __dolly.transport.graphicsActive() &&
    document.querySelector("#display").width === width && document.querySelector("#display").height === height,
  [width, height], { timeout: 120_000, polling: 100 });
  // xterm's window, which the session places at +40+300, shows Slop's prompt.
  const shell = [42, 320, 484, 316];
  await until(async () => (await region(page, shell)).lit > 100, 240, () => "no prompt in xterm");
  const toShell = async () => { await page.mouse.move(...await at(page, 300, 625)); await delay(300); };
  await toShell();

  let appears = await placed(page, calculator, "galculator");
  const started = performance.now();
  await type(page, writeCommand("/tmp/page.pdf", pdf) + "\n");
  await type(page, "mkdir /tmp/code\n");
  await type(page, writeCommand("/tmp/code/hello.c", 'int puts(const char *);\nint main(void) { return puts("built in geany") < 0; }\n') + "\n");
  await type(page, "mkdir /tmp/files; echo dolly > /tmp/files/note.txt; echo dolly > /tmp/files/emacs.txt; amy install mousepad galculator gpicview pcmanfm emacs-gtk evince mtpaint geany cc netsurf > /tmp/amy-gtk-apps 2>&1; galculator &\n");
  await appears();
  console.log(`gtk-apps ${browser}: all installed and galculator's window drawn in ${((performance.now() - started) / 1000).toFixed(1)}s`);
  // The keyboard goes to the window under the pointer.
  await page.mouse.move(...await at(page, calculator.inside[0] + 100, calculator.inside[1] + 20));
  await delay(500);
  // Its display after 6*7 is drawn as after the keys 4 and 2, and 42-42 is drawn otherwise.
  const shows = async keys => {
    const before = (await region(page, calculator.inside)).digest;
    await type(page, keys);
    await until(async () => (await region(page, calculator.inside)).digest !== before, 60, () => `galculator showed nothing after ${JSON.stringify(keys)}`);
    await delay(500);
    return (await region(page, calculator.inside)).digest;
  };
  const typed = await shows("42"), nothing = await shows("-42\n"), product = await shows("6*7\n");
  await page.screenshot({ path: `${evidence}${browser}-galculator.png` });
  if (product !== typed || nothing === typed) throw new Error("galculator's display of 6*7 is not its display of 42");

  await toShell();
  appears = await placed(page, editor, "Mousepad");
  const opened = performance.now();
  await type(page, "mousepad /tmp/files/note.txt &\n");
  await appears();
  console.log(`gtk-apps ${browser}: Mousepad's window drawn in ${((performance.now() - opened) / 1000).toFixed(1)}s`);
  // A click right of the file's one line puts the caret at its end.
  await page.mouse.click(...await at(page, editor.text[0] + 400, editor.text[1]));
  await delay(500);
  const text = (await region(page, editor.inside)).digest;
  await type(page, " 42");
  await until(async () => (await region(page, editor.inside)).digest !== text, 60, () => "Mousepad showed nothing typed");
  const blank = (await region(page, editor.asked)).digest;
  await page.keyboard.press("Control+KeyS");
  // GLib's file monitor reads the file's state every five seconds: Mousepad
  // does not take its own save for another program's and ask to reload.
  await delay(7000);
  await page.screenshot({ path: `${evidence}${browser}-mousepad.png` });
  if ((await region(page, editor.asked)).digest !== blank) throw new Error("Mousepad asked about its own save");

  // GPicView shows Mousepad's icon, an SVG picture (gdk-pixbuf reads it with the loader the
  // program links), in the middle of its window, and + enlarges it.
  await toShell();
  appears = await placed(page, viewer, "GPicView");
  await type(page, "gpicview /usr/share/icons/hicolor/scalable/apps/org.xfce.mousepad.svg &\n");
  await appears();
  const painted = async () => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
    const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
    let count = 0;
    for (let i = 0; i < data.length; i += 4) count += data[i] + data[i + 1] + data[i + 2] < 700;
    return count;
  }, viewer.picture); };
  const small = await painted();
  if (small < 1000) throw new Error(`GPicView painted ${small} pixels of its picture`);
  await page.mouse.move(...await at(page, viewer.picture[0], viewer.picture[1]));
  await delay(500);
  await type(page, "++");
  await until(async () => await painted() > small * 1.2, 60, async () => `GPicView's picture is ${await painted()} pixels after +, ${small} before`);
  await page.screenshot({ path: `${evidence}${browser}-gpicview.png` });

  // PCManFM shows the directory. A double click on its first file starts the program that the
  // file's type names, Mousepad, in a window of its own; Ctrl+Shift+N and a name make a directory.
  await toShell();
  appears = await placed(page, manager, "PCManFM");
  await type(page, "pcmanfm /tmp/files &\n");
  await appears();
  appears = await placed(page, launched, "the program PCManFM starts");
  await page.mouse.dblclick(...await at(page, ...manager.file));
  await appears();
  await page.mouse.click(...await at(page, ...manager.blank));
  await delay(500);
  await page.keyboard.press("Control+Shift+KeyN");
  await delay(3000);
  await type(page, "made\n");
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-pcmanfm.png` });

  // Emacs in its GTK window: a click puts point at the end of the file's line, the keyboard
  // types there, and C-x C-s saves.
  await toShell();
  appears = await placed(page, emacs, "Emacs");
  await type(page, "emacs-gtk /tmp/files/emacs.txt &\n");
  await appears();
  await page.mouse.click(...await at(page, ...emacs.line));
  await delay(1000);
  await type(page, " emacs");
  await page.keyboard.press("Control+KeyX");
  await page.keyboard.press("Control+KeyS");
  await delay(3000);
  await page.screenshot({ path: `${evidence}${browser}-emacs.png` });

  // Evince shows the document's page, drawn by Poppler, and Ctrl+minus makes it smaller.
  await toShell();
  appears = await placed(page, reader, "Evince");
  await type(page, "evince /tmp/page.pdf &\n");
  await appears();
  const inked = async () => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
    const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
    let count = 0;
    for (let i = 0; i < data.length; i += 4) count += data[i] + data[i + 1] + data[i + 2] < 150;
    return count;
  }, reader.word); };
  await until(async () => await inked() > 300, 120, async () => `Evince drew ${await inked()} pixels of the page's word`);
  // The page names Helvetica and holds no font: Poppler draws the word in the font of
  // Helvetica's widths (urw-base35-fonts), so its five letters stand apart, each a run of
  // inked columns; in a font of other widths they run into one another.
  const letters = await page.evaluate(([x, y, w, h]) => {
    const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
    let runs = 0, inside = false;
    for (let column = 0; column < w; column++) {
      let ink = false;
      for (let row = 0; row < h && !ink; row++) {
        const i = (row * w + column) * 4;
        ink = data[i] + data[i + 1] + data[i + 2] < 300;
      }
      if (ink && !inside) runs++;
      inside = ink;
    }
    return runs;
  }, reader.word);
  if (letters !== 5) throw new Error(`Evince's word has ${letters} letters apart, not 5`);
  const large = await inked();
  await page.mouse.move(...await at(page, reader.word[0] + 100, reader.word[1] + 100));
  await delay(500);
  await page.keyboard.press("Control+Minus");
  await until(async () => { const now = await inked(); return now > 50 && now < large * 0.85; }, 60,
    async () => `Evince's word is ${await inked()} pixels after Ctrl+minus, ${large} before`);
  await page.screenshot({ path: `${evidence}${browser}-evince.png` });

  // mtPaint: F4 takes the paint tool, a drag draws a line in the first colour, red, and Ctrl+S
  // asks for a name in a window of its own at the screen's corner and saves the picture there.
  await toShell();
  appears = await placed(page, painter, "mtPaint");
  await type(page, "mtpaint &\n");
  await appears();
  const [fromX, fromY, toX, toY] = painter.stroke;
  await page.mouse.move(...await at(page, fromX, fromY));
  await delay(500);
  await page.keyboard.press("F4");
  await delay(500);
  await page.mouse.down();
  for (let step = 1; step <= 10; step++) {
    await page.mouse.move(...await at(page, fromX + (toX - fromX) * step / 10, fromY + (toY - fromY) * step / 10));
    await delay(50);
  }
  await page.mouse.up();
  const red = async () => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
    const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
    let count = 0;
    for (let i = 0; i < data.length; i += 4) if (data[i] > 200 && data[i + 1] < 60 && data[i + 2] < 60) count++;
    return count;
  }, [fromX - 10, fromY - 10, toX - fromX + 20, toY - fromY + 20]); };
  await until(async () => await red() > 100, 40, async () => `mtPaint's stroke is ${await red()} red pixels`);
  const corner = [0, 0, 70, 22], withoutPicker = (await region(page, corner)).digest;
  await page.keyboard.press("Control+KeyS");
  await until(async () => (await region(page, corner)).digest !== withoutPicker, 80, () => "mtPaint asked for no file name");
  await delay(1000);
  await type(page, "paint.png\n");
  await until(async () => (await region(page, corner)).digest === withoutPicker, 80, () => "mtPaint's file window stayed");
  await page.screenshot({ path: `${evidence}${browser}-mtpaint.png` });

  // Geany opens a C file, and F9 builds it with Dolly's cc: Geany starts the compiler, reads
  // what it prints and learns that it ended.
  await toShell();
  appears = await placed(page, ide, "Geany");
  await type(page, "geany /tmp/code/hello.c &\n");
  await appears();
  await page.mouse.move(...await at(page, ide.inside[0] + 50, ide.inside[1] + 50));
  await delay(500);
  const message = async () => { await snapshotDisplay(page); return page.evaluate(([x, y, w, h]) => {
    const data = displaySnapshot.getContext("2d").getImageData(x, y, w, h).data;
    let count = 0;
    for (let i = 0; i < data.length; i += 4) if (data[i + 2] > 180 && data[i] < 120) count++;
    return count;
  }, ide.ended); };
  await page.keyboard.press("F9");
  await until(async () => await message() > 30, 240, async () => `Geany wrote no end of its build: ${await message()} blue pixels`);
  await page.screenshot({ path: `${evidence}${browser}-geany.png` });

  // NetSurf fetches a page through libcurl and the HTTP broker and draws it: the style sheet's
  // two boxes, a PNG and a JPEG. An address the policy refuses ends in NetSurf's error page.
  await toShell();
  appears = await placed(page, web, "NetSurf");
  requests.length = 0;
  await type(page, `netsurf-gtk ${server.origin}/fixture/netsurf/page.html &\n`);
  await appears();
  const blue = [0x20, 0x40, 0xc0], orange = [0xf0, 0x80, 0x20], green = [0x00, 0xa0, 0x40], jpegRed = [0xd0, 0x20, 0x20];
  await until(async () => await coloured(page, blue) === 12000, 120, async () => `NetSurf's blue box is ${await coloured(page, blue)} pixels`);
  await until(async () => await coloured(page, orange) === 12000 && await coloured(page, green) === 9600 && await coloured(page, jpegRed, 12) >= 9600, 60,
    async () => `NetSurf drew ${await coloured(page, orange)} orange, ${await coloured(page, green)} green and ${await coloured(page, jpegRed, 12)} red pixels`);
  assert.deepEqual([...new Set(requests)].sort(), ["GET green.png", "GET page.html", "GET red.jpg", "GET style.css"]);
  await page.screenshot({ path: `${evidence}${browser}-netsurf.png` });
  await page.mouse.move(...await at(page, web.inside[0], web.inside[1]));
  await delay(300);
  await page.keyboard.press("Control+KeyL");
  await delay(500);
  await type(page, "https://dolly.invalid/\n");
  await until(async () => await coloured(page, blue) === 0 && await coloured(page, orange) === 0, 120, () => "NetSurf kept the page after a refused address");
  await page.screenshot({ path: `${evidence}${browser}-netsurf-refused.png` });

  await toShell();
  await type(page, "kill $(cat /tmp/.X0-pid)\n");
  await prompt(shellPrompt);
  await run("grep -qx 'dolly 42' /tmp/files/note.txt && test -d /tmp/files/made && grep -qx 'dolly emacs' /tmp/files/emacs.txt");
  await run("for name in org.xfce.mousepad galculator gpicview system-file-manager emacs mtpaint geany; do test -s /usr/share/icons/hicolor/48x48/apps/$name.png || exit 1; done");
  await run("od -A n -t x1 -N 4 /home/dolly/paint.png | grep -q '89 *50 *4e *47'");
  await run("/tmp/code/hello | grep -qx 'built in geany'");
  // Poppler's tools read the page's word and draw the page.
  await run("amy install poppler > /tmp/amy-poppler 2>&1 && pdftotext /tmp/page.pdf - | grep -q Dolly && " +
    "pdftoppm -png -r 72 /tmp/page.pdf /tmp/page && test -s /tmp/page-1.png");
  await run("for name in org.xfce.mousepad galculator gpicview pcmanfm emacs org.gnome.Evince mtpaint geany netsurf-gtk; do test -s /usr/share/applications/$name.desktop || exit 1; done");
});
