// cher's windows on the landing (demos/cher/desk.mojo, demos/cher/tabs.c). On a desktop's page a
// tile's window opens framed over home: home's tab leaves home alone (the terminal minimized), the
// Files tile opens its window, the terminal's tab brings the terminal back, and both show with title
// bars, the focused one's in the accent; each control does what it says (maximize and back,
// fullscreen and the bar's square back, minimize and the tab, close), a title bar drags its window and
// maximizes it by a double press, an edge follows the pointer, a window dropped
// at the screen's edge takes that half,
// and on a page above the display's largest screen cher draws the largest that fits. On a phone's page
// each window is a workspace: a finger dragged sideways along the bar shows half of each workspace at its
// midpoint, a lift past half lands on the terminal's, and a short fast flick back lands on home's. Prints frames shown per display frame and the longest gap while a
// title bar is dragged and while a finger swipes.
// Usage: node demos/landing/test/windows-browser.mjs [chromium|firefox ...]
import assert from "node:assert/strict";
import { delay } from "../../browser.mjs";
import { browserTest, phone, phoneContext } from "../../../test/browser.mjs";
import { accent, arrive, home, noCard, openTile, share, shell, tiles, until } from "./landing.mjs";

const shade = [0x3a, 0x3a, 0x3a];

// cher's state: the one shown, whether windows open framed, and each window with its flags and frame.
async function cher(page) {
  const text = (await shell(page, "cat /tmp/cher/state")).output;
  const windows = [...text.matchAll(/^window (\d+) (\d+) (\S+) (-?\d+) (-?\d+) (\d+) (\d+) ?(.*)$/gm)].map(
    ([, id, workspace, flags, x, y, width, height, title]) => ({ id: Number(id), workspace: Number(workspace), flags: flags.split(","),
      x: Number(x), y: Number(y), width: Number(width), height: Number(height), title }));
  return { text, shown: Number(text.match(/^shown (\d+)$/m)?.[1]), framed: /^windows framed$/m.test(text), windows };
}
const windowOf = async (page, id) => (await cher(page)).windows.find(window => window.id === id);

// What a press on the bar does where (/tmp/cher/bar): the part of it that sends the command.
async function barTarget(page, command) {
  const lines = (await shell(page, "cat /tmp/cher/bar")).output.trim().split("\n");
  const found = lines.map(line => line.split(" ")).find(([, , ...words]) => words.join(" ") === command);
  return found && { x: Number(found[0]), width: Number(found[1]) };
}

// The share of a box of cher's frame near a colour, leaving out the pixels inside `over`.
const shareBeside = (page, box, colour, over) => page.evaluate(async ([box, [red, green, blue], over]) => {
  const image = await __dolly.frame();
  let near = 0, counted = 0;
  for (let y = box.y; y < box.y + box.height; y++) {
    for (let x = box.x; x < box.x + box.width; x++) {
      if (over && x >= over.x && x < over.x + over.width && y >= over.y && y < over.y + over.height) continue;
      const at = (y * image.width + x) * 4;
      counted++;
      if (Math.abs(image.data[at] - red) < 24 && Math.abs(image.data[at + 1] - green) < 24 && Math.abs(image.data[at + 2] - blue) < 24) near++;
    }
  }
  return counted ? near / counted : 0;
}, [box, colour, over]);

