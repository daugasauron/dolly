// musl's libc-test in its image: every program's status, as libc-test prints
// it, equals expected.txt beside this directory. A libc change that fixes or
// breaks a test shows here as the lines that differ; update the list with it.
// The programs run as libc-test runs them, but the two variants side by side,
// and the programs expected to run out of their 20 seconds beside them, each on
// its own: one after another they were most of the run. The others have 200: three
// that fill the memory need 17 to 22 on a busy PC.
// Usage: [DOLLY_BROWSER=firefox] node demos/libc-test/test/libc-test-browser.mjs
import { readFileSync } from "node:fs";
import { demoTest, writeCommand } from "../../browser.mjs";

const expected = readFileSync(new URL("../expected.txt", import.meta.url), "utf8");
const hanging = expected.split("\n").filter(line => line.startsWith("124 ")).map(line => line.split(" ").slice(1));
const variants = ["plain", "pthread"];

// libc-test's loop, for the programs of VARIANT that the file LIST names, each ended after SECONDS.
const programs = `cd "$(mktemp -d)" && ln -s /usr/lib/libc-test/$1 src || exit 1
for program in $(cat $2); do
  if test -f src/$program; then
    timeout $3 src/$program > /dev/null 2>&1
    echo "$? $1 $program"
  else
    echo "nobuild $1 $program"
  fi
done`;
const start = (name, variant, seconds) => `sh programs.sh ${variant} /tmp/libc/${name}.list ${seconds} > ${name}.got &`;
const all = ["cd /tmp/libc",
  ...hanging.flatMap(([variant, program], index) =>
    [`echo ${program} > hanging-${index}.list`, `echo ${program} >> ${variant}.hanging`, start(`hanging-${index}`, variant, 20)]),
  ...variants.flatMap(variant =>
    [`grep -vxF -f ${variant}.hanging /usr/lib/libc-test/${variant}.list > ${variant}.list`, start(variant, variant, 200)]),
  "wait", "cat *.got | sort > got.txt", "sort expected.txt > want.txt", "diff want.txt got.txt"].join("\n");

await demoTest("libc-test", { image: "libc-test", timeout: 900_000, browser: process.env.DOLLY_BROWSER }, async ({ open }) => {
  const { run } = await open();
  await run("mkdir /tmp/libc && cd /tmp/libc");
  for (const [name, text] of Object.entries({ "expected.txt": expected, "programs.sh": programs, "all.sh": all })) {
    await run(writeCommand(name, text));
  }
  await run("sh all.sh");
});
