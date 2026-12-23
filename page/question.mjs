// A module's question to the page's user, in a row of its own under the page's bar: a program's frame never
// covers it, and a tap already on its way when it came answers nothing. answered(allowed) is called inside the
// user's click, where a browser shows a prompt of its own. The module removes the row it is given when its program
// no longer asks, keeps the answer, and claims the keys that go to it.
export function question({ mount, keyboard }, module, text, answered) {
  const row = mount.appendChild(document.createElement("div")), came = performance.now();
  row.id = `${module}-question`;
  row.setAttribute("role", "alertdialog");
  row.style.cssText = "grid-area:3/1;display:flex;flex-wrap:wrap;align-items:center;gap:0.4rem;padding:0.4rem;font-size:15px;" +
    "color:var(--dolly-ui-color);background:var(--dolly-ui-background);border-top:1px solid var(--dolly-ui-accent)";
  row.append(text);
  for (const [label, allowed] of [["Allow", true], ["No", false]]) {
    const button = Object.assign(document.createElement("button"), { type: "button", textContent: label });
    button.style.cssText = "padding:0.2rem 0.9rem;color:inherit;font:inherit;background:var(--dolly-ui-raised);border:1px solid var(--dolly-ui-accent)";
    button.addEventListener("pointerdown", event => event.preventDefault());  // A finger leaves the focus where it is.
    button.addEventListener("click", () => {
      if (performance.now() - came < 500) return;
      if (row.contains(document.activeElement)) keyboard.focus({ preventScroll: true });
      row.remove();
      answered(allowed);
    });
    row.append(button);
  }
  return row;
}
