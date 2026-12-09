import assert from "node:assert/strict";
import test from "node:test";
import { commands } from "../desktop/desktop.js";

test("A newline typed is a Return", () => {
  assert.deepEqual(commands({ type: "type", text: "a\nb" }).filter(([command]) => command !== "sleep"),
    [["type", "--", "a"], ["key", "Return"], ["type", "--delay", "100", "--", "b"]]);
});
