import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";
import * as A from "../host/input/abi.mjs";

// input@0's key records, from the page alone: AltGr, which browsers on Windows also report as
// Ctrl and Alt, is AltGraph without them, so AltGr+W types where Ctrl+Alt+W closes a window.
// AltGraph with Alt alone, as Option may be on macOS, keeps Alt.
await browserTest("input keys", { image: "system" }, async ({ browser, server }) => {
  const page = await browser.newPage();
  await page.goto(`${server.origin}/fixture/http.txt`);
  const modifiers = await page.evaluate(async () => {
    const { browser: input } = await import("/host/input/input.mjs");
    const records = [], canvas = document.createElement("canvas"), keyboard = document.createElement("textarea");
    document.body.append(canvas, keyboard);
    const record = message => { if (message.type === "input-key") records.push(message.modifiers); return Promise.resolve(true); };
    input({ mount: document.body, canvas, keyboard, showStatus() {}, claimsKey: () => false, framePoint: () => ({ x: 0, y: 0 }),
      send: record, ask: record, get() {} }).start();
    for (const init of [{ key: "|", ctrlKey: true, altKey: true, modifierAltGraph: true }, { key: "|", modifierAltGraph: true },
      { key: "∑", altKey: true, modifierAltGraph: true }, { key: "w", ctrlKey: true, altKey: true }]) {
      document.body.dispatchEvent(new KeyboardEvent("keydown", { code: "KeyW", bubbles: true, ...init }));
    }
    return records;
  });
  assert.deepEqual(modifiers, [A.DOLLY_INPUT_MOD_ALTGRAPH, A.DOLLY_INPUT_MOD_ALTGRAPH,
    A.DOLLY_INPUT_MOD_ALT | A.DOLLY_INPUT_MOD_ALTGRAPH, A.DOLLY_INPUT_MOD_CONTROL | A.DOLLY_INPUT_MOD_ALT]);
  await page.close();
});
