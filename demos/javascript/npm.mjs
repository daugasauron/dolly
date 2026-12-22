// npm and npx for Janis: a project's scripts, and what they run, as package.json says them.
// Packages are installed by janis-install. What npm does besides is refused by name.
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { constants, homedir } from "node:os";
import { basename, delimiter, dirname, join, resolve } from "node:path";

const usage = `usage: npm COMMAND [ARG...]
  install, i, add [NAME[@VERSION]...] [-D] [-E] [--no-save] [-g]
                      what package.json asks for, or a package added to it
  ci                  what package-lock.json says, into an empty node_modules
  run [NAME] [--if-present] [-- ARG...]
                      a script of package.json, its pre and post scripts with it
  test, start, stop   npm run test, start, stop
  exec, x [-p PACKAGE] [-c] COMMAND [ARG...]     as npx does
  init -y, ls, root, prefix, pkg get [KEY]
usage: npx [-y] [-p PACKAGE] [-c] COMMAND [ARG...]
                      a command of node_modules/.bin, or of a package fetched for it
-s, --silent leaves out npm's own lines; -C, --prefix DIR is where to run.
This is Dolly's npm: packages come through janis-install (man janis-install)
and run under Janis, which has no native addons, no worker threads and no
sockets to listen on. Install scripts are not run, and package-lock.json is
read and never written.`;

class Refusal extends Error {}
const refuse = (message, status = 1) => { throw Object.assign(new Refusal(message), { status }); };
const read = (file) => JSON.parse(readFileSync(file, "utf8"));

let silent = false;
const say = (line) => { if (!silent) console.log(line); };

