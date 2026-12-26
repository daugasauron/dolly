// Draw me: the recording's words are compiled here and its six pictures move; a wish typed at once waits; with the model on the graphics card six
// answers are written at once, every picture is a program of its own, and a touch on one goes on from there in six ways.
// Usage: [DOLLY_BROWSER=firefox] node demos/draw-me/test/draw-me-browser.mjs [recording], on the display DISPLAY names; pictures go to build/draw-me-*.png
import assert from "node:assert/strict";
import { delay, demoTest } from "../../browser.mjs";
import { browsers } from "../../browsers.mjs";
import { handle } from "../play.mjs";
import { publisher } from "./publisher.mjs";

// The model's file must be on this machine: MODEL names it, else .cache has it. Nothing here asks Hugging Face for it.
const sum = "fb044e93939a70469c905781334f5de1e6c8b608ced6cbc8c9249bd4127d9526";
const stand = process.argv[2] === "recording" ? undefined : await publisher(process.env.MODEL ?? `.cache/Qwen3.5-0.8B-${sum}.gguf`, 200e6);

const [browser] = browsers, recordingAlone = process.argv[2] === "recording";
await demoTest("draw-me", { image: "draw-me", webgpu: "window", browser, timeout: 285_000, server: { handle } }, async ({ open }) => {
  const viewport = { width: 1280, height: 800 }, { page } = await open({ prompt: null, path: "/draw-me/", viewport });
  const shot = name => page.screenshot({ path: `build/draw-me-${browser}-${name}.png` });
  const ask = argv => page.evaluate(async argv => new Response((await window.__dolly.openConsole({ pipes: true, argv })).output).text(), argv);
  const session = async () => (await ask(["/bin/cat", "/tmp/draw-me/session"])).split("\n").map(line => line.split(" ").slice(1));
  const models = address => ask(["/bin/slop", "-c", `echo "Qwen3.5-0.8B ${address} ${sum} /usr/share/dolly/llm/qwen3.5-0.8b.gguf ${stand.size}" > /usr/share/draw-me/models`]);
  const programs = async () => (await ask(["/bin/ls", "/tmp/draw-me"])).split(/\s+/).filter(name => /^w\d+-\d+$/.test(name));
  const until = async (what, seconds, holds) => { for (const end = Date.now() + seconds * 1000; ; await delay(500)) { const got = await holds(); if (got) return got; assert.ok(Date.now() < end, what); } };
  // The middle of tile I, the large one first: how much of it differs between two pictures.
  const tile = async (one, other, i) => page.evaluate(async ([pictures, x, y]) => {
    const [a, b] = await Promise.all(pictures.map(async data => { const canvas = new OffscreenCanvas(280, 150), context = canvas.getContext("2d"); context.drawImage(await createImageBitmap(new Blob([Uint8Array.from(atob(data), c => c.charCodeAt(0))])), -x, -y); return context.getImageData(0, 0, 280, 150).data; }));
    let sum = 0; for (let k = 0; k < a.length; k++) sum += Math.abs(a[k] - b[k]); return sum / a.length;
  }, [[one, other].map(png => png.toString("base64")), ...[[150, 170], [650, 98], [650, 296], [26, 494], [340, 494], [650, 494]][i]]);
  const moving = async name => { const one = await shot(name); await delay(1200); const other = await shot(`${name}-later`); return (await Promise.all([0, 1, 2, 3, 4, 5].map(i => tile(one, other, i)))).filter(change => change > 0.05).length; };

  // A visitor types as soon as the field is there: the wish waits for the graphics card and the model, whatever the recording shows meanwhile.
  await page.locator("#until").waitFor({ state: "detached", timeout: 60_000 });
  if (!recordingAlone) await page.keyboard.type("a red sea"), await page.keyboard.press("Enter");
  // The model is fetched by the button alone, which says how large it is.
  if (!recordingAlone) await until("a card is found", 60, async () => (await session()).some(([what]) => what === "able")), await models("http://127.0.0.1:1/model"), await delay(1000), assert.ok(!(await session()).some(([what]) => what === "choose"), "nothing is fetched before the button"), await page.mouse.click(700, 29);
  if (!recordingAlone) {
    const failed = many => until("why the model did not come", 60, async () => { const all = (await session()).filter(([what]) => what === "failed"); return all.length === many && decodeURIComponent(all.at(-1)[1]); });
    assert.match(await failed(1), /^127\.0\.0\.1:1 cannot be reached/);
    await shot("unreachable"); await models(`${stand.origin}/other`); await page.mouse.click(700, 29);
    assert.match(await failed(2), /is not the model asked for/);
    await models(`${stand.origin}/model`); await page.mouse.click(700, 29);
    await delay(2000); await shot("fetching");
  }
  await until("the recording's programs are compiled here", 60, async () => (await programs()).length >= 6);
  await until("pictures of the recording move", 40, async () => await moving("recording") >= 3);
  // The page made another size, as when a phone is turned: the title is at its place and the right margin is empty.
  for (const size of [{ width: 700, height: 1000 }, viewport]) {
    await page.setViewportSize(size);
    await until(`the page is whole at ${size.width} by ${size.height}`, 20, async () => page.evaluate(async ([data, width, height]) => {
      const canvas = new OffscreenCanvas(width, height), context = canvas.getContext("2d");
      context.drawImage(await createImageBitmap(new Blob([Uint8Array.from(atob(data), c => c.charCodeAt(0))])), 0, 0);
      const title = context.getImageData(12, 18, 60, 22).data, margin = new Uint32Array(context.getImageData(width - 6, 0, 1, height).data.buffer);
      return title.some((red, i) => i % 4 === 0 && red > 200 && title[i + 2] < 150) && margin.every(pixel => pixel === margin[0]);
    }, [(await shot(`size-${size.width}`)).toString("base64"), size.width, size.height]));
  }
  if (recordingAlone) return;
  const marked = () => page.evaluate(() => localStorage.getItem("draw-me-loading") !== null);
  await until("while the model is loaded there is a mark, by which the next start knows if the browser ended the page", 100, marked);
  await until("the model writes", 150, async () => (await session()).some(([what]) => what === "word"));
  assert.equal((await ask(["/bin/ls", "/usr/share/dolly/llm"])).trim(), "qwen3.5-0.8b.gguf", "the model alone: no part is left");
  assert.equal(stand.starts.length, 2, `the break is continued: ${stand.starts}`); assert.ok(stand.starts[1] > 0 && stand.starts[1] <= 200e6, `from where it stopped: ${stand.starts}`);
  const written = await until("six answers are written", 90, async () => { const lines = await session(); return lines.some(([what]) => what === "idle") && lines; });
  assert.equal(await marked(), false, "the mark goes when the model stands");
  assert.equal(written.findLast(([what]) => what === "begin")[1], "a%20red%20sea", "the wish typed over the recording");
  const answers = [0, 1, 2, 3, 4, 5].map(b => written.filter(([what, of]) => what === "word" && of === String(b)));
  assert.ok(answers.every(words => words.length > 15), `six answers: ${answers.map(words => words.length)}`);
  assert.equal(new Set(answers.map(words => words.map(word => word[5]).join(" "))).size, 6, "no two are the same");
  const steps = answers[0].slice(1).map(word => Number(word[2])).sort((a, b) => a - b); console.log(`a step of six words: ${steps[steps.length >> 1]} ms; answers of ${answers.map(words => words.length)} words`);
  await until("most of their pictures move", 30, async () => await moving("six") >= 3);
  await page.mouse.click(480, 178);
  const forked = await until("the six likeliest words go on", 60, async () => { const lines = await session(), at = lines.findLastIndex(([what]) => what === "fork"); return at > 0 && lines.slice(at).some(([what]) => what === "idle") && lines.slice(at); });
  const first = [0, 1, 2, 3, 4, 5].map(b => forked.find(([what, of]) => what === "word" && of === String(b))); assert.equal(new Set(first.map(word => word[3])).size, 6, "each begins with a word of its own");
  await delay(4000); await shot("forked");
});
stand?.server.close();
