// A company's Git and Python package servers as docs and skills say to use them, from the shell of
// default under a page's rows: a login each (a token in ~/.git-credentials, in a header, ~/.netrc
// for pip), a push over 1 MiB (Git streams it) and one over the broker's 64 MiB, a large
// repository's sparse clone, and what is said where a row lacks authorization or a server redirects.
// Usage: [DOLLY_BROWSER=firefox] node demos/personas/company/test/servers-browser.mjs
import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { demoTest, writeCommand } from "../../../browser.mjs";

const folder = mkdtempSync(join(tmpdir(), "dolly-company-"));
const environment = { PATH: process.env.PATH, HOME: folder, GIT_CONFIG_NOSYSTEM: "1" };
const git = (...args) => execFileSync("git", ["-c", "user.name=Corp", "-c", "user.email=dev@corp.example", ...args],
  { cwd: folder, env: environment, encoding: "utf8" }).trim();
git("init", "-q", "-b", "main", "work");
for (const name of ["orders", "reports"]) {
  mkdirSync(join(folder, "work", name));
  writeFileSync(join(folder, "work", name, "data.txt"), `${name}\n`.repeat(1000));
}
git("-C", "work", "add", "-A");
git("-C", "work", "commit", "-qm", "ORD-1: Start");
git("clone", "-q", "--bare", "work", "repos/orders.git");
for (const setting of ["uploadpack.allowFilter", "uploadpack.allowAnySHA1InWant", "http.receivepack"]) git("-C", "repos/orders.git", "config", setting, "true");

// A wheel, which pip takes from a plain zip: stored entries and their directory.
const crcTable = Int32Array.from({ length: 256 }, (_, byte) => {
  for (let bit = 0; bit < 8; bit++) byte = byte & 1 ? byte >>> 1 ^ 0xedb88320 : byte >>> 1;
  return byte;
});
const crc32 = bytes => (bytes.reduce((sum, byte) => sum >>> 8 ^ crcTable[(sum ^ byte) & 255], -1) ^ -1) >>> 0;
function zip(files) {
  const bodies = [], directory = [];
  let offset = 0;
  for (const [name, text] of Object.entries(files)) {
    const data = Buffer.from(text), common = Buffer.alloc(26);
    common.writeUInt16LE(20, 0);
    common.writeUInt16LE(0x5821, 8);
    common.writeUInt32LE(crc32(data), 10);
    common.writeUInt32LE(data.length, 14);
    common.writeUInt32LE(data.length, 18);
    common.writeUInt16LE(name.length, 22);
    bodies.push(Buffer.from("PK\x03\x04"), common, Buffer.from(name), data);
    const rest = Buffer.alloc(14);
    rest.writeUInt32LE(offset, 10);
    directory.push(Buffer.from("PK\x01\x02\x14\x00", "latin1"), common, rest, Buffer.from(name));
    offset += 30 + name.length + data.length;
  }
  const listing = Buffer.concat(directory), end = Buffer.alloc(22);
  end.write("PK\x05\x06", "latin1");
  end.writeUInt16LE(Object.keys(files).length, 8);
  end.writeUInt16LE(Object.keys(files).length, 10);
  end.writeUInt32LE(listing.length, 12);
  end.writeUInt32LE(offset, 16);
  return Buffer.concat([...bodies, listing, end]);
}
const information = "corp_tools-1.0.dist-info";
const wheel = zip({ "corp_tools.py": "answer = 42\n", [`${information}/METADATA`]: "Metadata-Version: 2.1\nName: corp-tools\nVersion: 1.0\n",
  [`${information}/WHEEL`]: "Wheel-Version: 1.0\nGenerator: test\nRoot-Is-Purelib: true\nTag: py3-none-any\n",
  [`${information}/RECORD`]: `corp_tools.py,,\n${information}/METADATA,,\n${information}/WHEEL,,\n${information}/RECORD,,\n` });
const wheelName = "corp_tools-1.0-py3-none-any.whl";
const login = `Basic ${Buffer.from("ci:t0ken").toString("base64")}`;

