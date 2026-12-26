// Links out of the page. A program asks for one and the page offers it in a note of its own, which
// only the user's click opens, in a new tab: nothing here opens a tab itself. The embedding lists
// links by name (boot()'s `links`: { NAME: { href, text } }), and with `openLinks: true` also lets a
// program give an address. No Wasm import: the module owns a reserved origin of the HTTP broker
// (host/http/local-services.mjs), as build@0 does.
//   GET https://href.dolly.invalid/      the names and their texts, "NAME\tTEXT\n" each
//   GET https://href.dolly.invalid/NAME  offers that link (204), or 404
//   POST https://href.dolly.invalid/     offers the address in the body (204), or 403
// A name is matched whole against the list's keys. An address is the guest's: outsideAddress admits
// it, and the note shows the site's name and the whole of it as the browser reads it.
const ORIGIN = "https://href.dolly.invalid";
const MAX_LINKS = 32, NAME = /^[a-z0-9-]{1,32}$/, MAX_TEXT = 80, MAX_ADDRESS = 2048;
const LIMITS = Object.freeze({ maxRequestBytes: MAX_ADDRESS, maxResponseBytes: 8 * 1024, timeoutMilliseconds: 10_000,
  credentialHeaders: new Set() });
// A note that has just come, or changed its link, takes no click yet: it was meant for what stood there before.
const SETTLE_MILLISECONDS = 500;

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

// The guest's address as the browser reads it, or null: a web address elsewhere, without a name or
// password in it. The page's own origin is the list's to name, and this computer's own names mean
// Dolly to a program and the user's machine to the browser.
function outsideAddress(bytes) {
  try {
    const url = new URL(new TextDecoder("utf-8", { fatal: true }).decode(bytes));
    const own = url.origin === new URL(document.baseURI).origin || /^(localhost|.*\.localhost|127\..*|0\.0\.0\.0|\[::(1|ffff:7f.*)?\])\.?$/.test(url.hostname);
    return ["http:", "https:"].includes(url.protocol) && !url.username && !url.password && !own &&
      url.href.length <= MAX_ADDRESS ? url : null;
  } catch {
    return null;
  }
}

export function browser({ links, openLinks = false, keyboard, indicators, get }) {
  const table = listed(links);
  const note = indicators.corner("bottom-right").appendChild(document.createElement("p"));
  note.id = "href-offer";
  note.className = "page-indicator";
  note.hidden = true;
  Object.assign(note.style, { borderColor: "var(--dolly-ui-accent)", overflowWrap: "anywhere", maxHeight: "40vh", overflowY: "auto" });
  let settled = 0;
  function dismiss() {
    if (note.hidden) return;
    note.hidden = true;
    note.replaceChildren();
    indicators.hold("href", false);
    keyboard?.focus({ preventScroll: true });
  }
  // One offer at a time: the page's text and the URL it opens, and a way to decline. The focus goes to
  // the link where the page listed it, else to the way out: an Enter typed meanwhile opens no guest's address.
  function offer({ href, text }, listed) {
    const anchor = Object.assign(document.createElement("a"), { target: "_blank", rel: "noopener noreferrer", textContent: `${text} ↗` });
    // The one sink: a URL of the embedding's list, or one outsideAddress admitted.
    anchor.href = href;
    settled = performance.now() + (listed ? 0 : SETTLE_MILLISECONDS);
    const where = Object.assign(document.createElement("span"), { textContent: ` ${href} ` });
    const decline = Object.assign(document.createElement("button"), { type: "button", textContent: "Dismiss" });
    // The browser opens the tab on the click itself; the note goes after it.
    for (const type of ["click", "auxclick"]) anchor.addEventListener(type, event => {
      if (performance.now() < settled) event.preventDefault(); else setTimeout(dismiss);
    });
    decline.addEventListener("click", dismiss);
    note.replaceChildren(anchor, where, decline);
    note.hidden = false;
    indicators.hold("href", true);
    (listed ? anchor : decline).focus({ preventScroll: true });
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
    authorize: (url, method, bytes) => (method === "GET" && bytes === 0 &&
      (url.pathname === "/" || NAME.test(url.pathname.slice(1)))) ||
      (method === "POST" && bytes > 0 && url.pathname === "/") ? LIMITS : undefined,
    // The broker's call for a request it admitted.
    fetch: async (url, { method, body }) => {
      if (method === "POST") {
        const address = openLinks === true ? outsideAddress(body) : null;
        if (!address) return answer(url, 403);
        offer({ href: address.href, text: `Open ${address.host} in a new tab` }, false);
        return answer(url, 204);
      }
      if (url.pathname === "/") return answer(url, 200, [...table].map(([name, { text }]) => `${name}\t${text}\n`).join(""));
      const link = table.get(url.pathname.slice(1));
      if (!link) return answer(url, 404);
      offer(link, true);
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
