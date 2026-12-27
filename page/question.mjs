import { answersOnlyWhenStill } from "./look.mjs";

// A module's question to the page's user, in a row of its own under the page's bar: a program's frame never
// covers it, and a tap already on its way when it came answers nothing. answered(allowed) is called inside the
// user's click, where a browser shows a prompt of its own. The module withdraws the question when its program no
// longer asks, keeps the answer for the page's life, and claims the keys that go to it (`holds`).
export function question({ mount, keyboard }, module, text, answered) {
  const row = mount.appendChild(document.createElement("div"));
  let focused = keyboard;  // What had the focus before one of its buttons.
  row.id = `${module}-question`;
  row.setAttribute("role", "alertdialog");
  row.className = "dolly-ui";
  row.style.cssText = "grid-area:3/1;display:flex;flex-wrap:wrap;align-items:center;gap:0.6rem;padding:0.4rem 0.6rem;" +
    "border-top:1px solid var(--dolly-ui-accent)";
  row.addEventListener("focusin", event => {
    if (event.relatedTarget && !row.contains(event.relatedTarget)) focused = event.relatedTarget;
  });
  function withdraw() {
    if (row.contains(document.activeElement)) focused.focus({ preventScroll: true });
    row.remove();
  }
  row.append(text);
  for (const [label, allowed] of [["Allow", true], ["No", false]]) {
    const button = Object.assign(document.createElement("button"), { type: "button", textContent: label, className: allowed ? "primary" : "" });
    button.addEventListener("pointerdown", event => event.preventDefault());  // A finger leaves the focus where it is.
    button.addEventListener("click", () => {
      withdraw();
      answered(allowed);
    });
    row.append(button);
  }
  answersOnlyWhenStill(row);
  return { withdraw, holds: event => row.contains(event.target) };
}
