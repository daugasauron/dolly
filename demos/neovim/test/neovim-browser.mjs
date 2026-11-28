// Neovim, the nvim package installed into default, in Chrome and Firefox: a Unicode paste,
// the mode line, a resize it hears, :wq, the terminal's discipline after it exits, its shell,
// and Ctrl-C as its input.
// Usage: [DOLLY_BROWSER=firefox] node demos/neovim/test/neovim-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, snapshotDisplay } from "../../browser.mjs";

for (const browser of browsers) await demoTest("neovim", { image: "default", timeout: 600_000, browser }, async ({ open }) => {
  const { page, run, start, waitText, input } = await open();
  const ex = async command => {
    await page.keyboard.type(":");
    await input(command);
    await page.keyboard.press("Enter");
  };
  await run("amy install nvim");

  const scratch = "/tmp/dolly-neovim-test";
  await run(`mkdir ${scratch} && printf 'DOLLY-NVIM-READY\\n' > ${scratch}/edit.txt && clear`);
  let editor = start(`nvim --clean ${scratch}/edit.txt`);
  await waitText(/DOLLY-NVIM-READY/);
  await page.keyboard.type("ggi");
  assert.equal(await page.evaluate(() => __dolly.paste("Dolly 日本語\n")), true);
  await waitText(/Dolly 日本語/);
  // The mode line shows Insert mode until Escape, without another key or resize.
  const modeLine = async () => (await snapshotDisplay(page), page.evaluate(() => {
    const { paddingX, paddingY, cellWidth, cellHeight } = __dolly.transport.geometry();
    const pixels = displaySnapshot.getContext("2d").getImageData(
      paddingX, paddingY + (__dolly.transport.dimensions().rows - 1) * cellHeight, cellWidth * 12, cellHeight).data;
    let lit = 0;
    for (let i = 0; i < pixels.length; i += 4) if (pixels[i] > 100 && pixels[i + 1] > 100 && pixels[i + 2] > 100) lit++;
    return lit;
  }));
  const modeShown = async (shown, label) => {
    for (const deadline = Date.now() + 4000; (await modeLine() > 0) !== shown; await delay(100)) assert.ok(Date.now() < deadline, label);
  };
  await modeShown(true, "Insert mode is not visible");
  await page.keyboard.press("Escape");
  await modeShown(false, "Escape did not leave Insert mode");
  const before = await page.evaluate(() => __dolly.transport.dimensions());
  await page.setViewportSize({ width: 1000, height: 750 });
  await page.waitForFunction(({ cols, rows }) => __dolly.transport.dimensions().cols !== cols &&
    __dolly.transport.dimensions().rows !== rows, before);
  const dimensions = await page.evaluate(() => __dolly.transport.dimensions());
  await delay(500); // Neovim handles SIGWINCH on its next loop.
  await ex(`lua vim.fn.writefile({vim.o.columns .. 'x' .. vim.o.lines}, '${scratch}/size')`);
  await ex("wq");
  assert.equal(await editor.done, 0);
  await run(`test "$(cat ${scratch}/size)" = '${dimensions.cols}x${dimensions.rows}' && grep -q '^Dolly 日本語$' ${scratch}/edit.txt`);
  await run(`timeout 30 nvim --clean --headless ${scratch}/edit.txt -c 'lua assert(vim.api.nvim_get_current_line() == "Dolly 日本語")' -c quit`);
  // A normal exit restores the terminal's discipline: Ctrl+C interrupts a command again.
  const sleeping = start("sleep 30");
  await waitText(/\$ sleep 30\s*$/);
  await page.keyboard.press("Control+c");
  assert.equal(await sleeping.done, 130, "normal exit restores terminal discipline");
  await run(`timeout 30 nvim --headless -c 'lua assert(vim.o.shell == "/bin/slop"); assert(vim.fn.system("printf SLOP-NVIM") == "SLOP-NVIM")' -c quit`);
  await run("clear");
  editor = start(`nvim --clean ${scratch}/edit.txt`);
  await waitText(/Dolly 日本語/);
  await ex("sleep 30");
  await delay(100);
  // Neovim's raw mode clears ISIG: Ctrl-C is its input and ends the sleep.
  const interrupted = Date.now();
  await page.keyboard.press("Control+c");
  await delay(500);
  await ex("q");
  assert.equal(await editor.done, 0);
  assert.ok(Date.now() - interrupted < 15000, "Ctrl-C must end Neovim's thirty-second sleep");
  await run(`grep -q '^Dolly 日本語$' ${scratch}/edit.txt && rm -rf ${scratch}`);
});
