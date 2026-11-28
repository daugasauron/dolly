// GNU Emacs, the emacs package installed into a default-based session, in Chrome and Firefox:
// in batch mode it runs Slop and writes a file; started from the shell, it edits and saves a
// file, M-! runs Slop, C-g (the interrupt key Emacs sets) ends a running command, and C-x C-c
// gives the shell back.
// Usage: [DOLLY_BROWSER=firefox] node demos/emacs/test/emacs-browser.mjs
import assert from "node:assert/strict";
import { browsers } from "../../browsers.mjs";
import { demoTest, shellPrompt } from "../../browser.mjs";
import { siteReference } from "../../../page/static-asset.mjs";

const file = "/tmp/dolly-emacs-test.txt";

for (const browser of browsers) {
  const { default: catalog } = await import("../../../dist/dolly-images.json", { with: { type: "json" } });
  const pin = name => {
    const { dollyfile, sha256 } = catalog.images.find(definition => definition.image === name);
    return `${siteReference(dollyfile)} ${sha256}`;
  };
  // Host requirements are never inherited: the probe restates default's.
  const hosts = catalog.images.find(definition => definition.image === "default").hostRequirements;
  const recipe = ["DOLLY 8", "APPLICATION emacs-probe", ...hosts.map(host => `REQUIRES HOST ${host}`),
    `FROM ${pin("default")}`, `INSTALL ${pin("emacs")}`,
    "ENTRY /bin/foreground -i /bin/slop", ""].join("\n");
  await demoTest("emacs", { image: "default", timeout: 600_000, browser }, async ({ open }) => {
    const { page, run, start, waitText, input } = await open({ path: "/custom/rebuild/", prompt: shellPrompt,
      setup: page => page.addInitScript(recipe => sessionStorage.setItem("dolly-custom-source", recipe), recipe) });
    await run("test \"$(emacs --batch --eval '(princ (shell-command-to-string \"printf PACKAGE-$((6 * 7))\"))')\" = PACKAGE-42");
    await run(`emacs --batch --eval '(with-temp-file "${file}" (insert "saved"))' && test "$(cat ${file})" = saved && rm ${file}`);

    const keys = async (...sequence) => { for (const key of sequence) await page.keyboard.press(key); };
    const editor = start("emacs -Q");
    await waitText(/GNU Emacs/);
    await keys("Control+x", "Control+f");
    await waitText(/Find file:/);
    await input(`${file}\r`);
    await waitText(/dolly-emacs-test\.txt/);
    await input("Dolly Emacs 日本語");
    await keys("Control+x", "Control+s");
    await waitText(/Wrote \/tmp\/dolly-emacs-test\.txt/);
    await input("\x1b!");
    await waitText(/Shell command:/);
    await input("printf EMACS-SLOP-$((6 * 7))\r");
    await waitText(/EMACS-SLOP-42/);
    await input("\x1b!");
    await waitText(/Shell command:/);
    await input("sleep 30\r");
    const sleeping = Date.now();
    await new Promise(resolve => setTimeout(resolve, 1000));
    await keys("Control+g");
    await waitText(/Quit/);
    assert.ok(Date.now() - sleeping < 15_000, `C-g ended sleep 30 after ${Date.now() - sleeping} ms`);
    await keys("Control+x", "Control+c");
    await editor.done;
    assert.equal(editor.status, 0, "C-x C-c ends Emacs");
    await run(`test "$(cat ${file})" = 'Dolly Emacs 日本語' && rm ${file}`);
  });
}
