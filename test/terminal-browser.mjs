import assert from "node:assert/strict";
import { browserTest, snapshotDisplay, waitForDisplay, workbench } from "./browser.mjs";

// The in-Wasm Ghostty terminal: keyboard, clipboard, selection, scrollback,
// zoom, fullscreen, rendering, termios and the display and input leases.
const server = { fixtures: { "terminal-ui.c": "test/fixtures/terminal-ui.c" } };
await browserTest("terminal", { image: "system", server }, async ({ name, server, open }) => {
  const { page, submit, text, result, waitForText, waitForSelection } = await open({ policy: {
    rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] },
    ...await workbench([], ["libdolly-display", "libdolly-input"], { setup: page => name === "chromium" && page.context().grantPermissions(["clipboard-read", "clipboard-write"]) }) });
  const keyboard = page.locator("#keyboard");
  const clipboard = () => page.evaluate(() => navigator.clipboard.readText());
  // Reading the visible text selects it; a click on the first cell clears that.
  const clearSelection = async () => {
    await page.evaluate(async () => {
      const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
      const x = paddingX + Math.floor(cellWidth / 2), y = paddingY + Math.floor(cellHeight / 2);
      await __dolly.inputTransport.pushPointer(x, y, 1, {});
      await __dolly.inputTransport.pushPointer(x, y, 0, {});
    });
    await waitForSelection(null);
    await page.evaluate(() => new Promise(painted => requestAnimationFrame(() => requestAnimationFrame(painted))));
  };
  // Starts a command and resolves to its status; settled says whether it ended.
  const start = command => {
    const running = Object.assign(submit(command), { settled: false });
    running.then(() => { running.settled = true; });
    return running;
  };

  const fontSize = () => page.evaluate(() => __dolly.fontSize);
  const initialFontSize = await fontSize();
  await keyboard.focus();
  await page.keyboard.press("Control+Shift+Equal");
  await page.waitForFunction(size => __dolly.fontSize > size, initialFontSize);
  await page.keyboard.press("Control+Minus");
  await page.waitForFunction(size => __dolly.fontSize === size, initialFontSize);

  const windowed = await page.evaluate(() => __dolly.transport.dimensions());
  await page.keyboard.press("F11");
  await page.waitForFunction(() => document.documentElement.dataset.fullscreen === "on");
  await page.waitForFunction(() => {
    const canvas = document.querySelector("#display");
    return canvas.width === canvas.clientWidth && canvas.height === canvas.clientHeight;
  });

  await page.evaluate(() => navigator.clipboard.writeText("echo PASTE-BRIDGE-OK > /tmp/paste.txt\n"));
  await keyboard.focus();
  assert.equal(await result(() => page.keyboard.press("Control+Shift+V")), 0);
  assert.equal(await submit("grep -q PASTE-BRIDGE-OK /tmp/paste.txt && rm /tmp/paste.txt"), 0);
  // A click on page text leaves no element focused; the paste still arrives.
  await page.evaluate(() => document.activeElement.blur());
  assert.equal(await Promise.race([result(() => page.keyboard.press("Control+Shift+V")),
    page.waitForTimeout(10000).then(() => "not delivered")]), 0);
  assert.equal(await submit("grep -q PASTE-BRIDGE-OK /tmp/paste.txt && rm /tmp/paste.txt"), 0);

  // Select the output row with the mouse and copy it with Ctrl+Shift+C.
  assert.equal(await submit("echo COPY-BRIDGE-TEXT"), 0);
  const index = (await text()).split("\n").lastIndexOf("COPY-BRIDGE-TEXT");
  await clearSelection();
  const row = await page.evaluate(index => {
    const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    const cssX = x => bounds.left + x * bounds.width / canvas.width;
    // Ghostty includes the final cell when the pointer ends in its right half.
    return { start: cssX(paddingX + cellWidth / 4), end: cssX(paddingX + cellWidth * 15.75),
      y: bounds.top + (paddingY + cellHeight * (index + 0.5)) * bounds.height / canvas.height };
  }, index);
  await page.mouse.move(row.start, row.y);
  await page.mouse.down();
  await page.mouse.move(row.end, row.y);
  await page.mouse.up();
  await waitForSelection("COPY-BRIDGE-TEXT");
  await page.keyboard.press("Control+Shift+C");
  await page.waitForFunction(() => document.documentElement.dataset.clipboard === "copied");
  assert.equal(await clipboard(), "COPY-BRIDGE-TEXT");

  // The mouse wheel reaches Ghostty's scrollback.
  assert.equal(await submit("awk 'BEGIN { for (i = 0; i < 100; i++) printf \"DOLLY-SCROLL-%03d\\n\", i }'"), 0);
  const top = Math.min(...[...(await text()).matchAll(/DOLLY-SCROLL-(\d+)/g)].map(match => Number(match[1])));
  const { cellHeight } = await page.evaluate(() => __dolly.transport.geometry());
  await page.mouse.move(400, 300);
  await page.mouse.wheel(0, -cellHeight * 20);
  await waitForText(new RegExp(`DOLLY-SCROLL-${String(top - 1).padStart(3, "0")}`));
  await clearSelection();
  // It moves the rows by the pixels it was moved, not by whole rows.
  const upperRows = async () => {
    await snapshotDisplay(page);
    return page.evaluate(() => {
      const { paddingY, cellHeight } = __dolly.transport.geometry();
      const { data } = displaySnapshot.getContext("2d").getImageData(0, paddingY, 256, cellHeight * 10);
      return Array.from({ length: cellHeight * 10 }, (_, row) => data.slice(row * 1024, row * 1024 + 1024).join());
    });
  };
  const still = await upperRows();
  await page.mouse.wheel(0, -5);
  for (const deadline = Date.now() + 10_000; ; await page.waitForTimeout(50)) {
    const moved = await upperRows();
    if (still.slice(0, -5).every((row, y) => row === moved[y + 5])) break;
    assert.ok(Date.now() < deadline, "the rows did not move by five pixels");
  }
  // A key shows the line it is typed in.
  await page.keyboard.press("x");
  await waitForText(/DOLLY-SCROLL-099/);
  await page.keyboard.press("Backspace");
  await clearSelection();

  await snapshotDisplay(page);
  const evidence = await page.evaluate(() => {
    const canvas = displaySnapshot;
    const pixels = canvas.getContext("2d").getImageData(0, 0, canvas.width, canvas.height).data;
    const transport = __dolly.transport, geometry = transport.geometry();
    const count = (color, left = 0, top = 0, width = canvas.width, height = canvas.height) => {
      let total = 0;
      for (let y = top; y < top + height; y++) for (let x = left; x < left + width; x++) {
        const index = (y * canvas.width + x) * 4;
        if (color.every((value, channel) => pixels[index + channel] === value)) total++;
      }
      return total;
    };
    const dataset = document.documentElement.dataset;
    return {
      pixels: canvas.width * canvas.height,
      opaque: pixels.filter((value, index) => index % 4 === 3 && value === 255).length,
      background: count([38, 38, 38]), foreground: count([232, 227, 215]), accent: count([242, 212, 92]),
      cursorAccent: count([242, 212, 92], geometry.paddingX + geometry.cursorCol * geometry.cellWidth,
        geometry.paddingY + geometry.cursorRow * geometry.cellHeight, geometry.cellWidth, geometry.cellHeight),
      cursorCell: geometry.cellWidth * geometry.cellHeight,
      cols: Number(dataset.terminalCols), rows: Number(dataset.terminalRows),
      expectedCols: Math.floor((canvas.width - 2 * geometry.paddingX) / geometry.cellWidth),
      expectedRows: Math.floor((canvas.height - 2 * geometry.paddingY) / geometry.cellHeight),
      terminal: dataset.terminal, canvasVisible: !document.querySelector("#display").hidden,
      logHidden: document.querySelector("#bootstrap-log").hidden,
    };
  });
  assert.equal(evidence.opaque, evidence.pixels);
  assert.ok(evidence.background > evidence.pixels / 2 && evidence.foreground > 100 && evidence.accent > 10, JSON.stringify(evidence));
  assert.ok(evidence.cursorAccent > evidence.cursorCell / 2, "block cursor is not drawn");
  assert.deepEqual([evidence.cols, evidence.rows], [evidence.expectedCols, evidence.expectedRows]);
  assert.deepEqual([evidence.terminal, evidence.canvasVisible, evidence.logHidden], ["ghostty-rgba-wasm", true, true]);
  await page.keyboard.press("F11");
  await page.waitForFunction(() => !document.fullscreenElement);
  // The terminal takes the window's grid a frame or more after the page has
  // left fullscreen, and that resize reflows what is on the screen: cells
  // that hold only a background are content to Ghostty and wrap.
  await page.waitForFunction(({ cols, rows }) => {
    const now = __dolly.transport.dimensions();
    return now.cols === cols && now.rows === rows;
  }, windowed);

  // Text, spaces and erased cells share their RGB or palette background.
  assert.equal(await submit("printf '\\033[48;2;20;22;27m\\033[2J\\033[HXX  XX\\033[K\\033[3;1H\\033[48;5;24mXX  XX\\033[K\\033[0m\\033[5;1H'"), 0);
  await waitForDisplay(page, () => {
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    const context = displaySnapshot.getContext("2d");
    return JSON.stringify([[0, 0], [2, 0], [10, 0], [10, 1], [0, 2], [2, 2], [10, 2]].map(([x, y]) =>
      [...context.getImageData(paddingX + x * cellWidth, paddingY + y * cellHeight, 1, 1).data])) ===
      JSON.stringify([...Array(4).fill([20, 22, 27, 255]), ...Array(3).fill([0, 95, 135, 255])]);
  });
  assert.equal(await submit("printf '\\033[0m\\033[2J\\033[H'"), 0);

  // Chinese, Korean, Japanese and emoji are glyphs of the fallback fonts, each
  // its own over two cells; a character no font has is the box (U+20000).
  assert.equal(await submit("printf '\\033[2J\\033[H\\346\\227\\245\\346\\234\\254\\352\\260\\200\\343\\201\\202" +
    "\\360\\237\\231\\202\\360\\237\\230\\200\\360\\240\\200\\200\\n'"), 0);
  await waitForText(/^日本가あ🙂😀𠀀$/m);
  await clearSelection();
  await snapshotDisplay(page);
  assert.equal(await page.evaluate(() => {
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    const context = displaySnapshot.getContext("2d");
    return new Set([0, 2, 4, 6, 8, 10, 12].map(column => [...context.getImageData(paddingX + column * cellWidth,
      paddingY, 2 * cellWidth, cellHeight).data].join())).size;
  }), 7);
  assert.equal(await submit("printf '\\033[2J\\033[H'"), 0);

  // Kitty graphics: a PNG of 2x2 red pixels shown over 4x2 cells at the
  // cursor, without a reply (q=2), then deleted.
  const red = "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGP4z8AARAwQCgAf7gP9i18U1AAAAABJRU5ErkJggg==";
  assert.equal(await submit(`printf '\\033[2J\\033[H\\033_Ga=T,f=100,c=4,r=2,q=2;${red}\\033\\\\'`), 0);
  await waitForDisplay(page, () => {
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    const context = displaySnapshot.getContext("2d");
    const pixel = (x, y) => [...context.getImageData(paddingX + x * cellWidth + 2, paddingY + y * cellHeight + 2, 1, 1).data];
    return [[0, 0], [3, 0], [0, 1], [3, 1]].every(([x, y]) => pixel(x, y).join() === "255,0,0,255") &&
      pixel(5, 0).join() !== "255,0,0,255";
  });
  assert.equal(await submit("printf '\\033_Ga=d,q=2\\033\\\\\\033[2J\\033[H'"), 0);

  const probe = "/tmp/terminal-ui";
  assert.equal(await submit(`curl -fsS ${server.origin}/fixture/terminal-ui.c -o ${probe}.c && cc ${probe}.c -o ${probe}`), 0);
  // Shifted text and Escape arrive as kitty keyboard protocol sequences.
  const keys = start(`${probe} keys`);
  await waitForText(/DOLLY-KEYS-READY/);
  await keyboard.focus();
  for (const key of ["Shift+Semicolon", "Shift+KeyA", "Shift+Slash", "Shift+Minus", "Escape"]) await page.keyboard.press(key);
  assert.equal(await keys, 0);
  assert.equal(await submit(`${probe} discipline`), 0, "termios output flags must round-trip and move Ghostty's cursor");
  // A program that clears ISIG (raw mode) reads Ctrl+C as the byte 0x03.
  const raw = start(`${probe} raw`);
  await waitForText(/DOLLY-RAW-READY/);
  await keyboard.focus();
  await page.keyboard.press("Control+c");
  assert.equal(await raw, 0);
  // A program that reads keys with VMIN 0 (kilo's raw mode) gets none at once
  // or after VTIME, and the key typed within it.
  const vmin = start(`${probe} vmin0`);
  await waitForText(/DOLLY-VMIN-READY/);
  await keyboard.focus();
  await page.keyboard.press("k");
  assert.equal(await vmin, 0);

  // A program that asks for the mouse reads the pointer's motion, its
  // buttons and the wheel where the pointer is, while Shift and a drag still
  // select: the screen is read so while it asks. The browser's menu and the
  // middle button's actions give way to it, and are the browser's with Shift
  // and when no program asks.
  await page.evaluate(() => {
    window.menus = [];
    for (const type of ["contextmenu", "auxclick"]) {
      addEventListener(type, event => menus.push(`${type} ${event.button} ${event.shiftKey ? "shift " : ""}${event.defaultPrevented}`));
    }
  });
  const shiftedMenu = () => page.evaluate(() => document.querySelector("#display").dispatchEvent(
    new MouseEvent("contextmenu", { button: 2, shiftKey: true, bubbles: true, cancelable: true })));
  const mouse = start(`${probe} mouse`);
  await waitForText(/DOLLY-MOUSE-READY/);
  await page.waitForFunction(() => document.querySelector("#display").style.cursor === "default");
  await shiftedMenu();
  // The page point of a cell's centre, counted from 0.
  const cellPoint = (column, row) => page.evaluate(([column, row]) => {
    const canvas = document.querySelector("#display"), bounds = canvas.getBoundingClientRect();
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    return [bounds.left + (paddingX + cellWidth * (column + 0.5)) * bounds.width / canvas.width,
      bounds.top + (paddingY + cellHeight * (row + 0.5)) * bounds.height / canvas.height];
  }, [column, row]);
  const [x, y] = await cellPoint(4, 2);
  await page.mouse.move(x, y);
  for (const button of ["left", "right", "middle"]) {
    await page.mouse.down({ button });
    await page.mouse.up({ button });
  }
  await page.mouse.wheel(0, (await page.evaluate(() => __dolly.transport.geometry())).cellHeight);
  assert.equal(await mouse, 0);
  assert.match(await text(), /DOLLY-MOUSE 5;3/);
  const asked = await page.evaluate(() => menus.splice(0));
  assert.ok(["contextmenu 2 shift false", "contextmenu 2 true", "auxclick 1 true"].every(entry => asked.includes(entry)), asked.join("; "));
  // A wheel with no move before it, as from a pointer that came in without one, acts where it is.
  const wheel = start(`${probe} wheel`);
  await waitForText(/DOLLY-WHEEL-READY/);
  await page.evaluate(([x, y]) => document.querySelector("#display").dispatchEvent(new WheelEvent("wheel",
    { clientX: x, clientY: y, deltaY: 3, deltaMode: WheelEvent.DOM_DELTA_LINE, bubbles: true, cancelable: true })),
  await cellPoint(9, 2));
  assert.equal(await wheel, 0, await text());
  assert.match(await text(), /DOLLY-WHEEL 10;3/);
  await page.waitForFunction(() => document.querySelector("#display").style.cursor === "text");
  await page.mouse.click(x, y, { button: "right" });
  await shiftedMenu();
  const unasked = await page.evaluate(() => menus);
  assert.ok(unasked.includes("contextmenu 2 false") && unasked.includes("contextmenu 2 shift false") &&
    !unasked.some(entry => entry.endsWith("true")), unasked.join("; "));

  // A program that reads a line gets it as typed: echoed, Backspace and Ctrl+U
  // erase, Enter ends it, Ctrl+D on an empty line ends the input. Slop's own
  // editor reads the same keys raw, and its read builtin takes a line.
  assert.equal(await submit("printf '\\033[2J\\033[H'"), 0);
  const lines = start("cat > /tmp/typed-lines");
  await page.waitForFunction(() => __dolly.terminal.foregroundInterruptible());
  await keyboard.focus();
  await page.keyboard.type("onx");
  await page.keyboard.press("Backspace");
  await page.keyboard.press("Enter");
  await page.keyboard.type("gone");
  await page.keyboard.press("Control+u");
  await page.keyboard.type("two");
  await page.keyboard.press("Enter");
  await waitForText(/^on\ntwo$/m);
  await page.keyboard.press("Control+d");
  assert.equal(await lines, 0);
  assert.equal(await submit("test \"$(cat /tmp/typed-lines)\" = \"$(printf 'on\\ntwo')\""), 0);
  const reading = start("read word && test \"$word\" = yes");
  // Typed keys and a submitted command reach the shell by two paths: type once
  // the command is on the line.
  await waitForText(/read word && test "\$word" = yes$/m);
  await page.keyboard.type("yes");
  await page.keyboard.press("Enter");
  assert.equal(await reading, 0);

  // Reading and copying the selection while a child sleeps keeps queued
  // typed text, a paste and terminal query replies for that child.
  for (const argument of name === "chromium" ? ["", "query", "partial"] : [""]) {
    assert.equal(await submit("printf '\\033[2J\\033[H'"), 0);
    await clearSelection();
    const sleeping = start(`${probe} ${argument}`);
    await page.waitForFunction(() => __dolly.terminal.foregroundInterruptible());
    await page.waitForTimeout(300);
    if (argument === "") await page.keyboard.type("typed");
    else assert.equal(await page.evaluate(() => __dolly.input("typed")), true);
    assert.equal(await page.evaluate(() => __dolly.paste("PASTED")), true);
    const started = performance.now();
    await waitForText(argument === "partial" ? /DOLLY-UI-PRIMED/ : /DOLLY-UI-PREFIX/);
    assert.ok(performance.now() - started < 4000, "selection must not wait for the sleeping child");
    assert.equal(sleeping.settled, false);
    if (argument === "") {
      // More than a ring of UI events recycles slots behind unread input.
      for (let batch = 0; batch < 24; batch++) {
        assert.equal(await page.evaluate(async () => {
          for (let i = 0; i < 32; i++) if (!await __dolly.inputTransport.pushScroll(i % 2 ? 0.001 : -0.001, 1)) return false;
          return true;
        }), true, "UI events accumulated behind unread input");
        await page.waitForTimeout(30);
      }
    }
    await page.evaluate(() => delete document.documentElement.dataset.clipboard);
    await page.keyboard.press("Control+Shift+C");
    await page.waitForFunction(() => document.documentElement.dataset.clipboard === "copied");
    assert.match(await clipboard(), /DOLLY-UI-PREFIX/);
    assert.equal(await sleeping, 0, `probe ${argument}`);
  }

  // A new surface and a new font size each send SIGWINCH with the terminal's new grid.
  const grid = () => page.evaluate(() => { const { cols, rows } = __dolly.transport.dimensions(); return `${cols}x${rows}`; });
  const reported = async change => (await text()).match(new RegExp(`DOLLY-GRID-${change} (\\d+x\\d+)`))[1];
  const resizing = start(`${probe} resize`), viewport = page.viewportSize(), before = await grid();
  await waitForText(/DOLLY-RESIZE-READY/);
  await page.setViewportSize({ width: viewport.width - 200, height: viewport.height - 100 });
  await waitForText(/DOLLY-GRID-0/);
  assert.notEqual(await grid(), before);
  assert.equal(await reported(0), await grid(), "the surface's grid");
  await keyboard.focus();
  await page.keyboard.press("Control+Minus");
  await waitForText(/DOLLY-GRID-1/);
  assert.equal(await reported(1), await grid(), "the font size's grid");
  assert.notEqual(await reported(1), await reported(0));
  assert.equal(await resizing, 0);
  await page.keyboard.press("Control+Shift+Equal");
  await page.setViewportSize(viewport);
  await page.waitForFunction(before => { const { cols, rows } = __dolly.transport.dimensions(); return `${cols}x${rows}` === before; }, before);

  // A full-screen program exits between the press and the drag of the gesture
  // that reads the screen. A drag cannot extend a selection begun on the
  // screen the program left, so the gesture selects nothing and is made again.
  const alternate = start(`foreground ${probe} alternate`);
  await waitForText(/DOLLY-ALTERNATE-SCREEN/);
  assert.match(await page.evaluate(() => {
    const { inputTransport: transport, terminal } = __dolly, pushPointer = transport.pushPointer, program = terminal.foregroundPid();
    // The first drag sends the program its key and is held back until the
    // program has left its screen and exited.
    transport.pushPointer = async function (x, y, action, event) {
      if (action === 2) {
        transport.pushPointer = pushPointer;
        await transport.pushText("q");
        for (const deadline = performance.now() + 5000; terminal.foregroundPid() === program && performance.now() < deadline;) {
          await new Promise(resolve => setTimeout(resolve, 10));
        }
      }
      return pushPointer.call(this, x, y, action, event);
    };
    return __dolly.visibleTerminalText();
  }), /DOLLY-ALTERNATE-LEFT/);
  assert.equal(await alternate, 0);

  // The owner of the input lease receives every pointer and scroll record.
  const leased = () => page.evaluate(() => [__dolly.graphicsActive, __dolly.inputTransport.leased()]);
  const lease = start(`${probe} lease`);
  await page.waitForFunction(() => __dolly.graphicsActive && __dolly.inputTransport.leased());
  assert.equal(await page.evaluate(async () => {
    const transport = __dolly.inputTransport;
    return await transport.pushPointer(20, 20, 1, {}) && await transport.pushPointer(40, 20, 2, {}) &&
      await transport.pushPointer(40, 20, 0, {}) && await transport.pushScroll(1, 1);
  }), true);
  // The page learns of a lease's end by message, after the shell's result.
  const released = () => page.waitForFunction(() => !__dolly.graphicsActive && !__dolly.inputTransport.leased());
  assert.equal(await lease, 0);
  await released();
  // Exit ends the leases their owner never released.
  assert.equal(await submit(`${probe} lease-exit`), 0);
  await released();
  // A program that only draws reads its keys from the terminal, whose
  // selection the pointer cannot change under the program's frame.
  const drawing = start(`${probe} draw`);
  await page.waitForFunction(() => __dolly.graphicsActive);
  assert.deepEqual(await leased(), [true, false]);
  await page.evaluate(async () => {
    await __dolly.inputTransport.pushPointer(20, 20, 1, {});
    await __dolly.inputTransport.pushPointer(400, 200, 2, {});
    await __dolly.inputTransport.pushPointer(400, 200, 0, {});
  });
  await page.waitForFunction(() => __dolly.inputTransport.inputIdle());
  assert.equal(await page.evaluate(() => __dolly.copySelection()), null);
  await keyboard.focus();
  await page.keyboard.press("q");
  assert.equal(await drawing, 0);
  assert.equal(await submit(`rm ${probe} ${probe}.c`), 0);
});
