// Tesseract in default, as a person installs it, on two pages made for the test as scans are
// (rotated a little, noisy, JPEG): an English page in an image-only PDF, which poppler's pdftoppm
// draws and Tesseract reads, then writes again as a searchable PDF that pdftotext reads back; and
// a Japanese page (Natsume Soseki's opening lines), read with the jpn model.
// Usage: [DOLLY_BROWSER=firefox] node demos/tesseract/test/tesseract-browser.mjs
import { browsers } from "../../browsers.mjs";
import { demoTest } from "../../browser.mjs";

const fixtures = { "english-scan.pdf": "demos/tesseract/test/fixtures/english-scan.pdf",
  "japanese-page.jpg": "demos/tesseract/test/fixtures/japanese-page.jpg" };
const english = "The quick brown fox jumps over the lazy dog. Dolly runs real programs in a browser tab. " +
  "Scanned pages become text an agent can read.";
const japanese = "吾輩は猫である。名前はまだ無い。どこで生れたかとんと見当がつかぬ。何でも薄暗いじめじめした所で";
// Words separated by single spaces, or, for Japanese, no spaces at all.
const words = command => `$(${command} | tr -s ' \\n\\f' '   ' | sed 's/^ *//; s/ *$//')`;
const glyphs = command => `$(${command} | tr -d ' \\n\\f')`;

for (const browser of browsers) {
  await demoTest("tesseract", { image: "default", timeout: 900_000, browser, server: { fixtures } }, async ({ server, open }) => {
    const { run } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
    await run("amy install tesseract && amy install poppler && amy install curl");
    await run(`mkdir /tmp/scans && cd /tmp/scans && curl -fsS -O ${server.origin}/fixture/english-scan.pdf && ` +
      `curl -fsS -O ${server.origin}/fixture/japanese-page.jpg`);
    // The scanned PDF holds no text; its page drawn at the scan's resolution is read.
    await run("cd /tmp/scans && test -z \"$(pdftotext english-scan.pdf - | tr -d ' \\n\\f')\" && " +
      "pdftoppm -r 300 -png english-scan.pdf page && " +
      `test "${words("tesseract page-1.png - -l eng 2> /dev/null")}" = "${english}"`);
    // Written again as a searchable PDF: its text layer is what poppler reads.
    await run("cd /tmp/scans && tesseract page-1.png searchable -l eng pdf 2> /dev/null && " +
      `test "${words("pdftotext searchable.pdf -")}" = "${english}"`);
    await run(`cd /tmp/scans && test "${glyphs("tesseract japanese-page.jpg - -l jpn 2> /dev/null")}" = "${japanese}"`);
  });
}