// The nearest directory with a package.json, as npm looks for it.
function projectRoot() {
  for (let folder = process.cwd(); ; folder = dirname(folder)) {
    if (existsSync(join(folder, "package.json"))) return folder;
    if (folder === dirname(folder)) return null;
  }
}
function project() {
  const root = projectRoot() ?? refuse(`there is no package.json in ${process.cwd()} or above it`);
  try { return { root, manifest: read(join(root, "package.json")) }; }
  catch (error) { refuse(`${join(root, "package.json")}: ${error.message}`); }
}
// The commands of every node_modules from here up come first.
function environment(folder, more = {}) {
  const bins = [];
  for (let at = folder; ; at = dirname(at)) {
    bins.push(join(at, "node_modules/.bin"));
    if (at === dirname(at)) break;
  }
  return { ...process.env, PATH: [...bins, process.env.PATH].join(delimiter), NODE: "/usr/bin/node", INIT_CWD: process.env.INIT_CWD ?? started,
    npm_execpath: "/usr/bin/npm", npm_node_execpath: "/usr/bin/node", npm_config_user_agent: `npm/${version} node/${process.version} wasm wasm64`, ...more };
}
function run(command, args, options) {
  const { status, signal, error } = spawnSync(command, args, { stdio: "inherit", ...options });
  if (error) refuse(`${command}: ${error.code === "ENOENT" ? "command not found" : error.message}`, 127);
  return signal ? 128 + constants.signals[signal] : status;
}
const install = (args, options) => { const status = run("/usr/bin/janis-install", args, options); if (status) process.exit(status); };
const quoted = (text) => /^[\w@%+=:,./-]+$/.test(text) ? text : `'${text.replaceAll("'", `'\\''`)}'`;

function runScript(name, args, { ifPresent = false } = {}) {
  const { root, manifest } = project(), { scripts = {} } = manifest;
  // npm's own: without a start script, start runs server.js.
  if (name === "start" && !scripts.start && existsSync(join(root, "server.js"))) scripts.start = "node server.js";
  if (scripts[name] === undefined) {
    if (ifPresent) return 0;
    refuse(`there is no script ${name} in ${join(root, "package.json")}${Object.keys(scripts).length ? `; there are ${Object.keys(scripts).join(", ")}` : ""}`);
  }
  for (const event of [`pre${name}`, name, `post${name}`]) {
    if (scripts[event] === undefined) continue;
    const script = event === name && args.length ? `${scripts[event]} ${args.map(quoted).join(" ")}` : scripts[event];
    say(`\n> ${manifest.name ?? basename(root)}${manifest.version ? `@${manifest.version}` : ""} ${event}\n> ${script}\n`);
    const status = run("/bin/slop", ["-c", script], { cwd: root, env: environment(root, { npm_lifecycle_event: event, npm_lifecycle_script: scripts[event],
      npm_command: "run-script", npm_package_name: manifest.name ?? "", npm_package_version: manifest.version ?? "", npm_package_json: join(root, "package.json") }) });
    if (status) return status;
  }
  return 0;
}
function listScripts() {
  const { root, manifest } = project();
  console.log(`Scripts of ${manifest.name ?? root}:`);
  for (const [name, script] of Object.entries(manifest.scripts ?? {})) console.log(`  ${name}\n    ${script}`);
  return 0;
}

const nameOf = (spec) => /^(@[^/]+\/)?[^@]+/.exec(spec)?.[0] ?? refuse(`${spec} is not a package's name`);
// What package.json asks for and node_modules does not have: newer than the lock file.
const wanted = ({ dependencies = {}, devDependencies = {} }) => Object.entries({ ...devDependencies, ...dependencies });
function installProject({ root, manifest }) {
  install([], { cwd: root });
  const missing = wanted(manifest).filter(([name]) => !existsSync(join(root, "node_modules", name, "package.json")));
  if (missing.length) install(["--project", ...missing.map(([name, range]) => `${name}@${range}`)], { cwd: root });
}
function installCommand(args, flags) {
  if (flags.global) {
    if (!args.length) refuse("npm install -g needs a package's name");
    install(args, {});
    return 0;
  }
  if (!args.length) { installProject(project()); return 0; }
  const root = projectRoot() ?? process.cwd(), file = join(root, "package.json");
  install(["--project", ...args], { cwd: root });
  if (flags.noSave) return 0;
  const manifest = existsSync(file) ? read(file) : {}, section = flags.dev ? "devDependencies" : flags.optional ? "optionalDependencies" : "dependencies";
  for (const spec of args) {
    const name = nameOf(spec), asked = spec.slice(name.length + 1), { version } = read(join(root, "node_modules", name, "package.json"));
    for (const other of ["dependencies", "devDependencies", "optionalDependencies"]) if (manifest[other]) delete manifest[other][name];
    const entries = { ...manifest[section], [name]: /^[\^~<>=]|\s|\|/.test(asked) ? asked : flags.exact ? version : `^${version}` };
    manifest[section] = Object.fromEntries(Object.entries(entries).sort(([left], [right]) => left < right ? -1 : 1));
  }
  writeFileSync(file, `${JSON.stringify(manifest, null, 2)}\n`);
  if (existsSync(join(root, "package-lock.json"))) console.error("npm: package.json is changed and package-lock.json is not: this npm does not write it");
  return 0;
}
function cleanInstall() {
  const { root, manifest } = project(), file = join(root, "package-lock.json");
  if (!existsSync(file)) refuse("npm ci needs a package-lock.json; npm install does without");
  const locked = read(file).packages?.[""] ?? {};
  const differs = wanted(manifest).filter(([name, range]) => ({ ...locked.devDependencies, ...locked.dependencies })[name] !== range);
  if (differs.length) refuse(`package.json and package-lock.json do not agree on ${differs.map(([name]) => name).join(", ")}`);
  rmSync(join(root, "node_modules"), { recursive: true, force: true });
  install([], { cwd: root });
  return 0;
}

