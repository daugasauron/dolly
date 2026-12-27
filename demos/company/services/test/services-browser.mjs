// The skills' commands in Dolly, whose curl, jq and shell run them: each is taken by the stand-in of its
// service, a stranger's terminal codes do not reach the terminal, and what no row allows never leaves the page.
// Usage: [DOLLY_BROWSER=firefox] node demos/company/services/test/services-browser.mjs
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { demoTest, writeCommand } from "../../../browser.mjs";
import { commands, configuration, files, services, skills, standIns } from "./stand-ins.mjs";

const corp = await standIns();
const rows = Object.keys(services).map(name => ({ origin: corp.origin, pathPrefix: `/${name}`,
  methods: name === "gitlab" ? ["GET"] : ["GET", "POST"], credentialHeaders: ["authorization"] }));
try {
  await demoTest("company services", { image: "default", browser: process.env.DOLLY_BROWSER }, async ({ server, open }) => {
    const { run, text } = await open({ policy: { rules: [...rows, { origin: server.origin, pathPrefix: "/", methods: ["GET", "HEAD"] }] } });
    await run("amy install curl jq");
    await run("mkdir -p ~/.config/services ~/.pi/agent/skills/services /tmp/work");
    await run(writeCommand("~/.pi/agent/skills/services/ask", await readFile(join(skills, "services/ask"), "utf8")));
    await run(writeCommand("/usr/bin/ask", '#!/bin/slop\nexec /bin/slop /home/dolly/.pi/agent/skills/services/ask "$@"\n'));
    for (const name in services) await run(writeCommand(`~/.config/services/${name}`, configuration(corp.origin, name)));
    for (const name in files) await run(writeCommand(`/tmp/work/${name}`, files[name]));
    corp.received();
    for (const name in services) {
      for (const command of await commands(name)) {
        const refused = name === "gitlab" && command.startsWith("ask gitlab POST");
        // The status of ask, not of the jq behind it.
        await run(`cd /tmp/work && set -o pipefail && { ${command}; } > out 2> errors`, refused ? 9 : 0).catch(async error => {
          await run("cat out errors");
          throw new Error(`${error.message}\n${await text()}`);
        });
        assert.equal(corp.received().length, refused ? 0 : 1, command);
        if (refused) await run("grep -q 'no HTTP row that allows POST' /tmp/work/errors");
      }
    }
    await run("ask gitlab projects/42/jobs/5005/trace > /tmp/work/out && grep -q FAILED /tmp/work/out");
    await run(`jq -Rse 'contains("\\u001b") | not' /tmp/work/out`);
  });
} finally {
  corp.server.close();
}
