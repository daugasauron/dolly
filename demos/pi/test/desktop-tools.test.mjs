import assert from "node:assert/strict";
import { chmod, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import desktopTools, { commands } from "../desktop/desktop.js";

// Host stand-ins for xdotool, which reports $ACTIVE as the focused window and logs the rest, and
// x11-shot, which writes a PNG header of a 1x1 screen.
const root = await mkdtemp(join(tmpdir(), "dolly-desktop-tools-"));
const log = join(root, "xdotool.log");
await writeFile(join(root, "xdotool"), `#!/bin/sh\n[ "$1" = getactivewindow ] && exec echo "$ACTIVE"\necho "$*" >> ${log}\n`);
await writeFile(join(root, "x11-shot"), "#!/bin/sh\nprintf '\\211PNG\\r\\n\\032\\n\\0\\0\\0\\rIHDR\\0\\0\\0\\001\\0\\0\\0\\001' > \"$1\"\n");
await Promise.all(["xdotool", "x11-shot"].map(name => chmod(join(root, name), 0o755)));
Object.assign(process.env, { PATH: `${root}:${process.env.PATH}`, WINDOWID: "7", ACTIVE: "7" });
test.after(() => rm(root, { recursive: true, force: true }));

const tools = new Map();
desktopTools({ on() {}, registerTool: tool => tools.set(tool.name, tool) });
const act = (...actions) => tools.get("desktop").execute("call", { actions });

test("Keys and text never reach Pi's own terminal, but the window manager's chords do", async () => {
  await assert.rejects(act({ type: "key", keys: "Escape" }), /action 1: the keyboard is on your own terminal/);
  await assert.rejects(act({ type: "click", x: 1, y: 1 }, { type: "type", text: "hi" }), /action 2: /);
  await assert.rejects(act({ type: "key", keys: "ctrl+alt+w" }), /your own terminal/);
  assert.match((await act({ type: "key", keys: "ctrl+alt+s" })).content[0].text, /^Did 1 action\(s\); the screen now, 1x1\.$/);
  process.env.ACTIVE = "8";
  await act({ type: "key", keys: "Escape" });
  assert.deepEqual((await readFile(log, "utf8")).split("\n").filter(line => line.startsWith("key")),
    ["key --delay 40 -- ctrl+alt+s", "key --delay 40 -- Escape"]);
});

test("A newline typed is a Return", () => {
  assert.deepEqual(commands({ type: "type", text: "a\nb" }).filter(([command]) => command !== "sleep"),
    [["type", "--", "a"], ["key", "Return"], ["type", "--delay", "100", "--", "b"]]);
});
