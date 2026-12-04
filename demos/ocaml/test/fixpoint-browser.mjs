// Upstream's fixpoint in a session: in default with the cc, gzip, curl and git
// packages (configure's sed check runs git's diff), the ones Dollyfile-ocaml uses
// (gnu-config) and the host modules it declares (nena enables them, as a person
// would), its rows run again up to its make bootstrap, which fails unless the
// compiler that boot/ocamlc built reproduces itself.
// Usage: [DOLLY_BROWSER=firefox] node demos/ocaml/test/fixpoint-browser.mjs
import { readFile } from "node:fs/promises";
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";
import { inspectDollyfile } from "../../../site/dollyfile-view.mjs";
import { sitePath } from "../../../page/static-asset.mjs";

const recipe = new URL("../Dollyfile-ocaml", import.meta.url);
const { rows, hostRequirements } = inspectDollyfile(await readFile(recipe, "utf8"), recipe.href);
const modules = hostRequirements.filter(module => module !== "runtime@0").map(module => module.replace(/@0$/, ""));
const used = rows.filter(row => row.directive === "USE").map(row => row.args.split(" ")[0].replace(/^.*\/Dollyfile-/, ""));
const steps = rows.slice(0, rows.findIndex(row => row.args.includes(" make -j4 bootstrap")) + 1)
  .filter(row => ["SOURCE", "SLOP"].includes(row.directive));

for (const browser of browsers) {
  await demoTest("ocaml fixpoint", { image: "default", timeout: 1_800_000, browser }, async ({ server, open }) => {
    const { run } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/dist/static/ocaml/", methods: ["GET"] }] } });
    await run(`nena enable ${modules.join(" ")} && ${["cc", "gzip", "curl", "git", ...used].map(name => `amy install ${name}`).join(" && ")}`);
    for (const { directive, args } of steps) {
      if (directive === "SOURCE") {
        const [source, , path] = args.split(" ");
        await run(`curl -fsS ${server.origin}${sitePath(source)} -o ${path}`);
      } else {
        const [, directory = "/", command] = args.match(/^(?:CWD (\S+) )?(.*)$/s);
        const started = Date.now();
        await run(`cd ${directory} && ${command}`);
        console.log(`${browser}: ${command} in ${Math.round((Date.now() - started) / 1000)} s`);
      }
    }
  });
}
