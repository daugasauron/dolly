// A chat with a language model that runs in this tab: dolly-llama (demos/local-llm) in Dolly, on the visitor's graphics card,
// and this page at its pipes. A model is a description in the image; its file comes only when its button is pressed.
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const at = id => document.getElementById(id), rest = milliseconds => new Promise(done => setTimeout(done, milliseconds));
const make = (tag, text = "", kind = "") => Object.assign(document.createElement(tag), { textContent: text, className: kind });
const directory = "/usr/share/dolly/llm";
const phone = matchMedia("(pointer: coarse)").matches && Math.min(screen.width, screen.height) < 600;
const gigabytes = bytes => bytes < 1e9 ? `${Math.round(bytes / 1e6)} MB` : `${(bytes / 1e9).toFixed(1)} GB`;

// How much of fetched files the tab keeps: they lie in its memory.
const keeps = phone ? 1.6e9 : Math.min(12e9, (navigator.deviceMemory ?? 16) * 0.5e9);

const turns = []; // each a question with its answers, one under the other
let models = [], engine, chosen, asked, fetching, loading = false, writing = false;

function says(text, { wrong = false, part } = {}) {
  at("says").textContent = text;
  at("says").className = wrong ? "wrong" : "";
  at("done").hidden = part === undefined;
  if (part !== undefined) at("done").value = part;
}

// A program of Dolly's: its lines as they come, a carriage return ending one too, and its status.
async function* lines(stream) {
  let rest = "";
  for await (const part of stream.pipeThrough(new TextDecoderStream())) {
    const all = (rest + part).split(/[\r\n]/);
    rest = all.pop();
    yield* all;
  }
  if (rest) yield rest;
}
async function run(argv, heard = () => {}, started = () => {}) {
  const program = await dolly.openConsole({ argv, pipes: true });
  started(program);
  await program.endInput();
  const all = [];
  await Promise.all([program.output, program.errors].map(async stream => { for await (const line of lines(stream)) if (line) all.push(line), heard(line); }));
  return { status: await program.exited, lines: all };
}

// Whether the card has room for a model, before its file is fetched: that much is asked for piece by piece, up to the first refusal,
// and given back, as WebGPU does not say how much a card has. At most 6 GB, for more can make the whole computer stutter; and not
// on a phone, whose browser may end the page for it.
async function room(bytes) {
  if (phone || bytes <= 0) return true;
  const adapter = await navigator.gpu.requestAdapter({ powerPreference: "high-performance" });
  const size = Math.min(2 ** 29, adapter.limits.maxBufferSize), device = await adapter.requestDevice({ requiredLimits: { maxBufferSize: size } }), buffers = [];
  let refused = false;
  for (let left = Math.min(bytes, 6e9); left > 0 && !refused; left -= size) {
    device.pushErrorScope("out-of-memory");
    buffers.push(device.createBuffer({ size, usage: GPUBufferUsage.STORAGE }));
    refused = await device.popErrorScope().catch(() => true) !== null;
  }
  for (const buffer of buffers) buffer.destroy();
  device.destroy();
  return !refused;
}

// dolly-llama with one model on the card; ask() yields the events llama-server would send.
async function load(model) {
  const program = await dolly.openConsole({ argv: ["/usr/bin/dolly-llama", model.path, String(model.pi.contextWindow)], pipes: true }), told = [];
  const events = lines(program.output);
  (async () => { for await (const line of lines(program.errors)) told.push(line); })();
  const next = async () => {
    for (;;) {
      const { value, done } = await events.next();
      if (done) throw new Error(told.findLast(line => /memory/i.test(line)) ? `The graphics card has no room for ${model.name} now. It needs ${model.needs} GB.` : `${model.name} has stopped: ${told.at(-1) ?? "it did not say why"}`);
      if (value.startsWith("data: ")) return value.slice(6);
    }
  };
  const ready = JSON.parse(await next());
  if (!ready.ready) throw new Error(ready.error);
  return {
    model, stop: () => program.interrupt(),
    async end() { await program.endInput(); await program.exited; },
    async *ask(messages) {
      const { contextWindow, maxTokens, samplingParams } = model.pi;
      for (let bytes = new TextEncoder().encode(`${JSON.stringify({ messages, stream: true, max_tokens: maxTokens, ...samplingParams })}\n`); bytes.length;) {
        const taken = await program.write(bytes);
        bytes = bytes.subarray(taken);
        if (!taken) await rest(10);
      }
      for (let event; (event = await next()) !== "[DONE]";) yield JSON.parse(event);
    },
  };
}

