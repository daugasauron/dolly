// tina's lantern and knot beside their sources: a colour goes into the file tune, which the running program reads; the source is
// compiled in Dolly, by the Mojo compiler amy installs at the first press.
import { hostManifests } from "../host/manifests.mjs";
import { boot } from "../page/browser.mjs";

const at = id => document.getElementById(id), says = text => { at("says").textContent = text; };
const declared = ["runtime", "display", "input", "touch", "gpu", "aretha", "console", "packages", "threads", "dso", "http"];
const uncover = () => at("still").classList.add("gone");
// The still picture stands until the program has drawn; where it never does, what lies under it says why.
setTimeout(uncover, 30_000);
const dolly = await boot(at("dolly"), { images: new URL("../", location.href).href, image: "lantern",
  modules: hostManifests.filter(({ name }) => declared.includes(name)).map(({ url }) => url), http: { policy: { rules: [] } } })
  .catch(error => { uncover(); says(`Dolly did not start: ${error.message}`); throw error; });
const drawn = async more => {
  const from = dolly.gpu?.stats?.frames ?? 0;
  for (const end = Date.now() + 20_000; (dolly.gpu?.stats?.frames ?? 0) < from + more && Date.now() < end;) await new Promise(done => setTimeout(done, 50));
};

// A program of Dolly's with `input` to read: its status and what it wrote.
async function run(argv, input = "") {
  const program = await dolly.openConsole({ argv, pipes: true });
  const text = async stream => { let all = ""; for await (const part of stream.pipeThrough(new TextDecoderStream())) all += part; return all; };
  const wrote = Promise.all([text(program.output), text(program.errors)]);
  for (let rest = new TextEncoder().encode(input); rest.length;) rest = rest.subarray(await program.write(rest));
  await program.endInput();
  return { status: await program.exited, text: (await wrote).join("") };
}
const slop = (command, input) => run(["/bin/slop", "-c", `cd /workspace && ${command}`], input);

const sources = {};
let shown = "lantern";
const welcome = "Turn it with the mouse or a finger. A colour changes at once; a change in the source is compiled here, in this tab.";
const show = (name = shown) => slop(`echo ${name} > shown && kill $(cat running)`);
// A compile beside the running picture takes twice as long, so the program ends for it and its last picture stands.
async function rest() {
  const last = document.createElement("canvas"), display = document.getElementById("gpu-display"), picture = new Image();
  [last.width, last.height] = [display.width, display.height];
  last.getContext("2d").drawImage(display, 0, 0);
  picture.src = last.toDataURL("image/jpeg", 0.9);
  await picture.decode();
  at("still").style.backgroundImage = `url(${picture.src})`;
  at("still").classList.remove("gone");
  await new Promise(done => setTimeout(done, 700));
  await slop("cat > rest", "#!/bin/slop\nexec sleep 100000\n");
  await show("rest");
}

// Each stage.tune("name", Vec3(r, g, b)) of the source is a colour to choose. The program counts in light, the page's colours do not.
const colours = {};
const toPage = light => Math.round(255 * Math.min(1, light) ** (1 / 2.2)).toString(16).padStart(2, "0");
const toLight = hex => ((parseInt(hex, 16) / 255) ** 2.2).toFixed(3);
let writing = false, waiting = false;
async function tune() {
  if (writing) { waiting = true; return; }
  writing = true;
  do {
    waiting = false;
    await slop("cat > tune.new && mv tune.new tune", Object.entries(colours).map(([name, value]) => `${name} ${value}\n`).join(""));
  } while (waiting);
  writing = false;
}
function offerColours() {
  at("colours").replaceChildren(...[...sources[shown].matchAll(/stage\.tune\("(\w+)", Vec3\(([\d.]+), ([\d.]+), ([\d.]+)\)\)/g)].map(([, name, ...light]) => {
    const label = document.createElement("label"), input = document.createElement("input"), now = colours[name]?.split(" ") ?? light;
    input.type = "color";
    input.value = `#${now.map(toPage).join("")}`;
    input.addEventListener("input", () => { colours[name] = input.value.match(/\w\w/g).map(toLight).join(" "); void tune(); });
    label.append(name, input);
    return label;
  }));
}
function offer() {
  for (const button of document.querySelectorAll("[data-shows]")) button.setAttribute("aria-pressed", button.dataset.shows === shown);
  at("growths").hidden = shown !== "lantern";
  at("source").value = sources[shown];
  at("source").scrollTop = 0;
  offerColours();
}

for (const button of document.querySelectorAll("[data-key]")) button.addEventListener("click", () => { if (!at("compile").disabled) dolly.key(button.dataset.key, `Digit${button.dataset.key}`); });
for (const button of document.querySelectorAll("[data-shows]")) button.addEventListener("click", async () => {
  if (button.dataset.shows === shown || at("compile").disabled) return;
  sources[shown] = at("source").value;
  shown = button.dataset.shows;
  at("errors").hidden = true;
  says(welcome);
  offer();
  await show();
});

let compiler = false;
at("compile").addEventListener("click", async () => {
  const from = Date.now(), name = shown;
  at("compile").disabled = true;
  at("errors").hidden = true;
  sources[name] = at("source").value;
  let doing = compiler ? "Compiling" : "Fetching the Mojo compiler, once";
  const clock = setInterval(() => says(`${doing}: ${Math.round((Date.now() - from) / 1000)} s. The picture waits.`), 250);
  try {
    await rest();
    if (!compiler) {
      const got = await run(["/bin/amy", "install", "tina-mojo"]);
      if (got.status) throw new Error(got.text);
      compiler = true;
      doing = "Compiling";
    }
    const began = Date.now(), built = await slop(`cat > ${name}.mojo && mojo build ${name}.mojo -Xlinker --strip-all -o new && mv new ${name}`, sources[name]);
    if (built.status) throw new Error(built.text);
    offerColours();
    says(`Compiled in this tab in ${Math.round((Date.now() - began) / 1000)} s.`);
  } catch (error) {
    at("errors").textContent = error.message.slice(0, 4000);
    at("errors").hidden = false;
    says("It did not compile. The picture is the last one that did.");
  } finally {
    clearInterval(clock);
    await show();
    await drawn(3);
    uncover();
    at("compile").disabled = false;
  }
});

await drawn(8);
uncover();
for (const name of ["lantern", "knot"]) sources[name] = (await run(["/bin/cat", `/workspace/${name}.mojo`])).text;
offer();
at("source").disabled = at("compile").disabled = false;
says(welcome);
