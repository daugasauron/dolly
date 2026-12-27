// The finance example's conversation, the model's side of it scripted: a bank list and a ledger, the files of
// public/workspace, are reconciled and the workbook opened beside the conversation. What reconcile.py prints
// and what GridCraft shows is their own.
const bash = (command, timeout = 120) => ["bash", { command, timeout }];
// What open_program answers: the window's id, whether it is GridCraft's or, without WebGPU, a copy to read.
export const windowOf = result => /window (\d+)/.exec(result)?.[1];

export const story = [
  { says: "Reconcile the bank statement", answer: "Five of the nine payments match. The rest, in the workbook beside us:\n\n" +
      "- **Two for you to decide**: two payments of 430.00 fit the same two invoices, INV-20425 and INV-20426.\n" +
      "- **Fjord Lines, INV-20440**: the bank has 2,080.00, the ledger 2,800.00.\n" +
      "- **Not in the ledger**: a card fee of 45.00. **Not at the bank**: INV-20447, 310.00.\n\n" +
      "I changed neither file.", calls: [
    bash("cd /workspace && head -n 3 bank.csv ledger.csv && cat ~/.pi/agent/skills/reconcile/SKILL.md | sed -n 6,8p"),
    bash("cd /workspace && python3 ~/.pi/agent/skills/reconcile/reconcile.py bank.csv ledger.csv result.xlsx --days 3", 300),
    ["open_program", { name: "gridcraft", file: "/workspace/result.xlsx" }],
    results => ["look_at_window", { id: windowOf(results.at(-1)) ?? "0", program: "GridCraft" }]] },
];