// The model's file: a package of this site, or its publisher's file, whose SHA-256 is checked (demos/local-llm/fetch.slop).
async function fetchFile(model) {
  const started = Date.now(), stop = program => { fetching.stop = () => { fetching.stopped = true; program.interrupt(); }; show(); };
  let before;
  const tell = bytes => {
    before ??= bytes;
    const speed = (bytes - before) / 1e3 / Math.max(1, Date.now() - started);
    says(`${model.name}: ${(bytes / 1e6).toFixed(0)} of ${(model.bytes / 1e6).toFixed(0)} MB${speed >= 1 ? `, ${speed.toFixed(0)} MB a second` : ""}`, { part: bytes / model.bytes });
  };
  says(`${model.name}: asking for its file`, { part: 0 });
  let ended;
  if (model.packages) ended = await run(["/bin/amy", "install", "--progress", ...model.packages], line => {
    const [, came] = line.match(/([\d.]+)\/[\d.]+ MB$/) ?? [];
    if (came) tell(Math.min(model.bytes, came * 1e6));
  }, stop);
  else {
    let watching;
    const part = `${model.path}.part`;
    const watch = run(["/bin/slop", "-c", `while sleep 1; do test ! -e ${part} || stat -c %s ${part}; done`], size => { if (watching) tell(Number(size)); }, program => { watching = program; });
    ended = await run(["/bin/slop", "/usr/bin/local-llm-fetch", model.source.url, model.source.sha256, model.path], line => {
      if (line !== "checking") return;
      watching?.interrupt();
      watching = undefined;
      says(`${model.name}: checking the file`);
    }, stop);
    watching?.interrupt();
    await watch;
  }
  if (fetching.stopped) throw new Error(`${model.name} was not fetched.`);
  if (ended.status !== 0) throw new Error(ended.lines.at(-1));
}

async function remove(model) {
  if (engine?.model === model) { const old = engine; engine = undefined; await old.end(); }
  await run(model.packages ? ["/bin/amy", "remove", ...model.packages] : ["/bin/rm", model.path]);
  model.here = false;
}

// A browser short of memory ends the whole page, and nothing in it can say so: a mark that is still there at the next start does.
const MARK = "chat-loading", mark = model => { try { model ? localStorage.setItem(MARK, model.name) : localStorage.removeItem(MARK); } catch {} };
addEventListener("pagehide", () => mark());

// The model on the card, its file fetched first. The one before stays and answers until the file is here.
async function use(model) {
  if (fetching || loading || engine?.model === model) return asked && engine?.model === model && answer();
  chosen = model;
  fetching = { model };
  open(false);
  show();
  let said = `${model.name} is ready.`;
  try {
    if (!model.here) {
      if (!await room((model.needs - (engine?.model.needs ?? 0)) * 1e9)) throw new Error(`Your card has no room for ${model.name} now: it needs ${model.needs} GB.`);
      const kept = models.filter(({ here }) => here).sort((a, b) => a.used - b.used);
      while (kept.length && kept.reduce((all, { bytes }) => all + bytes, model.bytes) > keeps) {
        const gone = kept.shift();
        while (writing) await rest(100);
        await remove(gone);
        said = `${model.name} is ready. ${gone.name} had to go for it: the files lie in this tab's memory.`;
        show();
      }
      await fetchFile(model);
      model.here = true;
    }
    while (writing) await rest(100);
    loading = true;
    fetching = undefined;
    show();
    const old = engine;
    engine = undefined;
    await old?.end();
    mark(model);
    const began = Date.now(), clock = setInterval(() => says(`${model.name} goes onto the card, ${Math.round((Date.now() - began) / 1000)} s`), 1000);
    says(`${model.name} goes onto the card`);
    try { engine = await load(model); } finally { clearInterval(clock); mark(); }
    model.used = Date.now();
    says(said);
  } catch (error) { says(error.message, { wrong: !fetching?.stopped }); }
  fetching = undefined;
  loading = false;
  show();
  if (engine && asked) answer();
}