// npx: a command that is installed here, or one of a package fetched into npm's cache for it.
function execute(args) {
  const packages = [];
  let shell = false;
  while (args[0]?.startsWith("-")) {
    const option = args.shift();
    if (option === "--") break;
    if (option === "-p" || option === "--package") packages.push(args.shift() ?? refuse(`${option} needs a package`));
    else if (option.startsWith("--package=")) packages.push(option.slice(10));
    else if (option === "-c" || option === "--call") { shell = true; break; }
    else if (!["-y", "--yes", "--no", "--no-install", "-q", "--quiet"].includes(option)) refuse(`unknown option ${option}`);
    if (option === "--no" || option === "--no-install") packages.refused = true;
  }
  if (!args.length) refuse("name a command to run\n" + usage);
  const local = (name) => { for (const folder of environment(process.cwd()).PATH.split(delimiter)) if (existsSync(join(folder, name))) return join(folder, name); };
  let [command, ...rest] = args, folder = process.cwd();
  if (!packages.length && !shell && !local(command)) packages.push(command);
  if (packages.length) {
    if (packages.refused) refuse(`${packages[0]} is not installed here`);
    folder = join(homedir(), ".npm/_npx", packages.join("+").replaceAll("/", "_"));
    mkdirSync(folder, { recursive: true });
    if (!packages.every((spec) => existsSync(join(folder, "node_modules", nameOf(spec), "package.json")))) install(["--project", ...packages], { cwd: folder, stdio: ["ignore", "ignore", "inherit"] });
    if (packages.length === 1 && command === packages[0]) {
      const { name, bin } = read(join(folder, "node_modules", nameOf(command), "package.json"));
      const commands = typeof bin === "string" ? [basename(name)] : Object.keys(bin ?? {});
      command = commands.includes(basename(name)) ? basename(name) : commands.length === 1 ? commands[0] : refuse(`${name} has ${commands.length ? `the commands ${commands.join(", ")}: name one with npx -p ${name}` : "no command"}`);
    }
  }
  const env = environment(process.cwd(), { npm_command: "exec" });
  if (folder !== process.cwd()) env.PATH = join(folder, "node_modules/.bin") + delimiter + env.PATH;
  return shell ? run("/bin/slop", ["-c", args.join(" ")], { env }) : run(command, rest, { env });
}

function list() {
  const { root, manifest } = project();
  console.log(`${manifest.name ?? basename(root)}${manifest.version ? `@${manifest.version}` : ""} ${root}`);
  let missing = 0;
  for (const [name, range] of wanted(manifest)) {
    const file = join(root, "node_modules", name, "package.json");
    if (existsSync(file)) console.log(`  ${name}@${read(file).version}`);
    else { missing = 1; console.log(`  ${name}@${range} is not installed`); }
  }
  return missing;
}
function init() {
  if (existsSync("package.json")) refuse("there is a package.json here already");
  writeFileSync("package.json", `${JSON.stringify({ name: basename(process.cwd()).toLowerCase().replace(/[^a-z0-9._-]+/g, "-"), version: "1.0.0",
    main: "index.js", scripts: { test: "node --test" } }, null, 2)}\n`);
  say(`Wrote ${resolve("package.json")}`);
  return 0;
}

const version = "10.0.0+dolly", started = process.cwd();
const lifecycle = { t: "test", tst: "test", test: "test", start: "start", stop: "stop", restart: "restart" };
const refused = { publish: "publishing", login: "a login: put the token into ~/.npmrc", adduser: "a login: put the token into ~/.npmrc", audit: "audits",
  uninstall: "removals: change package.json, then npm install without node_modules", rm: "removals", remove: "removals", update: "updates: npm install NAME@VERSION",
  link: "links", workspaces: "workspaces", version: "versions", pack: "packing", view: "views of the registry", outdated: "lists of newer versions", search: "searches" };
