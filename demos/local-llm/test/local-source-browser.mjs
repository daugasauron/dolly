// /local installs a model that has no package from its source URL, through the page's broker:
// a fixture stands in for Hugging Face (a redirect to another host, as huggingface.co's to its
// CDN, both with CORS headers). The download breaks off half-way and is continued with a range
// request, the count rising to the total, and the model is installed; a file whose SHA-256 is not
// the description's is refused and removed; a host that cannot be reached is named.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { createServer } from "node:http";
import { browsers } from "../../browsers.mjs";
import { delay, demoTest, recoveryPrompt, writeCommand } from "../../browser.mjs";

// /local needs an adapter: Chrome's software one headless, Firefox's only in a window.
if (browsers.includes("firefox") && !process.env.DISPLAY) {
  console.log("local-source: skipped: needs a GPU window on DISPLAY in Firefox");
  process.exit(77);
}

// 32 MiB, sent 256 KiB every 50 ms: about seven seconds of progress. The good fixture's first
// response breaks off half-way; a range request is answered 206 from its start.
const piece = Buffer.from(Uint8Array.from({ length: 256 * 1024 }, (_, index) => (index * 7) & 255));
const pieces = 128, size = piece.length * pieces;
const model = Buffer.concat(Array(pieces).fill(piece));
const digest = createHash("sha256").update(model).digest("hex");
const cors = { "access-control-allow-origin": "*", "access-control-expose-headers": "*" };
let served; // the good fixture's responses in this run: [start, bytes sent]
const hub = createServer((request, response) => {
  const port = hub.address().port;
  const name = request.url.match(/^\/repo\/resolve\/pin\/(\w+\.gguf)$/)?.[1];
  if (name) {
    response.writeHead(302, { ...cors, location: `http://localhost:${port}/cdn/${name}` }).end();
  } else if (request.url.startsWith("/cdn/")) {
    const start = Number(request.headers.range?.match(/^bytes=(\d+)-$/)?.[1] ?? 0);
    const record = [start, 0], breaks = request.url === "/cdn/good.gguf" && served.push(record) === 1;
    response.writeHead(start ? 206 : 200, { ...cors, "content-type": "application/octet-stream", "content-length": size - start,
      ...start && { "content-range": `bytes ${start}-${size - 1}/${size}` } });
    const timer = setInterval(() => {
      if (breaks && record[1] === size / 2) { clearInterval(timer); response.destroy(); return; }
      if (response.destroyed || start + record[1] === size) { clearInterval(timer); response.end(); return; }
      const chunk = model.subarray(start + record[1], start + record[1] + piece.length);
      response.write(chunk); record[1] += chunk.length;
    }, 50);
  } else response.writeHead(404, cors).end();
});
await new Promise(resolve => hub.listen(0, "127.0.0.1", resolve));
// A port nothing listens on.
const closed = createServer();
await new Promise(resolve => closed.listen(0, "127.0.0.1", resolve));
const unreachable = `127.0.0.1:${closed.address().port}`;
await new Promise(resolve => closed.close(resolve));

const directory = "/usr/share/dolly/llm";
const description = (name, url, sha256, file) => JSON.stringify({ name, source: { url, sha256, license: "Apache-2.0-LICENSE" },
  files: { [file]: size }, gpu: { f16: 0.1, f32: 0.1 }, pi: { contextWindow: 16384, maxTokens: 256, reasoning: false } });
const source = name => `http://127.0.0.1:${hub.address().port}/repo/resolve/pin/${name}.gguf`;
const fixtures = {
  "fixture-good": description("Good fixture", source("good"), digest, "fixture-good.gguf"),
  "fixture-bad": description("Bad fixture", source("bad"), "0".repeat(64), "fixture-bad.gguf"),
  "fixture-gone": description("Gone fixture", `http://${unreachable}/model.gguf`, digest, "fixture-gone.gguf"),
};

try {
  for (const browser of browsers) await demoTest("pi-local /local from a source", { image: "pi-local", browser,
    webgpu: browser === "firefox" ? "window" : true }, async ({ open }) => {
    served = [];
    const { text, waitText, input, prompt, run, start } = await open({ prompt: null, viewport: { width: 1280, height: 840 } });
    await waitText(/\/local chooses/, 120_000);
    await delay(2000);
    await input("\x04");
    await prompt(recoveryPrompt);
    for (const [id, json] of Object.entries(fixtures)) await run(writeCommand(`${directory}/${id}.json`, json));
    // The first Pi's hint stays on the screen until cleared; the new Pi shows its own once it
    // takes commands (before, it puts a command back: "Startup is still in progress").
    await run("clear");
    const pi = start("pi");
    await waitText(/\/local chooses/, 120_000);
    await delay(2000);
    const until = async (done, label, timeout = 120_000) => {
      for (const end = Date.now() + timeout; ; await delay(100)) {
        const screen = await text();
        if (done(screen)) return screen;
        assert.ok(Date.now() < end, `no ${label}:\n${screen}`);
      }
    };
    // Opens /local, takes the row of model id and confirms its download.
    const install = async id => {
      await input("/local\r");
      await waitText(/Local models · this GPU adapter runs/);
      for (let moves = 0; !(await text()).split("\n").some(line => line.includes("→") && line.includes(`${id} ·`)); moves++) {
        assert.ok(moves < 24, `no row ${id}:\n${await text()}`);
        await input("\x1b[B"); await delay(150);
      }
      await input("\r");
      await waitText(new RegExp(JSON.parse(fixtures[id]).name));
      await input("\r");
    };

    await install("fixture-bad");
    await until(screen => screen.includes(digest), "refusal naming the digest received");
    await install("fixture-gone");
    // The list and the question name the host too; the error is what stays once they close.
    await until(screen => screen.includes(unreachable) && !screen.includes("Gone fixture") && !screen.includes("Local models"), "error naming the host");
    await install("fixture-good");
    const counts = [];
    await until(screen => {
      const [, count, total] = screen.match(/(\d+) of (\d+) MB/) ?? [];
      if (total !== undefined) {
        assert.equal(Number(total), Math.round(size / 1e6), screen);
        if (Number(count) !== counts.at(-1)) counts.push(Number(count));
      }
      return /Using Good fixture/.test(screen);
    }, "installed model");
    assert.ok(counts.length >= 3 && counts.every((count, index) => index === 0 || count > counts[index - 1]), `the count did not rise: ${counts}`);
    // Continued from the file's end, which the first response reached at most: only the rest
    // was fetched again.
    const from = served[1]?.[0];
    assert.ok(from > 0 && from <= size / 2, `responses [start, bytes]: ${JSON.stringify(served)}`);
    assert.deepEqual(served, [[0, size / 2], [from, size - from]]);

    await input("\x04");
    assert.equal(await pi.done, 0);
    // The bundled model and the one installed: nothing of the others, no partial file.
    await run(`test "$(stat -c %s ${directory}/fixture-good.gguf)" = ${size} && test "$(ls ${directory} | grep -vc '\\.json$')" = 2`);
  });
} finally {
  hub.close();
}