// Every model with what it needs; what is here is marked.
function show() {
  others();
  const none = models.length === 0, held = fetching || loading;
  at("choose").hidden = none;
  at("choose").textContent = at("models").classList.contains("open") ? "Close" : "Models";
  at("stop").hidden = !fetching?.stop;
  at("send").textContent = writing ? "Stop" : "Send";
  at("send").disabled = !writing && (none || asked !== undefined);
  at("models").replaceChildren(...models.map(model => {
    const now = engine?.model === model, row = make("div", "", `model${now ? " now" : ""}`), button = make("button", now ? "In use" : model.here ? "Use" : `Get ${gigabytes(model.bytes)}`, now || model !== chosen && !model.here ? "" : "first");
    button.type = "button";
    button.disabled = now || held;
    button.addEventListener("click", () => use(model));
    const name = make("p");
    name.append(make("b", model.name), ` ${model.maker}`);
    row.append(name, make("p", model.good, "good"), make("p", `${model.here ? "Here, about" : "About"} ${model.needs} GB on the card`, "needs"), button);
    if (model.here && !(now && writing) && !held) {
      const away = make("button", "Remove", "small");
      away.type = "button";
      away.addEventListener("click", async () => { away.disabled = true; await remove(model); says(`${model.name} is removed.`); show(); });
      row.append(away);
    }
    return row;
  }));
}
// On a narrow screen the models are over the talk.
function open(yes) { at("models").classList.toggle("open", yes); document.body.classList.toggle("choosing", yes); }

// The model's marks as elements, of its text alone: fenced code, headings, code and bold words.
function written(text) {
  return text.split(/^```/m).flatMap((part, i) => {
    if (i % 2) { const pre = make("pre"); pre.append(make("code", part.replace(/^.*\n/, "").trimEnd())); return [pre]; }
    return part.trim().split(/\n{2,}/).filter(Boolean).map(block => {
      const p = make("p");
      for (const piece of block.replace(/^#+ (.*)$/gm, (line, words) => `**${words.replaceAll("**", "")}**`).replace(/^(\s*)[*-] /gm, "$1\u2022 ").split(/(`[^`\n]+`|\*\*[^*\n]+\*\*)/)) {
        p.append(/^`.+`$/.test(piece) ? make("code", piece.slice(1, -1)) : /^\*\*.+\*\*$/.test(piece) ? make("b", piece.slice(2, -2)) : piece);
      }
      return p;
    });
  });
}

// The question goes to the model on the card, with the talk before it.
async function answer() {
  const turn = asked, page = at("talk"), side = make("div"), said = make("div", "", "answer"), measured = make("p", "", "measured"), { model } = engine;
  asked = undefined;
  writing = true;
  measured.append(make("b", model.name));
  side.append(measured, said);
  turn.node.querySelector(".answers").append(side);
  says(`${model.name} reads the question.`);
  page.scrollTop = page.scrollHeight;
  show();
  const before = turns.slice(0, turns.indexOf(turn)).flatMap(({ question, answers }) => [{ role: "user", content: question }, { role: "assistant", content: answers.at(-1)?.text ?? "" }]);
  const system = { role: "system", content: `You are ${model.name}, a small language model from ${model.maker} that runs in a browser tab on the user's own graphics card. Answer briefly, in the user's language.` };
  let text = "", pieces = 0, first, timings, wrong, drawn = 0;
  const tell = words => measured.replaceChildren(make("b", model.name), ` ${words}`), draw = () => {
    const low = page.scrollHeight - page.scrollTop - page.clientHeight < 80;
    said.replaceChildren(...written(text));
    if (low) page.scrollTop = page.scrollHeight;
  };
  for (let from = 0; from <= before.length; from += 2) {
    wrong = undefined;
    try {
      for await (const event of engine.ask([system, ...before.slice(from), { role: "user", content: turn.question }])) {
        if (event.error) { wrong = event.error.message ?? event.error; continue; }
        timings = event.timings ?? timings;
        const piece = event.choices?.[0]?.delta?.content, now = performance.now();
        if (!piece) continue;
        text += piece;
        if (first === undefined) first = now, says(`${model.name} writes.`);
        pieces++;
        if (now - drawn < 40) continue;
        drawn = now;
        draw();
        if (now - first > 500) tell(`${((pieces - 1) * 1000 / (now - first)).toFixed(0)} tokens a second`);
      }
    } catch (error) { wrong = error.message; engine = undefined; }
    if (!/exceeds the available context/.test(wrong)) break; // else the talk is too long for the model and loses its beginning
  }
  draw();
  turn.answers.push({ model, text });
  const stopped = /interrupted/.test(wrong);
  tell(timings ? `${timings.predicted_per_second.toFixed(0)} tokens a second` : stopped ? "stopped" : wrong);
  measured.classList.toggle("wrong", Boolean(wrong) && !stopped);
  writing = false;
  says(engine ? "" : wrong, { wrong: !engine });
  show();
  if (turn === turns.at(-1)) page.scrollTop = page.scrollHeight;
  if (engine && asked) answer();
}

