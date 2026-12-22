// Two 0 A.D. engines, each in a page of its own, play the combat demo over upstream's ENet and the
// development relay, whose participant URLs are all the network each page's policy admits: for 40
// turns both record the same commands and state hashes. In Firefox alone: 0ad-engine-browser.mjs
// runs the engine in Chrome.
// Usage: node demos/zero-ad/test/0ad-multiplayer-browser.mjs
import assert from "node:assert/strict";
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { acceptDownload, delay, demoTest } from "../../browser.mjs";
import { createRelayRoom } from "../toolchain/relay.mjs";
import { headlessData } from "./fixtures/image-file.mjs";

const data = await headlessData();
const room = createRelayRoom();
await demoTest("0ad multiplayer", { image: "default", browser: "firefox", server: { fixtures: { "0ad-data.tar": data } } }, async ({ server, open }) => {
  const relay = createServer((request, response) => void room.handle(request, response, server.origin));
  relay.maxConnections = 32; relay.requestTimeout = 10_000;
  await new Promise(resolve => relay.listen(0, "127.0.0.1", resolve));
  const origin = `http://127.0.0.1:${relay.address().port}`;
  try {
    const peers = [];
    for (const [index, { path }] of room.endpoints.entries()) {
      const peer = await open({ policy: { rules: [
        { origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] },
        { origin, pathPrefix: path, methods: ["POST"] },
      ] } });
      await peer.run("amy install curl zero-ad-engine");
      await peer.run(`curl -fsS ${server.origin}/fixture/0ad-data.tar -o /tmp/0ad.tar && tar -xf /tmp/0ad.tar -C /opt/0ad && rm /tmp/0ad.tar`);
      peers.push({ ...peer, play: options => peer.start(`DOLLY_ENET_RELAY=${origin}${path} ICU_DATA=/opt/0ad/data/icu ` +
        "/opt/0ad/system/pyrogenesis -quickstart -writableRoot -mod=public -nosound -autostart-nonvisual " +
        `-autostart-playername=Player${index + 1} ${options}`) });
    }
    const [host, client] = peers;
    const hosting = host.play("-autostart=scenarios/combat_demo -autostart-host -autostart-host-players=2");
    for (const started = Date.now(); !room.status().sockets; await delay(20)) assert.ok(Date.now() - started < 30_000, "the host bound no relay port");
    const joined = client.play("-autostart-client=10.0.0.1");
    for (const { waitText } of peers) await waitText(/Turn (?:[4-9]\d|\d{3,}) /, 180_000);
    for (const [peer, game] of [[client, joined], [host, hosting]]) {
      assert.equal(game.status, null, await peer.text());
      await peer.page.keyboard.press("Control+c");
      assert.equal(await game.done, 130);
    }
    const replays = [];
    for (const { page, run } of peers) {
      const download = async path => readFile(await (await acceptDownload(page, () => run(`download ${path}`))).path(), "utf8");
      assert.doesNotMatch(await download("/opt/0ad/logs/interestinglog.html"), /class="error"|class="warning"/);
      await run("cat $(find /opt/0ad/data/replays -name commands.txt) > /tmp/replay.txt");
      const [first, ...lines] = (await download("/tmp/replay.txt")).split("\n");
      const { timestamp, ...match } = JSON.parse(first.slice("start ".length));
      // Each peer's Ctrl+C came at a later turn of its own.
      assert.ok(lines.includes("turn 40 200"));
      replays.push({ match, turns: lines.slice(0, lines.indexOf("turn 40 200")) });
    }
    assert.deepEqual(replays[0], replays[1], "both peers record the same commands and state hashes for 40 turns");
    assert.ok(replays[0].turns.filter(line => line.startsWith("hash")).length === 40);
  } finally {
    await new Promise(resolve => relay.close(resolve));
  }
});
