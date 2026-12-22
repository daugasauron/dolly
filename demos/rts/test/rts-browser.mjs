// Seven Kingdoms and the RTS arena. In rts-build, where the game is compiled
// against its headers, SDL2 and zlib: the replay layout and offscreen player
// input. In the rts-arena image: the launcher, the real game and replays, two
// Pi players against a scripted provider and the included split replay.
// Usage: node demos/rts/test/rts-browser.mjs
import assert from "node:assert/strict";
import { mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { delay, demoTest, shellQuote, writeCommand } from "../../browser.mjs";
import { rtsProvider } from "./fixtures/rts-provider.mjs";

const provider = rtsProvider();
// The scripts the session runs, written into it: rts-arena holds no curl.
const scripts = ["rts-match.mjs", "rts-history.mjs", "rts-split-replay.mjs"];
const fixture = name => readFile(new URL(`fixtures/${name}`, import.meta.url), "utf8");
const handle = async (request, response, path, headers) => {
  if (path !== "/fixture/rts/v1/chat/completions") return false;
  await provider.handle(request, response, headers);
  return true;
};
const scratch = await mkdtemp(join(tmpdir(), "dolly-rts-"));
// rts-build's SDL is sdl2-x11's: its headers as its sdl2-config gives them, its libraries as the
// game's Makefile names them (sdl2-config --libs names X's archives -l/usr/lib/libX11.a).
const sdlFlags = "$(/usr/lib/sdl2-x11/bin/sdl2-config --cflags)";
const sdlLibraries = "-L/usr/lib/sdl2-x11 -lSDL2 -lXcursor -lXrandr -lXi -lXfixes -lXrender -lXext -lX11 -lxcb -lXau";
try {
  // In rts-build: the replay layout the game's headers give, and offscreen
  // player input, which is ordered and never acquires the browser display.
  let layout;
  await demoTest("rts layout and input", { image: "rts-build", timeout: 300_000 }, async ({ open }) => {
    const { page, run, waitText } = await open();
    await run(writeCommand("/tmp/rts-layout.cpp", "#include <OGF_REC.h>\n#include <OREMOTE.h>\n#include <cstdio>\n" +
      'int main() { printf("RTS-LAYOUT %zu %u %u %u %u\\n", sizeof(ConfigGF), MSG_QUEUE_HEADER, MSG_QUEUE_TRAILER, MSG_TOWN_RECRUIT, MSG_COMPARE_CRC); }\n'));
    await run(`c++ -std=c++11 -I/usr/src/dolly/rts -I/usr/src/7kaa/include ${sdlFlags} -include /usr/src/dolly/rts/config.h ` +
      "/tmp/rts-layout.cpp -o /tmp/rts-layout && /tmp/rts-layout");
    layout = /RTS-LAYOUT ([\d ]+)\n/.exec(await waitText(/RTS-LAYOUT [\d ]+\n/))[1].trim();
    await run(writeCommand("/tmp/rts-input-probe.cpp", await fixture("rts-input-probe.cpp")));
    await run(`mkdir -p /tmp/dolly-sdl2/player && c++ -O0 ${sdlFlags} -I/usr/src/dolly/rts /usr/src/dolly/rts/input.cpp ` +
      `/tmp/rts-input-probe.cpp -o /tmp/rts-input-probe ${sdlLibraries} -lz -lm && /tmp/rts-input-probe`);
    await page.waitForFunction(() => !__dolly.graphicsActive);
  });
  await demoTest("rts", { image: "rts-arena", timeout: 900_000, server: { handle } }, async ({ server, open }) => {
    const terminal = await open({ prompt: /Type to search/, policy: { rules: [
      { origin: server.origin, path: "/fixture/rts/v1/chat/completions", methods: ["POST"],
        credentialHeaders: ["authorization"], maxRequestBytes: 16 * 1024 * 1024 },
      { origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] },
    ] } });
    const { page, run, start, prompt, text, input } = terminal;
    const requests = () => page.evaluate(() => __dolly.httpRequestCount);
    const graphics = active => page.waitForFunction(active => __dolly.graphicsActive === active, active, { timeout: 240_000 });
    const until = async (condition, label) => {
      for (const deadline = Date.now() + 60_000; !await condition(); await delay(100)) {
        assert.ok(Date.now() < deadline, label);
      }
    };

    // The launcher in the terminal: the included replay, a pasted key, an imported Codex relay, and a
    // match set up for both players without a call to a model (rts-launcher.test.mjs has its pickers
    // and prompts).
    const screen = pattern => prompt(new RegExp(pattern, "m"));
    const title = heading => screen(`^${heading}\\s*$`);
    const enter = () => page.keyboard.press("Enter");
    const escape = () => page.keyboard.press("Escape");
    const choose = async (heading, filter) => { await title(heading); if (filter) await input(filter); await enter(); };
    const home = () => title("DOLLY / RTS ARENA");
    await home();
    const offline = await requests();
    await enter();
    await graphics(true);
    await delay(2000);
    await escape();
    await home();
    assert.equal(await requests(), offline, "the included replay is offline");
    await choose("DOLLY / RTS ARENA", "newmatch");
    await choose("New match", "player1");
    await choose("Player 1 provider", "opnrtr");
    await title("OpenRouter API key");
    const pasted = "sk-or-v1-" + "0123456789abcdef".repeat(4);
    await page.evaluate(text => navigator.clipboard.writeText(text), `${pasted}\n`);
    await page.keyboard.press("Control+Shift+V");
    await screen("\\*{20}");
    await title("OpenRouter API key");
    assert.doesNotMatch(await text(), /sk-or-v1-|0123456789abcdef/);
    assert.equal(await requests(), offline, "paste neither submits nor calls the network");
    await enter();
    await title("Player 1 model · OpenRouter");
    for (const heading of ["Player 1 provider", "New match", "DOLLY / RTS ARENA"]) { await escape(); await title(heading); }
    await choose("DOLLY / RTS ARENA", "localcodex");
    await choose("Connect local Codex");
    const models = join(scratch, "models.json");
    await writeFile(models, JSON.stringify({ providers: { "codex-local": {
      api: "openai-codex-responses", baseUrl: "http://127.0.0.1:9002", apiKey: "fixture-relay-capability",
      models: [{ id: "rts-vision-fixture", name: "Vision fixture", reasoning: true, input: ["text", "image"],
        thinkingLevelMap: { high: "high", xhigh: "xhigh", low: null }, contextWindow: 65536, maxTokens: 4096,
        cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } }],
    } } }));
    await page.locator("#file-upload input").setInputFiles(models);
    await home();
    await screen("Local Codex configuration imported");
    const configured = await requests();
    await choose("DOLLY / RTS ARENA", "newmatch");
    for (const player of [1, 2]) {
      await choose("New match", `player${player}`);
      await choose(`Player ${player} provider`, "cdxl");
      await title(`Player ${player} model · Local Codex`);
      await enter();
      await title(`Player ${player} reasoning effort`);
      await input("high");
      await screen("2 / 5 matches");
      if (player === 2) await page.keyboard.press("ArrowDown");
      await enter();
      await title("New match");
    }
    await choose("New match", "duration");
    await title("Match duration");
    await input("10"); await enter(); await title("New match");
    const review = await text();
    for (const expected of [/rts-vision-fixture · high/, /rts-vision-fixture · xhigh/, /10 seconds/]) assert.match(review, expected);
    await escape(); await home();
    assert.equal(await requests(), configured, "setting up a match makes no model calls");
    assert.doesNotMatch(await text(), /0123456789abcdef|fixture-relay-capability/);
    await choose("DOLLY / RTS ARENA", "shell");
    await screen("(?:^|\\n)dolly:[^\\n]*\\$\\s*$");
    await run(`janis -e ${shellQuote(`const fs=__janisBuiltin('fs');` +
      `const auth=JSON.parse(fs.readFileSync(process.env.HOME+'/.pi/agent/auth.json','utf8'));` +
      `if(auth.openrouter?.key!==${JSON.stringify(pasted)})throw Error('credential mismatch');` +
      `if(fs.readdirSync('/tmp').some(name=>name.startsWith('codex-relay-import-')||name.startsWith('dolly-rts-replay-')))throw Error('scratch leak');`)}`);

    // The real game, then a two-player match recorded by both engines whose
    // upstream replays play back to EOF.
    const test = "/tmp/rts-replay-test";
    await run(`mkdir ${test} && cd /tmp`);
    for (const name of scripts) await run(writeCommand(`/tmp/${name}`, await fixture(name)));
    await run("rts-arena --help", 64);
    let game = start("seven-kingdoms -demo -noaudio -win -rnd 12345");
    await graphics(true);
    await delay(3000);
    assert.equal(game.status, null, "the game must remain live before interruption");
    await page.keyboard.press("Control+c");
    assert.ok([0, 130].includes(await game.done), "SDL may handle interrupted event polling as a clean quit");
    const match = start(`janis -m /tmp/rts-match.mjs ${test} '${layout}'`);
    await graphics(true);
    await page.waitForFunction(() => { const canvas = document.querySelector("canvas"); return canvas.width === 1600 && canvas.height === 972; });
    assert.equal(await match.done, 0);
    await run("seven-kingdoms -noaudio -win -replay", 64);
    await run("seven-kingdoms -noaudio -win -replay /tmp/absent-replay.rpl", 65);
    await run(`printf invalid > ${test}/invalid.rpl; seven-kingdoms -noaudio -win -replay ${test}/invalid.rpl`, 65);
    for (const player of [1, 2]) {
      await run(`clear; seven-kingdoms -noaudio -win -speed 99 -replay ${test}/player${player}/NONAME.RPL`);
      assert.match(await text(), /RTS replay reached EOF at game frame [1-9]\d*/);
    }
    // A damaged replay checksum fails explicitly instead of playing divergent state.
    await run(`seven-kingdoms -noaudio -win -speed 99 -replay ${test}/corrupt/NONAME.RPL`, 74);

    // Two actual Pi sessions play against the scripted provider until each has sent its third
    // request, after a tool's result and a turn of text alone; then Escape stops both players and engines.
    const config = { providers: { openrouter: { baseUrl: `${server.origin}/fixture/rts/v1`, api: "openai-completions",
      apiKey: "rts-fixture-only", models: ["rts-test-fast", "rts-test-slow"].map(id => ({ id, name: id,
        reasoning: true, input: ["text", "image"], contextWindow: 128000, maxTokens: 4096,
        cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 } })) } } };
    // As in the image's ~/.pi/agent: without Photon, Pi omits prompt images it would resize.
    await run(`mkdir /tmp/rts-pi-agent && printf %s ${shellQuote(JSON.stringify(config))} > /tmp/rts-pi-agent/models.json && ` +
      `printf %s '{"images":{"autoResize":false}}' > /tmp/rts-pi-agent/settings.json`);
    game = start("PI_CODING_AGENT_DIR=/tmp/rts-pi-agent rts-arena rts-test-fast rts-test-slow 300");
    await graphics(true);
    await until(() => ["rts-test-fast", "rts-test-slow"].every(model => provider.served(model) >= 3), "a player sent no third request");
    assert.equal(game.status, null);
    await page.keyboard.press("Escape");
    assert.equal(await game.done, 0);
    await page.waitForFunction(() => !__dolly.graphicsActive);
    provider.verify();
    await run("janis -m /tmp/rts-history.mjs");

    // The included match replays split-screen with pause, speed and EOF, offline.
    const offlineReplay = await requests();
    const replay = start("janis -m /tmp/rts-split-replay.mjs /usr/share/dolly/rts/rts-high-vs-xhigh");
    const phase = name => page.waitForFunction(name => document.documentElement.dataset.downloadName === `replay-${name}`,
      name, { timeout: 240_000 });
    await phase("ready");
    await page.keyboard.press(" ");
    await phase("paused");
    await page.keyboard.press(" ");
    for (let step = 0; step < 6; step++) { await page.keyboard.press("="); await delay(200); }
    await phase("eof");
    await escape();
    assert.equal(await replay.done, 0);
    assert.equal(await requests(), offlineReplay, "replay makes no network requests");
    game = start("rts-arena --replay /usr/share/dolly/rts/rts-high-vs-xhigh");
    await graphics(true);
    await delay(1500);
    await page.keyboard.press("Control+c");
    assert.equal(await game.done, 130);
    // The viewer takes the same Ctrl-C, which SDL makes its quit event.
    await page.waitForFunction(() => !__dolly.graphicsActive, null, { timeout: 10_000 });

    await run(`rm -rf ${test} /tmp/rts-pi-agent ${scripts.map(name => `/tmp/${name}`).join(" ")}`);
  });
} finally {
  await rm(scratch, { recursive: true, force: true });
}
