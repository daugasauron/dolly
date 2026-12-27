// What the page itself asks and says looks the same everywhere, whichever module or page of the site shows it:
// one sheet for whatever is marked .dolly-ui, in Dolly's colours or the embedding's (docs/embedding.md).

// Dolly's three colours, the terminal's bright black for lines, and mixes of them. The words on a button or in
// a field are always the text's colour or, on the accent, the background's.
const rules = `
  .dolly-terminal, .dolly-ui {
    --dolly-ui-background: var(--dolly-background, #262626); --dolly-ui-color: var(--dolly-color, #e8e3d7);
    --dolly-ui-accent: var(--dolly-accent, #f2d45c); --dolly-ui-quiet: var(--dolly-display-palette-8, #77736c);
    --dolly-ui-raised: color-mix(in srgb, var(--dolly-ui-color) 7%, var(--dolly-ui-background));
    --dolly-ui-sunken: color-mix(in srgb, var(--dolly-ui-background) 82%, black);
    --dolly-ui-alert: color-mix(in srgb, #e94a30 60%, var(--dolly-ui-color)); }
  .dolly-ui { box-sizing: border-box; color: var(--dolly-ui-color); background: var(--dolly-ui-background); accent-color: var(--dolly-ui-accent);
    font: 600 15px/1.5 var(--dolly-html-font, "Dolly IosevkaTerm SemiBold", Iosevka, ui-monospace, monospace); }
  .dolly-ui [hidden] { display: none !important; }
  .dolly-ui ::selection { color: var(--dolly-ui-background); background: var(--dolly-ui-accent); }
  .dolly-ui a { color: var(--dolly-ui-accent); text-underline-offset: 0.2em; }
  .dolly-ui input { width: 100%; }
  .dolly-ui :is(button, input) { box-sizing: border-box; min-height: 36px; margin: 0; border-radius: 0; font: inherit; }
  .dolly-ui button { padding: 0.25rem 0.9rem; color: var(--dolly-ui-color); background: var(--dolly-ui-raised);
    border: 1px solid var(--dolly-ui-quiet); border-radius: 0; font: inherit; cursor: pointer; }
  .dolly-ui ::file-selector-button { min-height: 34px; margin-right: 0.8rem; padding: 0.25rem 0.9rem; color: var(--dolly-ui-color); background: var(--dolly-ui-raised);
    border: 1px solid var(--dolly-ui-quiet); border-radius: 0; font: inherit; cursor: pointer; }
  .dolly-ui button.primary { color: var(--dolly-ui-background); background: var(--dolly-ui-accent); border-color: var(--dolly-ui-accent); }
  .dolly-ui :is(button, input):hover { border-color: var(--dolly-ui-accent); }
  .dolly-ui :is(button, a, input, summary):focus-visible, .dolly-ui button:focus { outline: 2px solid var(--dolly-ui-accent); outline-offset: 2px; }
  .dolly-ui :is(button, input):disabled { opacity: 0.55; cursor: default; }
  .dolly-ui input[maxlength] { padding: 0.3rem 0.6rem; color: var(--dolly-ui-color); background: var(--dolly-ui-sunken);
    border: 1px solid var(--dolly-ui-quiet); caret-color: var(--dolly-ui-accent); }
  .dolly-ui progress { display: block; width: 100%; height: 8px; border: 0; appearance: none; background: var(--dolly-ui-sunken); }
  .dolly-ui progress::-webkit-progress-bar { background: var(--dolly-ui-sunken); }
  .dolly-ui progress::-webkit-progress-value { background: var(--dolly-ui-accent); }
  .dolly-ui progress::-moz-progress-bar { background: var(--dolly-ui-accent); }
  .dolly-ui progress:indeterminate { background: linear-gradient(90deg, transparent 0 33%, var(--dolly-ui-accent) 33% 66%, transparent 66%) 0 / 300% 100% var(--dolly-ui-sunken);
    animation: dolly-ui-busy 1.6s linear infinite; }
  .dolly-ui progress:indeterminate::-webkit-progress-bar { background: transparent; }
  .dolly-ui progress:indeterminate::-moz-progress-bar { background: transparent; }
  @keyframes dolly-ui-busy { from { background-position: 100% 0; } to { background-position: 0 0; } }
  @media (prefers-reduced-motion: reduce) { .dolly-ui progress:indeterminate { animation-duration: 8s; } }

  dialog.dolly-ui { width: min(30rem, calc(100vw - 2rem)); max-height: calc(100dvh - 2rem); padding: 0; overflow: auto; border: 1px solid var(--dolly-ui-accent); }
  dialog.dolly-ui:focus { outline: 0; }
  dialog.dolly-ui::backdrop { background: rgb(0 0 0 / 0.6); }
  dialog.dolly-ui h2 { margin: 0; padding: 0.5rem 1rem; color: var(--dolly-ui-accent); background: var(--dolly-ui-raised);
    border-bottom: 1px solid var(--dolly-ui-quiet); font: inherit; overflow-wrap: anywhere; }
  dialog.dolly-ui form { margin: 0; }
  dialog.dolly-ui form > div { display: grid; gap: 0.7rem; padding: 0.9rem 1rem 1rem; }
  dialog.dolly-ui p { margin: 0; overflow-wrap: anywhere; }
  dialog.dolly-ui label { display: grid; gap: 0.3rem; }
  dialog.dolly-ui [data-state="failed"] { color: var(--dolly-ui-alert); }
  dialog.dolly-ui [data-state="saved"] { color: var(--dolly-ui-accent); }
  dialog.dolly-ui nav { display: flex; flex-wrap: wrap; gap: 0.6rem; align-items: center; justify-content: flex-end; }
  dialog.dolly-ui nav a { margin-right: auto; }
  /* Under a finger, and in what a phone's keyboard leaves of the screen: at its top, scrolled where it is higher.
     A field of 16 pixels is not zoomed to by an iPhone. */
  @media not (any-hover: hover) {
    .dolly-ui :is(button, input) { min-height: 44px; font-size: 16px; }
    .dolly-ui ::file-selector-button { min-height: 42px; }
    dialog.dolly-ui { margin-top: 0.5rem; max-height: calc(100dvh - 1rem); }
    dialog.dolly-ui nav a { line-height: 44px; }
  }
`;

