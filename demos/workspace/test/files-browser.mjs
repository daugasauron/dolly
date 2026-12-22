// The files a company has, each opened and saved by its program in default, and what the copy no longer
// holds (files/contents.py counts it): real forms, statistics and tools of GOV.UK (Open Government
// Licence 3.0) and, for slides, comments and tracked changes, Apache POI's test files. A loss that the
// table below does not name fails, and so does a named one that no longer happens.
// Usage: [DOLLY_BROWSER=firefox] [COMPANY_FILES="es1.docx ..."] node demos/workspace/test/files-browser.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { demoTest, writeCommand } from "../../browser.mjs";
import { shell } from "../../landing/test/landing.mjs";

const gov = "https://assets.publishing.service.gov.uk/media";
const poi = "https://raw.githubusercontent.com/apache/poi/ecfbf38970c73cc48e33dab65238af509dfbe74a/test-data";
// Name, address, SHA-256 and what its program is known to lose: grouped drawings, rules of Excel 2010
// over whole columns, Microsoft's sensitivity label, and the date and number on a notes page.
const files = [
  ["es1.docx", `${gov}/68d50dff9ce370a7e0a0fc9a/Template_ES1.docx`,
    "d4a31c4af8f0a31f5022330e4072b7cd4719a9c97eafe03f969a77350b954ea3"],
  ["flexible-working.docx", `${gov}/65f1a247981227a772f6136e/request-flexible-working-docx-form.docx`,
    "055fe6227daa62d63d0764158214c9a7bdac55427b37cd27229118efa65bc673"],
  ["pay.docx", `${gov}/6058831cd3bf7f2f0cd61cba/pay-flex-pro-forma-2_.docx`,
    "75ded2b0af055aaac02d0e282c6cf1c72116cd6fd40dfd4e900eb1a6bc64e416"],
  ["response.docx", `${gov}/640067008fa8f527f4f54b37/Applicant_s_response_template.docx`,
    "3d709b94da96e91c83e7c901b3b1dca1b4d1403f0602696eff8c77973d2aae92"],
  ["consent.docx", `${gov}/5fda23f4e90e071be88db5b1/PHE_11843_Covid-19_Consent_form_able-self.docx`,
    "98146058d592c47dfa8899d292f317e15aca0abfb93a13db9f46e6986947745a"],
  ["procurement.xlsx", `${gov}/6a19a5b0916cd732dcdaad2c/Toolkit_6_Procurement_Options_Assessment_NISTA_.xlsx`,
    "290d1cf296f4b6ddbbeda3e74338a108fd59af9dac41109354c04cfcd4dc0d29"],
  ["scope.xlsx", `${gov}/6a19a2cd59fb7a60f827f524/Toolkit_3_Service_scope_responsibilities_NISTA.xlsx`,
    "153f6f8cba5765fcf3afbfce616d1c88f6561ce154385225e09042cf97b56e86"],
  ["return.xlsx", `${gov}/69df717561d2e8e9b9e42d50/QRC4_quarterly_return_of_Council_Taxes_and_non-domestic_rates_2025_to_2026_-_data_preparation_template.xlsx`,
    "ab5b3a47f1199a429ac36792131c8721a1b862d4e8903e5085b0778fdf15cd14", ["sensitivity label"]],
  ["statistics.xlsx", `${gov}/6afd795d2ee8ec8187b57000/age-assessments-detailed-datasets-sep-2026.xlsx`,
    "f0ad3a3366b9b341f025ffb86c13e22346551935eca70866c885b7cc3d3a2dbc"],
  ["transactions.xlsm", `${gov}/5f8d9522e90e0727cb0fb193/Transaction__List.xlsm`,
    "574ebe87927526efba8475e6cbba88f2daa3c97bbda2d4885a3a6c77b43a9501", ["shapes", "descriptions for the blind"]],
  ["participants.xlsm", `${gov}/606daaa3e90e074e56b19f0b/Participant_data_schema_v10.xlsm`,
    "0984e9ccbfc7a9a046926b87fac39f017b328775b4277356076955ba60f9a7a1", ["conditional formats", "descriptions for the blind"]],
  ["changes.docx", `${poi}/document/delins.docx`,
    "7ecad102602586be7f1371f117fc567ea47f3ed0ca703b353e003002f1ff8d3f"],
  ["comment.docx", `${poi}/document/testComment.docx`,
    "06b63b13f0b78a7179151af52c2282557c1ed204899feee9fcef4ca575344f97"],
  ["comments.pptx", `${poi}/slideshow/45545_Comment.pptx`,
    "0295a51f63150e3ee680154d07dab88062ba2306030b790561f85436f3ded7c8", ["shapes", "letters"]],
  ["shapes.pptx", `${poi}/slideshow/shapes.pptx`,
    "19fde9b87e33dd1a95fdbba0cf6abc2278bf03874f4665c7f8b88b6afe4a2571"],
  ["smartart.pptx", `${poi}/slideshow/smartart-simple.pptx`,
    "238ff6433dac00b2722edb9a29d97f56ab4f3c9c37f33a73d6f53baf494916aa"],
  ["video.pptx", `${poi}/slideshow/EmbeddedVideo.pptx`,
    "7940e3b1a339db11f00b65399a2fe77e0e85a5da3a30ac8d6c8a0a77527b2ab2"],
  ["layouts.pptx", `${poi}/slideshow/layouts.pptx`,
    "9c3d53afa3115de2ba72ec77637a616aeed505a6ff3b30a46db871c4edd32be5", ["shapes", "letters"]],
];
// Read only, or by another way: each with a command and what it has to say.
const read = [
  ["budget.xls", `${gov}/5a7c2e8240f0b674ed20f5a7/cscf-budget-template.xls`, "67dd99d582ee81ea344212c0ca7a4a16bea4b43a07841456fc17a6d253318b8a", "gridcraft",
    "gridcraft-cli convert budget.xls budget.xlsx && unzip -p budget.xlsx xl/sharedStrings.xml", /GRAND TOTAL/],
  ["transcript.doc", `${gov}/69a019a56457311dafbbcd29/transcript-of-the-fsas-prepacked-for-direct-sale-ppds-food-labelling-webinar-for-uk-food-businesses.doc`,
    "1870fc35ae1cf847c34f413176f1bf935bd88a5f331dfaf18fb7e12839cd7279", "wordcraft",
    "wordcraft-cli convert transcript.doc transcript.docx && wordcraft-cli text transcript.docx", /deputy director of food safety policy/],
  // The total Python's csv makes of the same column.
  ["spending.csv", `${gov}/5b7ffd9aed915d74c810b118/HMRC_spending_over_25000_for_July_2018.csv`,
    "0667c482f66a6b433a29211ea663e511a5cb2b7cc69d4cc884d8f8ce67e54194", "gridcraft",
    "gridcraft-cli eval '=TEXT(SUM(H:H),\"0.00\")' --in spending.csv", /^117497681\.85$/],
  ["memorandum.pdf", `${gov}/6b1a797a9155be4b7811ed0a/E03741972__HC_791__-_EXPLANATORY_MEMORANDUM__Web_Accessible_.pdf`,
    "330d80fbcfcc3684b7f8cc50a72a3e0678478088023c626c2a8174a0fcbe40a7", "poppler",
    "pdfinfo memorandum.pdf && pdftotext memorandum.pdf -", /Pages: +14[\s\S]*PRESENTED TO PARLIAMENT ON 10 DECEMBER 2026/],
];
const asked = process.env.COMPANY_FILES?.split(" ");
const wanted = ([name]) => !asked || asked.includes(name);
const chosen = files.filter(wanted), looked = read.filter(wanted);
const cached = Object.fromEntries([...chosen, ...looked].map(([name, url, sha256]) => [name, execFileSync("bash",
  ["scripts/fetch-verified-file.sh", url, sha256, `.cache/company-files/${sha256}`], { encoding: "utf8" }).trim()]));
