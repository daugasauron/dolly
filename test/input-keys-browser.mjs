import assert from "node:assert/strict";
import { browserTest } from "./browser.mjs";
import * as A from "../host/input/abi.mjs";
import { InputTransport } from "../host/input/input.mjs";

// input@0's modifiers, from the page alone: AltGr, which browsers on Windows also report as
// Ctrl and Alt, is AltGraph without them, so AltGr+W types where Ctrl+Alt+W closes a window.
// AltGraph with Alt alone, as Option may be on macOS, keeps Alt. A pointer record, written in
// the Worker from the page's copy of its event, follows the same rule.
const altGraphCases = [{ ctrlKey: true, altKey: true, modifierAltGraph: true }, { modifierAltGraph: true },
  { altKey: true, modifierAltGraph: true }, { ctrlKey: true, altKey: true }];
const expected = [A.DOLLY_INPUT_MOD_ALTGRAPH, A.DOLLY_INPUT_MOD_ALTGRAPH,
  A.DOLLY_INPUT_MOD_ALT | A.DOLLY_INPUT_MOD_ALTGRAPH, A.DOLLY_INPUT_MOD_CONTROL | A.DOLLY_INPUT_MOD_ALT];

await browserTest("input keys", { image: "system" }, async ({ browser, server }) => {
  const page = await browser.newPage();
  await page.goto(`${server.origin}/fixture/http.txt`);
  const { keys, pointers } = await page.evaluate(async cases => {
    const { browser: input } = await import("/host/input/input.mjs");
    const keys = [], pointers = [], canvas = document.createElement("canvas"), keyboard = document.createElement("textarea");
    document.body.append(canvas, keyboard);
    const record = message => {
      if (message.type === "input-key") keys.push(message.modifiers);
      if (message.type === "input-pointer") pointers.push(message.event);
      return Promise.resolve(true);
    };
    const host = input({ mount: document.body, canvas, keyboard, showStatus() {}, claimsKey: () => false,
      framePoint: () => ({ x: 0, y: 0 }), send: record, ask: record, get() {} });
    host.start();
    for (const init of cases) {
      document.body.dispatchEvent(new KeyboardEvent("keydown", { key: "|", code: "KeyW", bubbles: true, ...init }));
      await host.page.inputTransport.pushPointer(0, 0, host.page.inputTransport.pointerActions.press,
        new PointerEvent("pointerdown", init));
    }
    return { keys, pointers };
  }, altGraphCases);
  assert.deepEqual(keys, expected);
  const transport = new InputTransport(new SharedArrayBuffer(4096), 64, 2048, { eventCapacity: 8, pasteCapacity: 1024 });
  const records = pointers.map((event, index) => {
    assert.equal(transport.pushPointer(0, 0, A.DOLLY_POINTER_ACTION_PRESS, event), true);
    return transport.view.getUint32(64 + A.DOLLY_INPUT_HEADER_SIZE + index * A.DOLLY_INPUT_EVENT_SIZE + 8, true);
  });
  assert.deepEqual(records, expected);
  await page.close();
});