// Adopted once, which a page's style-src without 'unsafe-inline' allows. Made here, for the Worker loads this file
// too, with the modules that ask, and has no style sheets.
let look;
export function adoptLook() {
  if (look) return;
  look = new CSSStyleSheet();
  look.replaceSync(rules);
  document.adoptedStyleSheets = [look, ...document.adoptedStyleSheets];
}

const element = (tag, properties = {}, ...children) => {
  const node = Object.assign(document.createElement(tag), properties);
  node.append(...children);
  return node;
};

// The page's question, in place of the browser's own confirm() and prompt(): resolves to true, or with `value` to
// the text of its one field, and to null once it is closed with Cancel or Escape. The focus starts in the field, or
// on Cancel, so that a key meant for the program replaces nothing; it goes back where it was.
export function ask({ mount = document.body, title, text, yes, label, value }) {
  adoptLook();
  return new Promise(resolve => {
    const field = value === undefined ? null : element("input", { value, maxLength: 64, autocomplete: "off", spellcheck: false });
    const cancel = element("button", { type: "button", textContent: "Cancel" });
    const form = element("form", { method: "dialog" }, element("h2", { id: "dolly-ask-title", textContent: title }),
      element("div", {}, element("p", { textContent: text }), ...field ? [element("label", {}, label, field)] : [],
        element("nav", {}, cancel, element("button", { className: "primary", textContent: yes }))));
    const dialog = element("dialog", { className: "dolly-ui dolly-ask", ariaLabel: title }, form);
    let answer = null;
    form.addEventListener("submit", () => { answer = field ? field.value : true; });
    cancel.addEventListener("click", () => dialog.close());
    dialog.addEventListener("close", () => { dialog.remove(); resolve(answer); }, { once: true });
    mount.append(dialog);
    if (document.pointerLockElement) document.exitPointerLock();
    dialog.showModal();
    if (field) field.select(); else cancel.focus();
  });
}

// While the page asks, every key is the question's.
export const asking = () => document.querySelector("dialog.dolly-ask[open]") !== null;

// For what a program makes the page show: the program sees every key and tap, so it chooses the moment, and one
// meant for it would answer. A control in ELEMENT answers only to a press, by key, mouse or finger, that began after
// half a second on the screen without another press; a held key's repeat is another. Escape is not held back.
export function answersOnlyWhenStill(element) {
  let still = Infinity, answers;
  // The second frame begins once the first, with ELEMENT in it, was drawn.
  requestAnimationFrame(() => requestAnimationFrame(() => { still = performance.now(); }));
  const deliberate = event => !event.repeat && event.timeStamp - still >= 500;
  const again = () => { if (still < Infinity) still = performance.now(); };
  function pressed(event) {
    if (["Escape", "Shift"].includes(event.key)) return;
    answers = deliberate(event);
    again();
    // The focus does not wander to a control while someone types on.
    if (event.key === "Tab" && !answers) event.preventDefault();
  }
  element.addEventListener("keydown", pressed, true);
  element.addEventListener("pointerdown", pressed, true);
  element.addEventListener("keyup", () => {
    // The release of a key that went down before ELEMENT came.
    if (answers === undefined) again();
    // A click by this key comes before the next task; one after it is no press of a key's.
    setTimeout(() => { answers = undefined; });
  }, true);
  element.addEventListener("click", event => {
    // A screen reader's press is a click alone, without a key or a pointer: detail 0.
    const taken = answers ?? (event.detail === 0 && deliberate(event));
    answers = undefined;
    if (taken) return;
    event.preventDefault();
    event.stopPropagation();
  }, true);
}
