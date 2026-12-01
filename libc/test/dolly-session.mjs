// A session of a served Dolly release in a headless browser, driven as the
// browser tests drive one (__dolly.submit, the visible terminal), for programs
// built on the host against Dolly's libc (libc/test/session.mjs, libc-test.mjs).
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";

export const project = resolve(import.meta.dirname, "../..");
const origin = process.env.LIBC_ORIGIN ?? "http://127.0.0.1:9045";
// An image with cc, threads@0 and dso@0: the compiler's own, as v0.1.9's
// system declares no dso@0.
const route = process.env.LIBC_ROUTE ?? "/v0.1.9/llvm-tablegen/";
export const contract = resolve(project, "build/libc-contract.wasm");

// The served release's process contract, which programs are stamped with.
export async function fetchContract() {
  const response = await fetch(`${origin}${route.replace(/[^/]+\/$/, "")}dist/dolly-process-0.wasm`);
  if (!response.ok) throw new Error(`contract: ${response.status}`);
  writeFileSync(contract, Buffer.from(await response.arrayBuffer()));
}

// COMMAND in the pinned container with the project mounted, cc.sh's contract set.
export function inContainer(command, { cwd = project } = {}) {
  const pins = readFileSync(resolve(project, "config/source-pins.sh"), "utf8");
  const image = /^DOLLY_EMSDK_IMAGE='([^']+)'/m.exec(pins)[1];
  return execFileSync("podman", ["run", "--rm", "--userns=keep-id", "-e", `LIBC_CONTRACT=${contract}`,
    "-v", `${project}:${project}`, "-w", cwd, image, "bash", "-euc", command],
  { encoding: "utf8", stdio: ["ignore", "pipe", "pipe"], maxBuffer: 1 << 26 });
}

export async function openSession(name = process.env.LIBC_BROWSER ?? "chromium") {
  const { chromium, firefox } = await import(resolve(project, "node_modules/playwright-core/index.mjs"));
  const browser = name === "firefox"
    ? await firefox.launch({ headless: true })
    : await chromium.launch({ channel: "chrome", headless: true, args: ["--no-sandbox", "--disable-gpu"] });
  const page = await browser.newPage({ viewport: { width: 1400, height: 1000 } });
  page.setDefaultTimeout(600_000);
  await page.goto(origin + route);
  await page.waitForFunction(() => ["ready", "failed"].includes(document.documentElement.dataset.dollyStatus),
    null, { timeout: 180_000 });
  if (await page.evaluate(() => document.documentElement.dataset.dollyStatus) !== "ready")
    throw new Error(await page.locator("#bootstrap-log").textContent());
  await page.evaluate(() => __dolly.waitForInteractiveTerminal(/dolly:[^\n]*\$\s*$/, "shell"));
  const submit = command => page.evaluate(command => __dolly.submit(command), command);
  const screen = () => page.evaluate(() => __dolly.visibleTerminalText());

  // A file's lines, read off the screen thirty at a time.
  async function lines(path, width = 200) {
    await submit(`clear; wc -l < ${path}`);
    const count = Number((await screen()).match(/^\s*(\d+)\s*$/m)?.[1] ?? 0);
    const result = [];
    for (let first = 1; first <= count; first += 30) {
      await submit(`clear; sed -n '${first},${first + 29}p' ${path} | cut -c1-${width}`);
      const shown = (await screen()).split("\n");
      const start = shown.findIndex(line => line.includes("clear; sed -n"));
      result.push(...shown.slice(start + 1).filter(line => !/dolly:[^\n]*\$\s*$/.test(line))
        .slice(0, Math.min(30, count - first + 1)));
    }
    return result;
  }

  // The file's bytes at TARGET, in pieces a command line holds (about 3 KB),
  // appended to parts of 256 KB that are joined at the end.
  async function transfer(file, target) {
    const bytes = readFileSync(file);
    const quote = value => `'${value.replaceAll("'", "'\\''")}'`;
    const escaped = byte => byte >= 0x20 && byte < 0x7f && byte !== 0x5c && byte !== 0x25
      ? String.fromCharCode(byte) : `\\0${byte.toString(8).padStart(3, "0")}`;
    const parts = [];
    for (let offset = 0; offset < bytes.length; offset += 3072) {
      const part = `${target}.${String(Math.floor(offset / 262144)).padStart(4, "0")}`;
      if (parts.at(-1) !== part) parts.push(part);
      const piece = [...bytes.subarray(offset, offset + 3072)].map(escaped).join("");
      if (await submit(`printf %b ${quote(piece)} >> ${part}`) !== 0) throw new Error(`${target}: at ${offset}`);
    }
    await submit(`cat ${parts.join(" ")} > ${target} && rm ${parts.join(" ")}`);
    await submit(`clear; sha256sum ${target}`);
    if (!(await screen()).includes(createHash("sha256").update(bytes).digest("hex")))
      throw new Error(`${target}: hash mismatch`);
  }

  // Ctrl+C at the terminal while COMMAND runs in the foreground: its status.
  async function interrupted(command) {
    const running = submit(command);
    await page.waitForFunction(() => __dolly.terminal.foregroundInterruptible());
    await page.locator("#keyboard").focus();
    await page.keyboard.press("Control+c");
    return running;
  }

  return { browser, submit, screen, lines, transfer, interrupted };
}
