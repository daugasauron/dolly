// The front page as a program: the image `landing` in a frame over the page, whose own words, cards and links
// it shows (demos/landing). The page beneath is the same in HTML, for a browser that does not run it, for a
// visitor who asks (?plain), and until it has started where that takes long (index.html's style).
// The program names a link of this page (href@0) and the page opens it: a card in a window (windows.mjs), any other
// in a tab. Nothing else of the program reaches this page.
import { linkName } from "./front-links.mjs";

const root = document.documentElement;
function plain(frame) {
  frame?.remove();
  root.classList.remove("live");
  root.classList.add("plain");
}

if (new URLSearchParams(location.search).has("plain") || navigator.connection?.saveData) plain();
else if (!crossOriginIsolated); // windows.mjs loads the page again with it, or the HTML stays.
else {
  const links = Object.fromEntries([...document.querySelectorAll("main a[href], footer li a[href]")].map(link => [linkName(link.getAttribute("href")), {
    href: link.href, text: (link.querySelector("b") ?? link).textContent.trim(),
    open: () => link.dataset.window === undefined ? void window.open(link.href, "_blank", "noopener") : windows.openFrom(link, false, document.querySelector(".computer")),
  }]));
  const windowing = import("./windows.mjs");
  let windows;
  start();
  windows = await windowing;

  // On the graphics card, or on the processor alone (tina's own setting): where the card is one in software, or is lost
  // while the page is up, as by a driver that starts again, the computer starts once more without it.
  function start(processor = false) {
    const frame = Object.assign(document.createElement("iframe"), { className: "computer", title: "Dolly", src: `./landing/${location.hash}` });
    frame.dollyLinks = links;
    if (processor) frame.dollyFiles = { "/home/dolly/.config/tina/device": "cpu\n" };
    // Which graphics card it draws on is no part of the page, nor that there is none: it draws without one too.
    frame.addEventListener("load", () => {
      const quiet = new frame.contentWindow.CSSStyleSheet();
      quiet.replaceSync("#gpu-status { display: none !important; }");
      frame.contentDocument.adoptedStyleSheets.push(quiet);
    });
    document.body.append(frame);
    void watch(frame, processor);
  }
  async function watch(frame, processor) {
    for (let live = false; frame.isConnected; await new Promise(done => setTimeout(done, live ? 500 : 40))) {
      const page = frame.contentDocument, dolly = page && frame.contentWindow.__dolly, status = page?.documentElement?.dataset.dollyStatus;
      if (status === "failed") return plain(frame);
      if (status === "exited" || !processor && (page?.querySelector("#gpu-status")?.dataset.gpu === "software" || /device lost/.test(dolly?.gpu?.error))) {
        if (processor) return plain(frame);
        frame.remove();
        root.classList.remove("live");
        return start(true);
      }
      if (!dolly || !windows || live) continue;
      // Two pictures of the graphics card's (the manager's own first one is empty), or one on the display that shows something.
      if (!(dolly.gpu?.stats?.presents > 1)) {
        const image = dolly.transport.graphicsActive() && await dolly.frame().catch(() => null);
        if (!image || !windows.drawn(image)) continue;
      }
      // Someone who already reads or uses the page beneath keeps it.
      if (scrollY > 0 || document.querySelector(".dolly-window")) return plain(frame);
      live = true;
      root.classList.add("live");
      frame.focus();
    }
  }
}