const program = name => ({ docx: "wordcraft", pptx: "deckcraft" })[name.split(".").pop()] ?? "gridcraft";

await demoTest("company files", { image: "default", timeout: 1_800_000, browser: process.env.DOLLY_BROWSER,
  server: { fixtures: { ...cached, "contents.py": "demos/workspace/test/files/contents.py" } } }, async ({ server, open }) => {
  const { page, run } = await open({ policy: { rules: [{ origin: server.origin, pathPrefix: "/fixture/", methods: ["GET"] }] } });
  for (const name of new Set(["curl", "python", "poppler", "unzip", ...chosen.map(([name]) => program(name)), ...looked.map(([, , , name]) => name)])) await run(`amy install ${name}`);
  await run("nena enable console"); // For shell().
  await run(`mkdir /tmp/files && cd /tmp/files && ${["contents.py", ...Object.keys(cached)]
    .map(name => `curl -fsS -O ${server.origin}/fixture/${name}`).join(" && ")}`);
  const say = async command => {
    const { output, errors, status } = await shell(page, `cd /tmp/files && ${command}`);
    assert.equal(status, 0, `${command}\n${output}${errors}`);
    return output.trim();
  };
  const wrong = [];
  for (const [name, , , known = []] of chosen) {
    const started = Date.now();
    try {
      await say(`${program(name)}-cli convert ${name} saved-${name}`);
      const losses = (await say(`python contents.py ${name} saved-${name}`)).split("\n").filter(line => line !== "nothing");
      console.log(`${name}, ${program(name)}, ${((Date.now() - started) / 1000).toFixed(1)} s: loses ${losses.join("; ") || "nothing"}`);
      const things = losses.map(loss => loss.replace(/ \d+ -> .*/, ""));
      if (things.sort().join() !== [...known].sort().join()) wrong.push(`${name}: loses ${losses.join("; ") || "nothing"}, known: ${known.join(", ") || "nothing"}`);
      // As a PDF, for who has no Office.
      await say(`${program(name)}-cli convert ${name} ${name}.pdf && pdfinfo ${name}.pdf`);
    } catch (error) {
      wrong.push(`${name}: ${error.message}`);
    }
  }
  for (const [name, , , , command, expected] of looked) {
    const said = await say(command).catch(error => error.message);
    if (!expected.test(said)) wrong.push(`${name}: ${command} said ${said.slice(0, 400)}`);
  }
  if (chosen.some(([name]) => program(name) === "gridcraft")) {
    // A code keeps its leading zeros only where the CSV is read as text.
    await run(`cd /tmp/files && ${writeCommand("codes.csv", "code,amount\n01234,5\n")}`);
    assert.equal(await say("gridcraft-cli cat codes.csv --range A2"), "1234");
    assert.equal(await say(`gridcraft-cli run --quiet --cmd 'file.open={"path":"codes.csv","csvAsText":true}' --out codes.xlsx && ` +
      "gridcraft-cli cat codes.xlsx --range A2"), "01234");
  }
  assert.deepEqual(wrong, []);
});
