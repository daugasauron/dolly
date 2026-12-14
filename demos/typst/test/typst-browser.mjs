// Typst in default, as a person installs it: a document with a table, an SVG image and Japanese
// text, which imports a package (@preview/hello, a fixture fetched into the package cache as a
// Typst Universe package is: its archive over http@0), compiled to PDF, which poppler reads back,
// and to PNG.
// Usage: [DOLLY_BROWSER=firefox] node demos/typst/test/typst-browser.mjs
import { browsers } from "../../browsers.mjs";
import { demoTest, writeCommand } from "../../browser.mjs";

const fixtures = { "hello-0.1.0.tar.gz": "demos/typst/test/fixtures/hello-0.1.0.tar.gz" };
const logo = '<svg xmlns="http://www.w3.org/2000/svg" width="40" height="40"><circle cx="20" cy="20" r="18" fill="#f2d45c"/></svg>';
const document = `#import "@preview/hello:0.1.0": greet
#set page(width: 14cm, height: auto, margin: 1cm)
= Spending by city
#greet("Dolly")
#table(columns: 2, [City], [Spent], [Osaka], [38.0], [Leeds], [79.0])
#image("logo.svg", width: 1cm)
#text(font: "Noto Sans JP")[日本語の文章も書けます。]`;
const cache = "/tmp/typst-packages";

for (const browser of browsers) {
  await demoTest("typst", { image: "default", timeout: 900_000, browser, server: { fixtures } }, async ({ server, open }) => {
    const { run } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
    await run("amy install typst && amy install poppler && amy install curl");
    // A package goes into the cache at preview/NAME/VERSION, as Typst would download it.
    await run(`mkdir -p ${cache}/preview/hello/0.1.0 && curl -fsS ${server.origin}/fixture/hello-0.1.0.tar.gz | ` +
      `gzip -dc | tar -xf - -C ${cache}/preview/hello/0.1.0`);
    await run(`mkdir /tmp/doc && cd /tmp/doc && ${writeCommand("logo.svg", logo)} && ${writeCommand("report.typ", document)}`);
    await run(`cd /tmp/doc && typst compile --package-cache-path ${cache} report.typ && ` +
      "pdfinfo report.pdf | grep -q '^Pages: *1$' && pdftotext report.pdf - | tr -d ' ' > text.txt && " +
      "grep -q 'Spendingbycity' text.txt && grep -q 'Hello,Dolly!' text.txt && grep -q 'Osaka' text.txt && " +
      "grep -q '79.0' text.txt && grep -q '日本語の文章も書けます。' text.txt && pdffonts report.pdf | grep -q NotoSansJP");
    await run(`cd /tmp/doc && typst compile --package-cache-path ${cache} --format png --ppi 72 report.typ page.png && ` +
      "test \"$(head -c 4 page.png | tail -c 3)\" = PNG");
  });
}