function main(args) {
  // npm's own options may stand before the command or behind it, up to "--".
  const flags = {}, words = [], after = args.indexOf("--"), passed = after < 0 ? [] : args.slice(after + 1);
  if (after >= 0) args = args.slice(0, after);
  if (["exec", "x"].includes(args[0])) {
    // The first "--" ends npm's options: before a command it is for execute() to see, after one it goes.
    const given = args.slice(1), named = given.some((word, index) => !word.startsWith("-") && !["-p", "--package"].includes(given[index - 1]));
    return execute([...given, ...after < 0 || named ? [] : ["--"], ...passed]);
  }
  for (let index = 0; index < args.length; index++) {
    const arg = args[index], [option, value] = arg.startsWith("--") && arg.includes("=") ? [arg.slice(0, arg.indexOf("=")), arg.slice(arg.indexOf("=") + 1)] : [arg];
    if (!arg.startsWith("-")) words.push(arg);
    else if (["-s", "--silent", "--quiet"].includes(option)) silent = true;
    else if (["-g", "--global"].includes(option)) flags.global = true;
    else if (["-D", "--save-dev"].includes(option)) flags.dev = true;
    else if (["-O", "--save-optional"].includes(option)) flags.optional = true;
    else if (["-E", "--save-exact"].includes(option)) flags.exact = true;
    else if (option === "--no-save") flags.noSave = true;
    else if (option === "--if-present") flags.ifPresent = true;
    else if (["-C", "--prefix"].includes(option)) process.chdir(value ?? args[++index] ?? refuse(`${option} needs a directory`));
    else if (["-v", "--version"].includes(option)) { console.log(version); return 0; }
    else if (["-h", "--help"].includes(option)) { console.log(usage); return 0; }
    else if (["-w", "--workspace", "--workspaces", "-ws"].includes(option)) refuse("workspaces are not supported: run it in the workspace's own directory");
    else if (option === "--registry") process.env.npm_config_registry = value ?? args[++index];
    // Nothing of these is done in any case, or it is what is always done.
    else if (!["-y", "--yes", "-S", "--save", "--save-prod", "--no-audit", "--no-fund", "--ignore-scripts", "--prefer-offline", "--no-progress", "--legacy-peer-deps", "--loglevel"].includes(option)) refuse(`unknown option ${arg}; an option of a script goes after --`);
  }
  const [command, ...rest] = words;
  if (command === undefined || command === "help") { console.log(usage); return command === undefined ? 1 : 0; }
  if (["run", "run-script"].includes(command)) return rest.length ? runScript(rest[0], [...rest.slice(1), ...passed], flags) : listScripts();
  if (lifecycle[command]) return runScript(lifecycle[command], [...rest, ...passed], flags);
  if (["install", "i", "add"].includes(command)) return installCommand(rest, flags);
  if (["ci", "clean-install"].includes(command)) return cleanInstall();
  if (["ls", "list"].includes(command)) return list();
  if (command === "init") return init();
  if (command === "root") { console.log(flags.global ? "/usr/lib/node_modules" : join(projectRoot() ?? process.cwd(), "node_modules")); return 0; }
  if (command === "prefix") { console.log(flags.global ? "/usr" : projectRoot() ?? process.cwd()); return 0; }
  if (command === "pkg" && rest[0] === "get") { const { manifest } = project(); console.log(JSON.stringify(rest[1] ? rest[1].split(".").reduce((at, key) => at?.[key], manifest) ?? {} : manifest, null, 2)); return 0; }
  refuse(refused[command] ? `Dolly's npm does not do ${refused[command]}` : `unknown command ${command}: npm help lists what there is`);
}

// Started as `janis npm.mjs /usr/bin/npm ARG...` by the #! line of npm and npx.
const [, , name, ...args] = process.argv;
try { process.exitCode = basename(name ?? "npm") === "npx" ? ["-v", "--version"].includes(args[0]) ? main(["-v"]) : execute(args) : main(args); }
catch (error) {
  if (!(error instanceof Refusal)) throw error;
  console.error(`npm: ${error.message}`);
  process.exitCode = error.status;
}
