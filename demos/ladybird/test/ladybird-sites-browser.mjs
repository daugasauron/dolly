// Sites that answer with Access-Control-Allow-Origin on every hop, each loaded by Ladybird in a default
// session under the page's default HTTP policy (`ladybird --headless=text`, which ends once the page
// has loaded): its exit status, the length of its text, its time and the first and last lines it logs, each
// written to build/ladybird-sites/BROWSER.tsv as it ends and printed. Every site has to load and show text.
// Usage: [DOLLY_BROWSER=firefox] node demos/ladybird/test/ladybird-sites-browser.mjs [URL...]
import assert from "node:assert/strict";
import { mkdir, writeFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";

const sites = process.argv.slice(2).length ? process.argv.slice(2) : [
  "https://slopshare.dev", "https://danluu.com", "https://karpathy.github.io", "https://lilianweng.github.io",
  "https://lite.cnn.com", "https://choosealicense.com", "https://hypermedia.systems", "https://ladybird.org",
  "https://html.spec.whatwg.org/multipage/", "https://tc39.es", "https://www.w3.org",
  "https://react.dev", "https://nextjs.org", "https://svelte.dev", "https://bun.sh", "https://www.typescriptlang.org",
  "https://rust-lang.org", "https://git-scm.com", "https://htmx.org", "https://getbootstrap.com", "https://brew.sh",
  "https://docs.github.com/en", "https://en.wikipedia.org/api/rest_v1/page/html/Ladybird_(web_browser)",
];
const evidence = new URL("../../../build/ladybird-sites/", import.meta.url).pathname;

for (const browser of browsers) await demoTest("ladybird sites", { image: "default", timeout: 3_600_000, browser }, async ({ open }) => {
  const { run, submit, text } = await open();
  await run("amy install ladybird > /tmp/amy-ladybird 2>&1");
  await mkdir(evidence, { recursive: true });
  const rows = [];
  for (const site of sites) {
    const started = performance.now();
    const status = await submit(`timeout 180 ladybird --headless=text '${site}' > /tmp/site.txt 2> /tmp/site.err`);
    const seconds = ((performance.now() - started) / 1000).toFixed(1);
    await run("clear");
    // The first line it logs that is not a request its content filter dropped, and its last one.
    await submit(`printf 'RESULT %s ' $(wc -c < /tmp/site.txt); grep -v -E 'time zone|Failed to set curl option|Filtered request' /tmp/site.err | sed -n '1p;$p' | cut -c1-200; echo END`);
    const [, bytes = "?", error = ""] = /RESULT (\d+) ([\s\S]*?)\s*END/.exec(await text()) ?? [];
    rows.push([site, status, bytes, seconds, error.replace(/\s+/g, " ").trim()]);
    console.log(rows.at(-1).join("\t"));
    await writeFile(`${evidence}${browser}.tsv`, rows.map(row => row.join("\t")).join("\n") + "\n");
  }
  const failed = rows.filter(([, status, bytes]) => status !== 0 || Number(bytes) < 100);
  assert.deepEqual(failed.map(([site]) => site), [], `sites that did not load:\n${failed.map(row => row.join(" ")).join("\n")}`);
});
