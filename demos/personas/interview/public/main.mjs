// Dolly needs cross-origin isolation. Where the host sends no COOP and COEP
// headers, coi-serviceworker.js adds them: the page registers it and loads again
// under it, once; boot() says so if that did not isolate it.
if (!crossOriginIsolated && navigator.serviceWorker && !sessionStorage.getItem("dolly-isolation-retry")) {
  sessionStorage.setItem("dolly-isolation-retry", "1");
  await navigator.serviceWorker.register("./coi-serviceworker.js");
  await navigator.serviceWorker.ready;
  location.reload();
  await new Promise(() => {});
}
sessionStorage.removeItem("dolly-isolation-retry");
const { boot } = await import("./dolly/page/browser.mjs");
const { images, image, modules } = await import("./image/index.mjs");

// The exercise and the interviewer's skill: workspace/ is written into /workspace and each
// skills/NAME/ (a SKILL.md and the files it names, Pi's docs/skills.md) into Pi's skills at
// each boot. dolly-build lists their files in workspace.json and skills.json beside this page.
// Pi's tools can read these files, and so can the candidate.
const files = {};
const bytes = async url => new Uint8Array(await (await fetch(url)).arrayBuffer());
for (const [tree, directory] of [["workspace", "/workspace"], ["skills", "/home/dolly/.pi/agent/skills"]]) {
  const listing = await fetch(`./${tree}.json`);
  if (!listing.ok) throw new Error(`${tree}.json must list the files under ${tree}/, as dolly-build writes it`);
  await Promise.all((await listing.json()).map(async path => {
    files[`${directory}/${path}`] = await bytes(`./${tree}/${path.split("/").map(encodeURIComponent).join("/")}`);
  }));
}
// What tells the hiring service what happens in the sandbox: Pi's extension, and the Python
// module that reports test runs, edits and zsh's command lines (the recipe's interview.pth and
// /etc/zshrc start it).
files["/home/dolly/.pi/agent/extensions/interview.js"] = await bytes("./interview.js");
files["/usr/lib/python3.14/site-packages/interview_events.py"] = await bytes("./interview_events.py");
// The sandbox's colours, all in theme.json: Pi's theme (Pi's docs/themes.md), written
// over the image's, whose background, text, accent and muted the terminal and the
// popups take too (docs/embedding.md in @daugasauron/dolly).
const theme = await (await fetch("./theme.json")).text();
files["/home/dolly/.pi/agent/themes/dolly.json"] = theme;
const { vars } = JSON.parse(theme), look = document.querySelector("#dolly").style;
look.setProperty("--dolly-background", vars.background);
look.setProperty("--dolly-color", vars.text);
look.setProperty("--dolly-accent", vars.accent);
look.setProperty("--dolly-display-palette-8", vars.muted);

// What only the page sees, it tells the hiring service itself: when the tab loses and regains
// the focus, and the size of each paste, never its text. No HTTP row admits this path, so these
// come from the page alone. The focus moving into a popup of Pi's (an iframe of this page) is
// not leaving. The bar's Paste button (touch screens) reads the clipboard without a paste
// event: those pastes are not counted.
const pageEvents = "http://127.0.0.1:9107/api/page";
const tell = event => fetch(pageEvents, { method: "POST", body: JSON.stringify(event), keepalive: true }).catch(() => {});
let away = false;
addEventListener("blur", () => setTimeout(() => {
  if (away || document.hasFocus()) return;
  away = true;
  tell({ kind: "blur" });
}));
addEventListener("focus", () => {
  if (!away) return;
  away = false;
  tell({ kind: "focus" });
});
addEventListener("paste", event => {
  const text = event.clipboardData?.getData("text/plain") ?? "";
  tell({ kind: "paste", chars: text.length, lines: text ? text.split("\n").length : 0 });
}, { capture: true });

// The requests the sandbox may make are the HTTP rows of the recipe, which boot() applies.
await boot(document.querySelector("#dolly"), { images, image, modules, files });