// Under the last question: the same to another model, those that are here by name, the one on the card first of all.
function others() {
  document.querySelector(".others")?.remove();
  const turn = turns.at(-1), last = turn?.answers.at(-1)?.model;
  if (!last || asked || writing || fetching || loading) return;
  const row = make("p", "", "others"), asks = (model, text, kind) => {
    const button = make("button", text, kind);
    button.type = "button";
    button.addEventListener("click", () => { asked = turn; use(model); });
    return button;
  };
  const more = make("button", "Get another");
  more.type = "button";
  more.addEventListener("click", () => more.replaceWith(...models.filter(model => !model.here).map(model => asks(model, `${model.name}, ${gigabytes(model.bytes)}`, ""))));
  row.append(...models.filter(model => model.here && model !== last).map(model => asks(model, `Ask ${model.name}`, model === engine?.model ? "first" : "")), more);
  turn.node.append(row);
}

function ask(words) {
  if (!words.trim() || asked || writing || models.length === 0) return;
  at("welcome").hidden = true;
  open(false);
  asked = { question: words.trim(), answers: [], node: make("article") };
  turns.push(asked);
  asked.node.append(make("p", asked.question, "asked"), make("div", "", "answers"));
  at("talk").append(asked.node);
  at("talk").scrollTop = at("talk").scrollHeight;
  if (engine && !loading) return answer();
  if (!fetching && !loading) says("Your question waits: get a model.");
  show();
  if (!fetching && !loading) open(true), show();
}
at("ask").addEventListener("submit", event => {
  event.preventDefault();
  if (writing) return engine?.stop();
  if (asked) return;
  ask(at("words").value);
  at("words").value = "";
});
at("words").addEventListener("keydown", event => { if (event.key === "Enter" && !event.shiftKey && !event.isComposing) event.preventDefault(), !writing && at("ask").requestSubmit(); });
for (const idea of ["A four-line poem about rain on a tin roof", "A mail to my landlord: the heating is broken", "Five names for a small bakery", "A Python function that finds prime numbers"]) {
  const button = make("button", idea);
  button.type = "button";
  button.addEventListener("click", () => ask(idea));
  at("ideas").append(button);
}
at("choose").addEventListener("click", () => { open(!at("models").classList.contains("open")); show(); });
at("stop").addEventListener("click", () => fetching?.stop?.());

const declared = ["runtime", "display", "input", "gpu", "threads", "http", "packages", "console"];
const dolly = window.__dolly = await boot(at("dolly"), { images: new URL("../", location.href).href, image: "chat",
  modules: hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url) })
  .catch(error => { says(`Dolly did not start: ${error.message}`, { wrong: true }); throw error; });
const check = await run(["/usr/bin/dolly-llama", "--check"]);
const shaders = check.lines.map(line => { try { return JSON.parse(line).shaders; } catch {} }).find(Boolean);
if (!shaders) says("This browser gives no graphics card to the page (WebGPU), so no model can run here.", { wrong: true });
else {
  // A model is on this page when models.json has a row for it: who made it and what it is good at. Only one that somebody has run gets a row.
  const about = await (await fetch("./models.json")).json();
  const { lines: files } = await run(["/bin/slop", "-c", `cd ${directory} && for file in *.json; do echo "== $file"; cat $file; done`]);
  models = files.join("\n").split(/^== /m).slice(1).map(text => {
    const model = JSON.parse(text.slice(text.indexOf("\n"))), [[file, bytes]] = Object.entries(model.files);
    return { ...model, ...about[file.replace(".gguf", "")], bytes, path: `${directory}/${file}`, needs: model.gpu[shaders] ?? model.gpu.f32, used: 0, here: false };
  }).filter(({ good, needs }) => good && (!phone || needs <= 2.5)).sort((a, b) => a.bytes - b.bytes);
  chosen = phone ? models[0] : models.find(({ name }) => name === "Qwen3.5-2B");
  open(!asked || phone);
  let ended; try { ended = localStorage.getItem(MARK); } catch {}
  mark();
  says(ended ? `The browser ended the page while ${ended} was loaded: it was too much for this device.` : asked ? "Your question waits: get a model." : "Pick a model. Nothing is fetched until you press.", { wrong: Boolean(ended) });
}
show();
