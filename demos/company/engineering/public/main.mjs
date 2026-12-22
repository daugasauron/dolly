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

// The project and Pi's skills: workspace/ is written into /workspace and each
// skills/NAME/ (a SKILL.md and the files it names, Pi's docs/skills.md) into Pi's
// skills at each boot. dolly-build lists their files in workspace.json and skills.json
// beside this page. Pi's tools can read these files; they are not for secrets.
const files = {};
for (const [tree, directory] of [["workspace", "/workspace"], ["skills", "/home/dolly/.pi/agent/skills"]]) {
  const listing = await fetch(`./${tree}.json`);
  if (!listing.ok) throw new Error(`${tree}.json must list the files under ${tree}/, as dolly-build writes it`);
  await Promise.all((await listing.json()).map(async path => {
    const url = `./${tree}/${path.split("/").map(encodeURIComponent).join("/")}`;
    files[`${directory}/${path}`] = new Uint8Array(await (await fetch(url)).arrayBuffer());
  }));
}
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

// The work is kept in this browser when it is saved: Save below, or Ctrl+Shift+S. The address then
// names the save (?session=NAME), and the page without one opens the last save, unless ?new asks for
// a fresh start. A save is one of this build of the site: after an update it stays, and an older one
// that no longer opens is named with the way to start afresh.
const kept = "workspace-session", status = document.querySelector("#status");
const query = new URLSearchParams(location.search);
const session = query.get("session") ?? (query.has("new") ? undefined : localStorage.getItem(kept) ?? undefined);
const say = text => { status.textContent = text; };
// Who signed in, as the gateway knows them. Commits carry their name.
const me = await fetch("./me").then(answer => answer.ok ? answer.json() : null, () => null);
if (me) {
  const [, name, email] = /^(.*?)\s*<(.+)>$/.exec(me.person) ?? [null, me.person, me.person];
  files["/home/dolly/.gitconfig"] = `[user]\n\tname = ${JSON.stringify(name)}\n\temail = ${JSON.stringify(email)}\n`;
}
// Dolly sends the sandbox's requests without cookies. Those to this site are the gateway's, and it is
// this page that adds the person's sign-on to them, so the sandbox never holds it. What may be asked is
// still the HTTP rows of the recipe, judged before this. An expired sign-on is said here.
const send = globalThis.fetch.bind(globalThis);
globalThis.fetch = async (url, init) => {
  if (new URL(url?.url ?? url, location.href).origin !== location.origin) return send(url, init);
  const signIn = () => { say("Your sign-in has ended: sign in again in another tab, then go on here. "); };
  const answer = await send(url, { ...init, credentials: "same-origin" }).catch(async error => {
    if (!(await send("./me", { redirect: "error" }).catch(() => null))?.ok) signIn();
    throw error;
  });
  if (answer.status === 401 && !(await send("./me", { redirect: "error" }).catch(() => null))?.ok) signIn();
  return answer;
};
let dolly;
try {
  dolly = await boot(document.querySelector("#dolly"), { images, image, modules, files, session });
} catch (error) {
  say(session ? `The work saved as ${session} did not open: ${error.message} It is still kept. ` : `${error.message} `);
  document.querySelector("#fresh").hidden = false;
  throw error;
}
// An image without snapshot@0 keeps nothing, and says so.
document.querySelector("#save").hidden = !dolly.saveSession;
say(!dolly.saveSession ? "Nothing is kept: what you want to keep, download before you close this tab."
  : session ? `Opened what you saved as ${session}.` : "Not saved yet.");
document.querySelector("#save").addEventListener("click", async () => {
  say("Saving...");
  const name = await dolly.saveSession(dolly.sessionName ?? `work-${new Date().toISOString().slice(0, 10)}`).catch(() => null);
  if (name) localStorage.setItem(kept, name);
  say(name ? `Saved at ${new Date().toLocaleTimeString()}, in this browser.` : "Not saved.");
});
// Leaving asks first, always: what changed since the last save would go with the tab.
addEventListener("beforeunload", event => event.preventDefault());
