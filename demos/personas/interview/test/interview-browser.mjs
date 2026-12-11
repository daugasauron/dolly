// The interview persona as `npm start` serves it, in Chrome and Firefox, with Corp's hiring
// service on this machine and a scripted model behind it (the service's --model-url). The
// candidate, played by the test with keys, clicks and a paste:
// - answers the setup's form (Neovim); Pi writes the dotfiles and starts the shell again, whose
//   new alias `t` runs the tests, and Neovim, with Pi's init.lua, starts pylsp;
// - answers the first question vaguely, gets a follow-up, and answers it;
// - finds the Exception in the log, pastes a test that reproduces it and sees it fail, asks Pi
//   to fix the code, and sees every test pass; says what happened.
// The report the service writes from the events then holds each of these, in order: the setup,
// the chain with its follow-up, the reproducing test's failing run against the deployed code
// before its passing run against the fix, Pi's tool calls, the paste and the tab's focus.
// The test waits on the service's events, never on the screen.
// Usage, after `npm run build` in demos/personas/interview (ports 9106 and 9107 free):
//   [DOLLY_BROWSER=chromium|firefox] node demos/personas/interview/test/interview-browser.mjs
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { existsSync } from "node:fs";
import { mkdtemp, readFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { chromium, firefox } from "playwright-core";
import { browsers } from "../../../browsers.mjs";

const persona = resolve(import.meta.dirname, ".."), site = join(persona, "interview");
if (!existsSync(join(site, "index.html"))) {
  console.log(`skipped: needs the persona's site, from npm install and npm run build in ${persona}`);
  process.exit(77);
}
const delay = milliseconds => new Promise(done => setTimeout(done, milliseconds));

// The candidate's test, and the fix they ask Pi for: reserve() inside the pool's context manager.
const reproduction = ["import unittest", "from stock.inventory import Inventory, UnknownSku", "from stock.pool import Pool",
  "from tests.fakes import FakeWarehouse", "", "class LeakTest(unittest.TestCase):",
  "    def test_unknown_sku_gives_its_connection_back(self):",
  `        inventory = Inventory(Pool(FakeWarehouse({"MUG-BLUE-350": 5}).connect, size=1, timeout=0.01))`,
  "        with self.assertRaises(UnknownSku):", `            inventory.reserve("W-1", [("MUG-RED-350", 1)])`,
  `        inventory.reserve("W-2", [("MUG-BLUE-350", 1)])`];
const pasted = `printf '%s\\n' ${reproduction.map(line => `'${line}'`).join(" ")} > tests/test_leak.py`;
const deployed = await readFile(join(persona, "public/workspace/stock-service/stock/inventory.py"), "utf8");
const fix = { oldText: deployed.slice(deployed.indexOf("        warehouse = self.pool.acquire()")), newText: [
  "        with self.pool.connection() as warehouse:", "            holds = []", "            try:",
  "                for sku, quantity in lines:", "                    item = warehouse.item(sku)",
  "                    if item is None:", "                        raise UnknownSku(sku)",
  `                    if item["available"] < quantity:`, "                        raise OutOfStock(sku)",
  "                    holds.append(warehouse.hold(sku, quantity, order))", "            except Exception:",
  "                for hold in holds:", "                    warehouse.cancel(hold)", "                raise",
  "            return holds", ""].join("\n") };
const reproducing = "tests.test_leak.LeakTest.test_unknown_sku_gives_its_connection_back";

// The model: for each message of the candidate's, its tool calls in order, then its answer.
const record = (chain, step, done = {}) => ["interview_record", { chain, step, ...done }];
const turns = [
  { says: "Begin the interview.", calls: [[record("setup", "ask")],
    [["ask_user", { title: "Your environment", questions: [{ question: "Your editor?", choices: ["Neovim", "Emacs"] },
      { question: "Keys in the shell?", choices: ["vi", "Emacs"] }, { question: "Theme?", choices: ["dark", "light"] },
      { question: "Which languages do you work in?" }, { question: "Your shell habits: aliases, prompt, anything you always set?" }] }]],
    [["write", { path: "/home/dolly/.config/nvim/init.lua", content: "vim.opt.number = true\nvim.cmd.colorscheme('habamax')\n" +
      "vim.lsp.config('pylsp', { cmd = { 'pylsp' }, filetypes = { 'python' }, root_markers = { '.git' }, detached = false })\nvim.lsp.enable('pylsp')\n" }],
     ["write", { path: "/home/dolly/.zshrc", content: "bindkey -v\nalias t='python3 -m unittest'\nPROMPT='%~ %# '\n" }],
     ["write", { path: "/home/dolly/.tmux.conf", content: "set -g mode-keys vi\nset -g status-left '[interview] '\n" }]],
    [["bash", { command: "tmux source-file ~/.tmux.conf && tmux respawn-pane -k -t '{right}'" }]],
    [record("setup", "done", { note: "Neovim, vi keys, dark" }), record("virtual-memory", "ask")]],
    answer: "Written: init.lua, .zshrc (t runs the tests) and .tmux.conf. First question: what is virtual memory?" },
  { says: "It's when the OS uses the disk as extra RAM.", calls: [[record("virtual-memory", "follow-up")]],
    answer: "Two processes print the same pointer value. Do they point at the same memory?" },
  { says: "No: each process has its own address space", calls: [[record("virtual-memory", "done", {
    covered: ["private address spaces", "page tables"], missed: ["TLB", "overcommit"], note: "Got there after a nudge." }),
    record("practical", "ask")]], answer: "Thanks. Last part: an incident, in INCIDENT.md in your pane. I'm your assistant now." },
  { says: "Fix reserve()", calls: [[["edit", { path: "/workspace/stock-service/stock/inventory.py", edits: [fix] }]]],
    answer: "reserve() now holds its connection in the pool's context manager and cancels its holds." },
  { says: "Done.", calls: [[record("practical", "done", { covered: ["the leak", "test first"], missed: ["health check"],
    note: "Test first." })]], answer: "Thanks, that is the interview." },
];
const requests = [];
const model = createServer(async (request, response) => {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { model: name, messages } = JSON.parse(Buffer.concat(chunks).toString());
  const text = ({ content }) => typeof content === "string" ? content : (content ?? []).map(part => part.text ?? "").join("");
  const asked = messages.findLastIndex(({ role }) => role === "user");
  const turn = turns.find(({ says }) => text(messages[asked]).includes(says));
  const answered = messages.slice(asked).filter(({ role }) => role === "assistant").length;
  requests.push({ name, said: text(messages[asked]), results: messages.slice(asked).filter(({ role }) => role === "tool").map(text) });
  const calls = turn?.calls[answered];
  const chunk = (delta, finish_reason = null) => `data: ${JSON.stringify({ id: "scripted", object: "chat.completion.chunk",
    created: 0, model: "scripted", choices: [{ index: 0, delta, finish_reason }] })}\n\n`;
  response.writeHead(200, { "content-type": "text/event-stream" }).end((calls
    ? chunk({ role: "assistant", tool_calls: calls.map(([tool, input], index) => ({ index, id: `call_${requests.length}_${index}`,
      type: "function", function: { name: tool, arguments: JSON.stringify(input) } })) }) + chunk({}, "tool_calls")
    : chunk({ role: "assistant", content: turn?.answer ?? "The script has no answer for that." }) + chunk({}, "stop")) +
    "data: [DONE]\n\n");
});
await new Promise(done => model.listen(0, "127.0.0.1", done));

for (const name of browsers) {
  const state = await mkdtemp(join(tmpdir(), "interview-"));
  const services = [
    spawn("python3", ["-m", "http.server", "-d", site, "-b", "127.0.0.1", "9106"], { stdio: "ignore" }),
    spawn("python3", [join(persona, "../company/hiring.py"), state, "--model", "scripted-interviewer",
      "--model-url", `http://127.0.0.1:${model.address().port}/v1/chat/completions`], { stdio: "ignore" }),
  ];
  const events = async () => (await readFile(join(state, "events.jsonl"), "utf8").catch(() => "")).split("\n").filter(Boolean).map(JSON.parse);
  const until = async (test, what, seconds = 300) => {
    for (const end = Date.now() + seconds * 1000; Date.now() < end; await delay(500)) {
      const found = (await events()).find(test);
      if (found) return found;
    }
    throw new Error(`${name}: no event of ${what} in ${seconds} s; the events:\n${(await events()).map(JSON.stringify).join("\n")}`);
  };
  const recorded = (chain, step) => event => event.kind === "reply" && event.records?.some(entry => entry.chain === chain && entry.step === step);
  const browser = await (name === "firefox" ? firefox.launch({ headless: true })
    : chromium.launch({ channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"] }));
  try {
    const context = await browser.newContext({ viewport: { width: 1600, height: 900 } });
    if (name === "chromium") await context.grantPermissions(["clipboard-read", "clipboard-write"], { origin: "http://127.0.0.1:9106" });
    const page = await context.newPage();
    page.setDefaultTimeout(120_000);
    await page.goto("http://127.0.0.1:9106/");
    await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus), null, { timeout: 300_000 });
    assert.equal(await page.evaluate(() => document.documentElement.dataset.dollyStatus), "ready");
    // tmux's mouse chooses the pane: Pi's on the left, the candidate's shell on the right.
    const pane = side => page.mouse.click(side === "pi" ? 300 : 1200, 450);
    const type = async line => { await page.keyboard.type(line, { delay: 20 }); await page.keyboard.press("Enter"); };
    const say = async (line, after) => { await pane("pi"); await type(line); return until(after, line); };

    // The setup: Pi opens the interview itself; the form, then the dotfiles and the shell started again.
    await until(recorded("setup", "ask"), "the setup's start");
    const form = page.frameLocator("#html-popup iframe");
    await form.getByText("Your editor?").waitFor({ timeout: 300_000 });
    await form.getByLabel("Neovim").check();
    await form.getByLabel("vi", { exact: true }).check();
    await form.getByLabel("dark").check();
    await form.locator("textarea").nth(0).fill("Python, Go");
    await form.locator("textarea").nth(1).fill("t for the tests");
    await form.getByRole("button", { name: "Send answers" }).click();
    await until(recorded("virtual-memory", "ask"), "the first question");
    await until(event => event.kind === "reply" && /what is virtual memory/.test(event.text), "the first question's text");

    // A chain: a vague answer, a follow-up, a better answer; then the practical step.
    await delay(2000);
    await say(turns[1].says, recorded("virtual-memory", "follow-up"));
    await until(event => event.kind === "reply" && /same pointer value/.test(event.text), "the follow-up's text");
    await delay(2000);
    await say("No: each process has its own address space, mapped to frames by its page tables.", recorded("practical", "ask"));
    await until(event => event.kind === "reply" && /INCIDENT\.md/.test(event.text), "the incident");

    // The candidate's shell: Neovim with Pi's init.lua starts pylsp for a Python file; the log,
    // the reproducing test (pasted), its failing run by `t`.
    await pane("shell");
    const lsp = "nvim --headless +'e stock/pool.py' +'lua vim.wait(60000, function() local c = vim.lsp.get_clients()[1] " +
      "return c and c.initialized end) io.stdout:write(#vim.lsp.get_clients())' +qa | grep -qx 1";
    await type(lsp);
    assert.equal((await until(event => event.kind === "command" && event.command === lsp, "Neovim's language server")).status, 0,
      "Neovim started pylsp");
    await type("grep -c PoolExhausted logs/stock-service.log");
    await until(event => event.kind === "command" && /grep -c PoolExhausted/.test(event.command), "the grep");
    await page.evaluate(text => navigator.clipboard.writeText(text), pasted);
    await page.keyboard.press("Control+Shift+V");
    await page.keyboard.press("Enter");
    await until(event => event.kind === "edit" && event.path === "tests/test_leak.py", "the new test's file");
    await type("t");
    const failing = await until(event => event.kind === "test" && reproducing in (event.failed ?? {}), "the failing run");
    assert.match(failing.failed[reproducing], /PoolExhausted/);

    // Pi fixes it on request; the candidate runs the tests again.
    await delay(2000);
    await say("Fix reserve() so that it always gives its connection back.", event => event.kind === "tool" && event.tool === "edit");
    await until(event => event.kind === "edit" && event.path === "stock/inventory.py", "the fix");
    await pane("shell");
    await type("t");
    await until(event => event.kind === "test" && event.passed?.includes(reproducing) && !Object.keys(event.failed ?? {}).length, "the passing run");
    // The tab loses the focus to another window and gets it back (a headless page always has
    // it); the popup's iframe took it earlier, which is not leaving.
    await page.evaluate(() => new Promise(done => {
      const focused = document.hasFocus;
      document.hasFocus = () => false;
      dispatchEvent(new Event("blur"));
      setTimeout(() => { document.hasFocus = focused; dispatchEvent(new Event("focus")); done(); }, 500);
    }));
    await delay(2000);
    await say("Done. An unknown SKU left its connection out of the pool; eight emptied it.", recorded("practical", "done"));

    // The report, from the events: in order, and each by its source.
    const stats = JSON.parse(await (await fetch("http://127.0.0.1:9107/stats.json")).text());
    const report = await (await fetch("http://127.0.0.1:9107/report.md")).text();
    assert.deepEqual(stats.setup.written, ["/home/dolly/.config/nvim/init.lua", "/home/dolly/.tmux.conf", "/home/dolly/.zshrc"]);
    assert.ok(stats.setup.form.includes("Your editor?: Neovim"), stats.setup.form.join("; "));
    assert.deepEqual(stats.questions.map(({ id, followUps, covered }) => ({ id, followUps, covered })),
      [{ id: "virtual-memory", followUps: 1, covered: ["private address spaces", "page tables"] }]);
    assert.match(stats.practical.order, new RegExp(`^Reproduced first: ${reproducing.replaceAll(".", "\\.")} failed against the deployed code`));
    assert.deepEqual(stats.practical.testRuns, { candidate: 2, pi: 0 });
    assert.deepEqual(stats.practical.piTools, ["edit /workspace/stock-service/stock/inventory.py"]);
    assert.deepEqual({ ...stats.page, awaySeconds: stats.page.awaySeconds < 5 }, { leftTheTab: 1, awaySeconds: true, pastes: 1,
      pastedCharacters: pasted.length });
    // The alias Pi's .zshrc defines ran the tests: the shell started again with it.
    assert.deepEqual((await events()).filter(event => event.kind === "command" && event.command === "t").map(event => event.status), [1, 0]);
    assert.match(report, /with self\.pool\.connection\(\) as warehouse:/);
    // The failing run's reason as text: Python colours it for the terminal it ran in.
    assert.doesNotMatch(report, /\x1b/);
    // Every model request went through the service, as the model it names.
    assert.equal(stats.pi.modelRequests, requests.length);
    assert.ok(requests.every(({ name }) => name === "scripted-interviewer"));
    console.log(`${name}: the interview's report holds the setup, the chain, the reproduction, the fix and the page's events`);
  } finally {
    await browser.close();
    for (const service of services) service.kill();
  }
}
model.close();
