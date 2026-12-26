// Every example of the guide, each in a session of its own: amy installs the package into the default image, then the line runs
// in an empty folder, as somebody would type it, and says something (clip, which copies, does not). One that takes the terminal, or asks a site that is not ours, is only looked for.
// Usage: [DOLLY_BROWSER=firefox] node demos/enya/test/guide-browser.mjs [PACKAGE...]
import assert from "node:assert/strict";
import { demoTest, installProbe, writeCommand } from "../../browser.mjs";
import { rows } from "../guide.mjs";

const wanted = process.argv.slice(2);
const waits = new Set(["pi", "nvim", "dte", "vi", "tmux", "less", "secretenv"]);

// A library's line, "#include <png.h>; cc a.c -lpng", with the program it means.
const written = use => {
  const [includes, compile] = use.split("; ");
  return `printf '%s\\n' ${includes.split(/ (?=#)/).map(line => `'${line}'`).join(" ")} 'int main(void) { return 0; }' > ${compile.split(" ")[1]}; ${compile}; ./a.out`;
};

await demoTest("guide", { image: "default", timeout: 3_600_000, browser: process.env.DOLLY_BROWSER ?? "chromium" }, async ({ open }) => {
  const failed = [];
  const { run, page } = await open();
  await run("amy install amy-guide && amy-guide > list && grep -q '  jq ' list && grep -q ', libraries' list && amy-guide convert a picture | grep -q imagemagick && amy-guide jq | grep -q '\\$ echo'");
  await page.context().close();
  for (const { name, use } of rows.filter(row => row.use && (!wanted.length || wanted.includes(row.name)))) {
    const command = use.startsWith("$ ") ? use.slice(2) : written(use);
    const first = command.split(" ")[0];
    const line = waits.has(first) || command.includes("https://") || first === "npm" ? `command -v ${first}` : command;
    // whitney's windows are aretha@0's, which a running session cannot add: it starts in an image that has them, as cher does.
    const { run, page } = await open(name === "whitney" ? await installProbe("amy", name) : undefined);
    try {
      await run(`amy installed | grep -q '^${name} ' || amy install ${name}`);
      if (use.startsWith("#include")) await run("amy install cc");
      await run(`mkdir /tmp/example && cd /tmp/example && ${writeCommand("line", line)} && { /bin/slop -e line > /tmp/said 2>&1 || { cat /tmp/said; false; }; }`);
      if (use.startsWith("$ ") && name !== "clip") await run("test -s /tmp/said");
      console.log(`${name}: ran`);
    } catch (error) {
      failed.push(name);
      console.log(`${name}: ${String(error.message).slice(-600)}`);
    }
    await page.context().close();
  }
  assert.deepEqual(failed, []);
});