function backend(request, response, path, query, headers) {
  const program = spawn("git", ["http-backend"], { env: { ...environment, GIT_PROJECT_ROOT: join(folder, "repos"), GIT_HTTP_EXPORT_ALL: "1",
    REQUEST_METHOD: request.method, PATH_INFO: path, QUERY_STRING: query, CONTENT_TYPE: request.headers["content-type"] ?? "",
    CONTENT_LENGTH: request.headers["content-length"] ?? "", REMOTE_USER: "ci", REMOTE_ADDR: "127.0.0.1",
    HTTP_CONTENT_ENCODING: request.headers["content-encoding"] ?? "", GIT_PROTOCOL: request.headers["git-protocol"] ?? "" } });
  const output = [];
  request.pipe(program.stdin);
  program.stdin.on("error", () => {});
  program.stdout.on("data", chunk => output.push(chunk));
  program.on("close", () => {
    const answer = Buffer.concat(output), end = answer.indexOf("\r\n\r\n");
    const fields = answer.subarray(0, end).toString().split("\r\n").map(line => line.split(/: /, 2));
    const status = Number.parseInt(fields.find(([name]) => name === "Status")?.[1] ?? "200", 10);
    response.writeHead(status, { ...headers, ...Object.fromEntries(fields.filter(([name]) => name !== "Status")) }).end(answer.subarray(end + 4));
  });
}
function handle(request, response, path, headers) {
  const [, area] = path.split("/"), query = new URL(request.url, "http://corp").search.slice(1);
  if (area !== "git" && area !== "pypi") return false;
  if (path.startsWith("/git/") && !path.includes(".git/")) {
    response.writeHead(301, { ...headers, location: path.replace("/info/", ".git/info/") }).end();
  } else if (![login, "Bearer t0ken"].includes(request.headers.authorization)) {
    response.writeHead(401, { ...headers, "www-authenticate": 'Basic realm="Corp"' }).end();
  } else if (area === "git") backend(request, response, path.slice(4), query, headers);
  else if (path === "/pypi/simple/corp-tools/" || path === "/pypi/simple/corp-tools") {
    response.writeHead(200, { ...headers, "content-type": "text/html" })
      .end(`<a href="/pypi/files/${wheelName}#sha256=${createHash("sha256").update(wheel).digest("hex")}">${wheelName}</a>`);
  } else if (path === `/pypi/files/${wheelName}`) response.writeHead(200, { ...headers, "content-type": "application/octet-stream" }).end(wheel);
  else response.writeHead(404, headers).end();
  return true;
}

try {
  await demoTest("company servers", { image: "default", browser: process.env.DOLLY_BROWSER, timeout: 600_000, server: { handle } }, async ({ server, open }) => {
    const row = (pathPrefix, credentialHeaders) => ({ origin: server.origin, pathPrefix, methods: ["GET", "POST"], credentialHeaders });
    const { host } = new URL(server.origin), remote = `${server.origin}/git/orders.git`;
    const { run, submit } = await open({ policy: { rules: [row("/git", ["authorization", "git-protocol"]), row("/pypi", ["authorization"])] } });
    const refused = async (command, message) => {
      assert.notEqual(await submit(`${command} > /tmp/refused 2>&1`), 0, command);
      await run(`grep -q ${JSON.stringify(message)} /tmp/refused`);
    };
    await run("amy install git git-http python && cd /tmp && export GIT_TERMINAL_PROMPT=0");

    await refused(`git clone ${remote} none`, "could not read Username");
    await run(`git config --global credential.helper store && echo 'http://ci:t0ken@${host}' > ~/.git-credentials && git clone -q ${remote} stored`);
    await run(`rm ~/.git-credentials && git config --global http.${server.origin}/.extraHeader 'Authorization: Bearer t0ken'`);
    await run(`git clone -q --depth 1 --filter=blob:none --sparse ${remote} sparse && cd sparse && git sparse-checkout set orders && ` +
      "test -e orders/data.txt && test ! -e reports && cd ..");
    // A server that sends a clone on to another address: a row follows no redirect.
    await refused(`git clone ${server.origin}/git/orders redirected`, "a redirect");

    const push = (size, name) => `cd stored && python -c 'import os; open("${name}", "wb").write(os.urandom(${size}))' && git add ${name} && git commit -qm ${name} && git push -q origin HEAD:refs/heads/${name}`;
    await run(`${push(5_000_000, "five")} && cd ..`);
    assert.equal(git("-C", "repos/orders.git", "cat-file", "-s", "five:five"), "5000000");
    await refused(`(${push(70_000_000, "seventy")})`, "byte limit exceeded");
    assert.equal(git("-C", "repos/orders.git", "branch", "--list", "seventy"), "");

    await run(`mkdir -p ~/.config/pip && ${writeCommand("~/.config/pip/pip.conf", `[global]\nindex-url = ${server.origin}/pypi/simple\n`)}`);
    await refused("pip install --no-input corp-tools", "No matching distribution found");
    await run(`echo 'machine ${host.split(":")[0]} login ci password t0ken' > ~/.netrc && pip install -q corp-tools`);
    await run("python -c 'import corp_tools; assert corp_tools.answer == 42'");
  });
} finally { rmSync(folder, { recursive: true, force: true }); }
