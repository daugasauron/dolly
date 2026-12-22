// The people example's conversation, the model's side of it scripted: the policy is read, the letter that
// confirms a leave written and opened in WordCraft, then made a PDF and opened in Evince.
import { windowOf } from "./finance-story.mjs";

const bash = (command, timeout = 120) => ["bash", { command, timeout }];
const letter = `<body style="font-family: Source Sans 3">
<h1>Your parental leave</h1>
<p>Dear Sam,</p>
<p>We are glad to confirm your parental leave of <b>24 weeks at full pay</b>, from 1 March to 15 August 2027.</p>
<p>You may split it into at most three parts, taken within 18 months. If your plans change, tell your manager and us.</p>
<p>With our best wishes to you and your family,</p>
<p>[name], people team</p>
</body>
`;

export const story = [
  { says: "Draft the letter", answer: "The letter is open beside us.\n\n- **24 weeks at full pay**, from 1 March to 15 August 2027: the page Parental leave, for someone " +
      "with two years or more with us, as you said of Sam.\n- Still open: `[name]`, who signs it.\n\nChange what you like there; nothing is sent.", calls: [
    bash(`ask confluence rest/api/search cql='type = page AND text ~ "parental leave"' | jq -r '.results[] | "\\(.content.id) \\(.title)"'; ask confluence api/v2/pages/6001 body-format=storage | jq -r .body.storage.value`),
    ["install_program", { program: "wordcraft" }],
    ["write", { path: "/workspace/letter.html", content: letter }],
    bash("cd /workspace && wordcraft-cli convert letter.html letter.docx; echo \"made $?\"", 300),
    ["open_program", { name: "wordcraft", file: "/workspace/letter.docx" }],
    results => ["look_at_window", { id: windowOf(results.at(-1)) ?? "0", program: "WordCraft" }]] },
  { says: "the PDF", answer: "The PDF is open too: one page, as it will arrive.", calls: [
    bash("cd /workspace && wordcraft-cli convert letter.docx letter.pdf; echo \"made $?\"; head -n 1 letter.pdf", 300),
    ["open_program", { name: "evince", file: "/workspace/letter.pdf" }],
    results => ["look_at_window", { id: windowOf(results.at(-1)) ?? "0", program: "Evince" }]] },
];
