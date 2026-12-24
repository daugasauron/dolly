// What an example does not hold itself, written into it: the page and gateway.py out of the company guide
// (docs/company.md), the colours and icon `dolly-build init` gives, the services' skills (services/skills)
// and the stand-ins' keys, unless keys.env is there. `npm run build` runs it.
//   node take.mjs EXAMPLE
import { cp, mkdir, readFile, writeFile } from "node:fs/promises";
import { existsSync } from "node:fs";
import { dirname, join } from "node:path";

const here = import.meta.dirname, root = join(here, "../..");
const fromGuide = ["gateway.py", "public/index.html", "public/page.css", "public/main.mjs", "public/models.json", "public/skills/sandbox/SKILL.md"];
const services = { engineering: ["services", "github", "jira", "confluence"], support: ["services", "jira", "confluence"], finance: [], people: ["services", "confluence"] };

export async function take(example, directory = join(here, example)) {
  const guide = await readFile(join(root, "docs/company.md"), "utf8");
  const files = new Map([...guide.matchAll(/^```\w+ (\S+)\n([^]*?)^```$/gm)].map(([, file, text]) => [file, text]));
  const write = async (file, text) => {
    await mkdir(dirname(join(directory, file)), { recursive: true });
    await writeFile(join(directory, file), text);
  };
  for (const file of fromGuide) {
    if (!files.has(file)) throw new Error(`docs/company.md no longer holds ${file}`);
    await write(file, files.get(file).replaceAll("acme-workspace", example).replaceAll("Acme's model", "The company's model").replaceAll("Acme workspace", "Workspace"));
  }
  for (const file of ["theme.json", "icon.svg"]) await write(`public/${file}`, await readFile(join(root, "scripts/dolly-build-init/public", file)));
  for (const skill of services[example]) await cp(join(here, "services/skills", skill), join(directory, "public/skills", skill), { recursive: true });
  if (!existsSync(join(directory, "keys.env"))) {
    await write("keys.env", "# The stand-ins' keys (../standins.py). Yours go here; never commit this file.\nLLM_KEY=llm-standin\n" +
      "GITHUB_TOKEN=github-standin\nATLASSIAN_USER=workspace@corp.example\nATLASSIAN_TOKEN=atlassian-standin\n");
  }
}

if (process.argv[1] === import.meta.filename) {
  if (!services[process.argv[2]]) throw new Error(`usage: node take.mjs ${Object.keys(services).join("|")}`);
  await take(process.argv[2]);
}