// The page's frames counted on each animation frame from start() to stop(): frames shown per display
// frame and the longest time between two shown.
const watch = page => page.evaluate(() => {
  const marks = [];
  let running = true;
  const tick = time => {
    marks.push([time, Number(document.documentElement.dataset.frameSequence)]);
    if (running) requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
  globalThis.windowsTestStop = () => { running = false; return marks; };
});
async function watched(page) {
  const marks = await page.evaluate(() => windowsTestStop());
  let shown = 0, gap = 0, last = marks[0][0];
  for (let i = 1; i < marks.length; i++) {
    if (marks[i][1] === marks[i - 1][1]) continue;
    shown++;
    gap = Math.max(gap, marks[i][0] - last);
    last = marks[i][0];
  }
  return `${shown} frames in ${marks.length - 1} display frames (${(shown / Math.max(1, marks.length - 1)).toFixed(2)} a display frame), longest gap ${gap.toFixed(0)} ms`;
}

for (const device of ["desktop", "phone"]) {
  await browserTest(`cher's windows on a ${device}`, { image: "landing", launch: noCard, timeout: 600_000 }, async ({ name: browser, server, open }) => {
    const { page } = await open({ prompt: null, context: device === "phone" ? phoneContext(browser) : { viewport: { width: 1280, height: 800 } } });
    const { box, homeTab } = await arrive(page, Date.now(), server);
    const scale = await page.evaluate(() => devicePixelRatio);
    const px = css => Math.floor(css * scale);
    const point = (x, y) => [box.x + x * box.scale, box.y + y * box.scale];
    const click = (x, y) => page.mouse.click(...point(x, y));
    const clickBar = async command => {
      const target = await until(`the bar's ${command}`, () => barTarget(page, command), 10_000);
      await click(target.x + target.width / 2, px(4));
    };
    let state = await cher(page);
    const terminal = state.windows.find(window => window.title.startsWith("terminal"));
    assert.ok(terminal, state.text);

    if (device === "phone") {
      // The terminal in the accent, so that its workspace shows apart from home's; then home.
      assert.ok(!state.framed && terminal.flags.includes("full"), state.text);
      await page.keyboard.type("printf '\\033[43m\\033[2J%3000s\\n' ''\n", { delay: 10 });
      const middle = { x: px(40), y: Math.round(box.frame.height * 0.3), width: box.frame.width - px(80), height: Math.round(box.frame.height * 0.4) };
      await until("the terminal in the accent", async () => await share(page, middle, accent) > 0.8);
      await home(page, homeTab);
      const fingers = await phone(browser, page);
      const width = box.frame.width, y = px(22);  // The bar, 44 CSS pixels high.
      const finger = x => point(x, y);
      // Dragged sideways by half the screen and held: home's right half on the left, the terminal's
      // left half on the right.
      await watch(page);
      await fingers.fingers("touchStart", [finger(width * 0.75)]);
      for (let step = 1; step <= 20; step++) {
        await fingers.fingers("touchMove", [finger(width * (0.75 - 0.5 * step / 20))]);
        await delay(16);
      }
      const swiped = await watched(page);
      console.log(`cher's windows on a phone, ${browser}: swipe: ${swiped}`);
      const left = { ...middle, width: Math.round(width * 0.4) - px(40) }, right = { ...left, x: Math.round(width * 0.55) };
      let sides = [];
      await until("half of each workspace at the midpoint", async () => {
        sides = [await share(page, left, accent), await share(page, right, accent)];
        return sides[0] < 0.3 && sides[1] > 0.8;
      }, 5_000).catch(error => { throw new Error(`${error.message}: ${sides[0]} of home's half, ${sides[1]} of the terminal's in the accent`); });
      // Lifted past half, still: the terminal's workspace.
      await fingers.fingers("touchMove", [finger(width * 0.2)]);
      await delay(200);
      await watch(page);
      await fingers.fingers("touchEnd", [finger(width * 0.2)]);
      await until("the terminal's workspace after a lift past half", async () => (await cher(page)).shown === terminal.workspace);
      await until("the terminal whole", async () => await share(page, middle, accent) > 0.8);
      const settled = await watched(page);
      console.log(`cher's windows on a phone, ${browser}: settle: ${settled}`);
      // A short fast flick back: home's.
      await fingers.fingers("touchStart", [finger(width * 0.3)]);
      for (let step = 1; step <= 3; step++) {
        await fingers.fingers("touchMove", [finger(width * (0.3 + 0.05 * step))]);
        await delay(16);
      }
      await fingers.fingers("touchEnd", [finger(width * 0.45)]);
      await until("home after a flick", async () => (await cher(page)).shown === 1, 10_000)
        .catch(async error => { throw new Error(`${error.message}; cher's state:\n${(await cher(page)).text}`); });
      return;
    }

    // A desktop: windows framed over home, the terminal focused.
    assert.ok(state.framed && terminal.workspace === 1 && terminal.flags.includes("focused") && !terminal.flags.includes("full"), state.text);
    const title = px(24), control = px(28);
    const press = (window, which) => click(window.x + window.width - (4 - which) * control + control / 2, window.y + title / 2);
    // Home's tab: home alone. Files from its tile, over home; the terminal again by its tab.
    await click(homeTab.x + 6, homeTab.y + 4);
    await until("the terminal minimized", async () => (await windowOf(page, terminal.id)).flags.includes("minimized"));
    await openTile(page, box, "Files", null);
    const files = await until("the Files window", async () => (await cher(page)).windows.find(window => window.title.startsWith("adele")), 120_000);
    await clickBar(`window ${terminal.id}`);
    await until("the terminal shown and focused", async () => {
      const { flags } = await windowOf(page, terminal.id);
      return flags.includes("focused") && !flags.includes("minimized");
    });
    // Both show, each with its title bar: the focused one's in the accent, the other's in the shade.
    state = await cher(page);
    const [top, under] = [state.windows.find(window => window.id === terminal.id), state.windows.find(window => window.id === files.id)];
    const bar = window => ({ x: window.x, y: window.y, width: window.width, height: title });
    // The state is written before the frame that shows it is painted: the frame is waited for.
    await until(`the terminal's title bar in the accent: ${JSON.stringify(top)}`, async () => await shareBeside(page, bar(top), accent) > 0.6, 10_000);
    await until(`the Files title bar in the shade beside the terminal: ${JSON.stringify(under)}`,
      async () => await shareBeside(page, bar(under), shade, top) > 0.6, 10_000);
    // Window: maximized over the screen beside the bar, then back where it was.
    await press(top, 1);
    const area = { x: 0, y: px(30), width: box.frame.width, height: box.frame.height - px(30) };
    // Its size is the program's answer to the resize: waited for.
    const maximized = await until("the terminal maximized over the screen beside the bar", async () => {
      const window = await windowOf(page, terminal.id);
      return window.flags.includes("maximized") && window.x === area.x && window.y === area.y && window.width === area.width &&
        window.height === area.height && window;
    });
    await press(maximized, 1);
    await until("the terminal back where it was", async () => {
      const window = await windowOf(page, terminal.id);
      return !window.flags.includes("maximized") && window.x === top.x && window.y === top.y;
    });
    // Fullscreen: the whole screen beside the bar; the bar's square makes it a window again.
    await press(top, 2);
    await until("the terminal full", async () => (await windowOf(page, terminal.id)).flags.includes("full"));
    await clickBar("fullscreen");
    await until("the terminal a window again", async () => {
      const window = await windowOf(page, terminal.id);
      return !window.flags.includes("full") && window.x === top.x && window.y === top.y;
    });
    // Minimize: gone from the screen; its tab brings it back.
    await press(top, 0);
    await until("the terminal minimized by its control", async () => (await windowOf(page, terminal.id)).flags.includes("minimized"));
    await clickBar(`window ${terminal.id}`);
    await until("the terminal back by its tab", async () => (await windowOf(page, terminal.id)).flags.includes("focused"));
    // Its title bar dragged: the window follows.
    const from = point(top.x + px(60), top.y + title / 2);
    await page.mouse.move(...from);
    await page.mouse.down();
    await watch(page);
    for (let step = 1; step <= 30; step++) {
      await page.mouse.move(from[0] + step * 10, from[1] + step * 5);
      await delay(16);
    }
    const dragged = await watched(page);
    await page.mouse.up();
    await until("the terminal dragged", async () => {
      const window = await windowOf(page, terminal.id);
      return Math.abs(window.x - top.x - 300 / box.scale) <= 2 && Math.abs(window.y - top.y - 150 / box.scale) <= 2;
    });
    // Its left edge dragged: that edge follows the pointer, the right one stays.
    const drag = async (from, to) => {
      await page.mouse.move(...from);
      await page.mouse.down();
      await page.mouse.move(...to, { steps: 10 });
      await page.mouse.up();
    };
    const placed = await windowOf(page, terminal.id), side = placed.y + title + px(60), pulled = px(80);
    await drag(point(placed.x - px(3), side), point(placed.x - px(3) - pulled, side));
    await until("the terminal wider by its left edge", async () => {
      const window = await windowOf(page, terminal.id);
      return Math.abs(window.x - placed.x + pulled) <= 2 && Math.abs(window.width - placed.width - pulled) <= 2;
    });
    // Two presses on its title bar: maximized, and two more: back.
    const middleOfTitle = window => point(window.x + window.width / 3, window.y + title / 2);
    await page.mouse.dblclick(...middleOfTitle(await windowOf(page, terminal.id)));
    const large = await until("the terminal maximized by its title bar", async () => {
      const window = await windowOf(page, terminal.id);
      return window.flags.includes("maximized") && window.width === area.width && window;
    });
    await page.mouse.dblclick(...middleOfTitle(large));
    await until("the terminal a window by its title bar", async () => !(await windowOf(page, terminal.id)).flags.includes("maximized"));
    // Dropped at the screen's left edge: that half; at the top: maximized; dragged off: a window again.
    await drag(middleOfTitle(await windowOf(page, terminal.id)), point(1, area.y + area.height / 2));
    const half = await until("the terminal the left half", async () => {
      const window = await windowOf(page, terminal.id);
      return window.x === 0 && window.y === area.y && Math.abs(window.width - area.width / 2) <= 1 && window.height === area.height && window;
    });
    await drag(middleOfTitle(half), point(area.width / 2, area.y + 1));
    const whole = await until("the terminal maximized at the top", async () => {
      const window = await windowOf(page, terminal.id);
      return window.flags.includes("maximized") && window.width === area.width && window;
    });
    await drag(middleOfTitle(whole), point(area.width / 2, area.y + px(200)));
    await until("the terminal dragged off", async () => {
      const window = await windowOf(page, terminal.id);
      return !window.flags.includes("maximized") && Math.abs(window.width - half.width) <= 1 && window.y > area.y + px(100);
    });
    // Close: Files raised by its tab, then its close control; its tile is ready again.
    await clickBar(`window ${files.id}`);
    await until("Files focused", async () => (await windowOf(page, files.id)).flags.includes("focused"));
    await press(await windowOf(page, files.id), 3);
    await until("the Files window closed", async () => !(await windowOf(page, files.id)));
    await until("the Files tile ready again", async () => (await tiles(page)).Files.state === "ready");
    // A page taller than the display's largest screen (4096 by 2304), as an iPhone's is in device pixels:
    // cher draws the largest that fits, in the page's shape, and goes on.
    await page.setViewportSize({ width: 1000, height: 2600 });
    await until("cher's screen the largest there is", () => page.evaluate(() => document.querySelector("#display").height === 2304));
    await until("cher drawing it", async () => await share(page, { x: 0, y: 2000, width: 800, height: 300 }, [0x26, 0x26, 0x26]) > 0.3 &&
      (await cher(page)).windows.some(window => window.title === "home" && window.height > 2200));
    console.log(`cher's windows on a desktop, ${browser}: title bar drag: ${dragged}`);
  });
}
