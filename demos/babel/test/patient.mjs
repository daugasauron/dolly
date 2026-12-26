import assert from "node:assert/strict";
import { delay } from "../../browser.mjs";

// A session's terminal on a busy machine. The page gives one reading 5 s and then throws: here it is read until PATTERN is there, with
// the test's own time as the only limit. run asks for the exit status alone, where the session's run reads the terminal each time.
export const patient = ({ text, submit }) => ({
  async shows(pattern) {
    for (;;) {
      const told = await text().catch(error => { if (!error.message.includes("terminal selection reset")) throw error; return ""; });
      const found = pattern.exec(told) ?? pattern.exec(told.replace(/\n/g, ""));
      if (found) return found;
      await delay(250);
    }
  },
  async run(command) { assert.equal(await submit(command), 0, command); },
});
