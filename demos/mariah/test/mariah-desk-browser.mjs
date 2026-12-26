// mariah among the programs on cher: adele opens a file in it by Enter, Git its message (EDITOR=mariah), and cherctl a file by
// cher's list of programs. Each time a word is typed at the file's beginning and saved with Control+S, the window is closed, and
// the file, or the commit, has the word.
// Usage: [SHOTS=DIRECTORY] [DOLLY_BROWSER=firefox] node demos/mariah/test/mariah-desk-browser.mjs
import assert from "node:assert/strict";
import { demoTest } from "../../browser.mjs";
import { workbench } from "../../../test/browser.mjs";

const script = `export DOLLY_WINDOWS=/dev/win
mkdir -p /tmp/work/src && cd /tmp/work && git init -q && git config user.name A && git config user.email a@example.org
echo 'fn main() {}' > src/main.rs; echo notes > notes.md
cher & cher=$!
until test -s /tmp/cher/state; do sleep 0.1; done
# The ID of the window whose title begins so, once it is there and has drawn.
window() {
  tries=0
  until id=$(cherctl list | sed -n "s/^\\([0-9]*\\) .* $1.*/\\1/p" | head -n 1) && test -n "$id"; do
    tries=$((tries + 1)); test $tries -lt 200 || { echo "no window $1" >&2; cherctl list >&2; return 1; }
    sleep 0.1
  done
  sleep 1; echo $id
}
gone() { while cherctl list | grep -q "^$1 "; do sleep 0.1; done; }
# A word typed and saved in the window, which is then closed.
edit() { cherctl type $1 "$2"; sleep 0.3; cherctl key $1 C-s; sleep 0.5; cherctl close $1; gone $1; }
adele src & files=$(window adele)
cherctl key $files Enter; id=$(window 'mariah - main.rs') && edit $id adeles
cherctl close $files; gone $files
git add notes.md
EDITOR=mariah git commit -q & commit=$!
id=$(window 'mariah - COMMIT_EDITMSG') && edit $id gits
wait $commit
id=$(cherctl open mariah /tmp/work/notes.md | cut -d ' ' -f 1); sleep 1; edit $id cherctls
kill $cher; wait $cher
echo "main: $(head -n 1 src/main.rs)"; echo "log: $(git log --format=%s)"; echo "notes: $(cat notes.md)"
echo desk-over
`;
await demoTest("mariah on the desk", { image: "system", webgpu: "window", timeout: 280_000, browser: process.env.DOLLY_BROWSER,
  launch: process.env.DOLLY_BROWSER === "firefox" ? { "dom.webgpu.allow-present-without-readback": false } : undefined }, async ({ open }) => {
  const { page, submit, text } = await open({ viewport: { width: 1280, height: 800 },
    ...await workbench(["aretha", "gpu", "clipboard", "touch", "threads"], ["cher-build", "cher-apps", "adele", "git", "mariah"], { files: { "/etc/desk.slop": script } }) });
  const over = submit("slop /etc/desk.slop");
  if (process.env.SHOTS) await page.waitForTimeout(9000).then(() => page.screenshot({ path: `${process.env.SHOTS}/mariah-desk-${process.env.DOLLY_BROWSER ?? "chromium"}.png` }));
  await over.catch(() => {});
  const told = await text();
  assert.match(told, /main: adelesfn main/, told);
  assert.match(told, /log: gits/, told);
  assert.match(told, /notes: cherctlsnotes/, told);
});
