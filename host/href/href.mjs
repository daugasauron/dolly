// Links out of the page, by name. The embedding lists them (boot()'s `links`: { NAME: { href, text } });
// a program names one, and the page offers it: its own text and URL in a note, which only the
// user's click opens, in a new tab. No Wasm import: the module owns a reserved origin of the HTTP
// broker (host/http/local-services.mjs), as build@0 does.
//   GET https://href.dolly.invalid/      the names and their texts, "NAME\tTEXT\n" each
//   GET https://href.dolly.invalid/NAME  offers that link (204), or 404
// The name is matched whole against the list's keys. No byte of the guest reaches the URL or the
// note's text, and nothing here opens a tab itself.
const ORIGIN = "https://href.dolly.invalid";
const MAX_LINKS = 32, NAME = /^[a-z0-9-]{1,32}$/, MAX_TEXT = 80;
const LIMITS = Object.freeze({ maxRequestBytes: 0, maxResponseBytes: 8 * 1024, timeoutMilliseconds: 10_000,
  credentialHeaders: new Set() });

// The embedding's list, checked: each link's URL (http or https, resolved against the page) and text.
function listed(links) {
  const entries = Object.entries(links ?? {});
  if (entries.length > MAX_LINKS) throw new Error(`a page lists at most ${MAX_LINKS} links`);
  return new Map(entries.map(([name, link]) => {
    const url = new URL(link?.href, document.baseURI);
    if (!NAME.test(name) || !["http:", "https:"].includes(url.protocol) || typeof link.text !== "string" ||
        !link.text || link.text.length > MAX_TEXT || /[\t\n\r]/.test(link.text)) throw new Error(`invalid link ${name}`);
    return [name, { href: url.href, text: link.text }];
  }));
}

export const check = ({ links }) => Object.keys(links ?? {}).length ? undefined : "this page lists no links";

export function browser({ links, keyboard, indicators, get }) {
  const table = listed(links);
  const note = indicators.corner("bottom-right").appendChild(document.createElement("p"));
  note.id = "href-offer";
  note.className = "page-indicator";
  note.hidden = true;
  note.style.borderColor = "var(--dolly-ui-accent)";
  function dismiss() {
    if (note.hidden) return;
    note.hidden = true;
    note.replaceChildren();
    indicators.hold("href", false);
    keyboard?.focus({ preventScroll: true });
  }
  // One offer at a time: the page's text and the URL it opens, and a way to decline.
  function offer({ href, text }) {
    const anchor = Object.assign(document.createElement("a"), { target: "_blank", rel: "noopener noreferrer", textContent: `${text} ↗` });
    // The one sink: a URL of the embedding's list.
    anchor.href = href;
    const where = Object.assign(document.createElement("span"), { textContent: ` ${href} ` });
    const decline = Object.assign(document.createElement("button"), { type: "button", textContent: "Dismiss" });
    // The browser opens the tab on the click itself; the note goes after it.
    anchor.addEventListener("click", () => setTimeout(dismiss));
    decline.addEventListener("click", dismiss);
    note.replaceChildren(anchor, where, decline);
    note.hidden = false;
    indicators.hold("href", true);
    anchor.focus({ preventScroll: true });
  }
  // While the note has the focus, Enter and Space are the link's or the button's; any other key declines.
  note.addEventListener("keydown", event => {
    event.stopPropagation();
    if (!["Enter", " ", "Tab", "Shift"].includes(event.key)) { event.preventDefault(); dismiss(); }
  });
  for (const type of ["keyup", "pointerdown", "click"]) note.addEventListener(type, event => event.stopPropagation());
  const answer = (url, status, body = null) => Object.defineProperty(new Response(body, { status,
    headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" } }), "url", { value: url.href });
  const service = {
    origin: ORIGIN,
    authorize: (url, method, bytes) => method === "GET" && bytes === 0 &&
      (url.pathname === "/" || NAME.test(url.pathname.slice(1))) ? LIMITS : undefined,
    // The broker's call for a request it admitted.
    fetch: async url => {
      if (url.pathname === "/") return answer(url, 200, [...table].map(([name, { text }]) => `${name}\t${text}\n`).join(""));
      const link = table.get(url.pathname.slice(1));
      if (!link) return answer(url, 404);
      offer(link);
      return answer(url, 204);
    },
  };
  return {
    entryStarted() { get("http").services.links = service; },
    claimsKey: event => note.contains(event.target),
    dispose() {
      const http = get("http");
      if (http?.services.links === service) delete http.services.links;
      note.remove();
      indicators.hold("href", false);
    },
    page: { get hrefOffer() { return note.hidden ? null : note.querySelector("a").href; } },
  };
}
