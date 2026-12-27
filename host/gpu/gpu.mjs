import { createGpuBridge } from "./bridge.mjs";
import { DOLLY_ERRNO as E } from "./abi.mjs";
export { DOLLY_GPU_ABI_DIGEST as digest } from "./abi.mjs";

// The page names the adapter gpu@0 programs get before any of them runs. That
// there is none it says once a program opens the GPU (worker.mjs getDevice), or
// at a switch after boot, which asked for it: an image whose programs draw
// without one starts without a warning. The module is admitted either way:
// without a device it grants nothing, and OPEN fails with ENODEV, so a program
// can fall back. That switch passes `signal`, aborted once the registry stops
// waiting: late, it shows nothing, since nena says why. At boot nothing waits
// for the adapter, which the browser's GPU process answers for once it is up.
export async function check({ signal: abandoned, ...page }) {
  const named = nameAdapter(page, abandoned);
  return abandoned ? named : null;
}
async function nameAdapter(page, abandoned) {
  let adapter, reason = null;
  if (!globalThis.navigator?.gpu) reason = "WebGPU is unavailable in this browser";
  else try {
    adapter = await navigator.gpu.requestAdapter({ powerPreference: "high-performance" });
    if (!adapter) reason = "the browser did not provide a GPU adapter";
  } catch (error) { reason = `GPU adapter initialization failed: ${error.message}`; }
  const { vendor, architecture, description, isFallbackAdapter } = adapter?.info ?? {};
  if (abandoned ? abandoned.aborted : reason) return null;
  indicate(page, { vendor, architecture, description, isFallbackAdapter, f16: adapter?.features.has("shader-f16") }, reason, !abandoned);
  if (reason) page.showStatus?.(`No WebGPU adapter (${reason}): programs that need the GPU cannot open it`);
  return null;
}

// The page's indicator says who draws, in the top right corner, away from a finger's buttons: for a card one word,
// three seconds from the page's start and from each program's opening it; for a software adapter, or none, a sentence
// that stays as long as any indicator, or until the person presses anywhere. Ctrl+Shift+F shows it again with its link
// and the adapter's name. Trusted page DOM over the display: a guest frame cannot draw, cover, delay or remove it, and
// a press on it is the program's below, but for the link once it is asked for.
function indicate(page, info, unavailable, atBoot = false) {
  const { mount, indicators, site } = page;
  let element = document.querySelector("#gpu-status");
  if (!element) {
    // In Dolly's element; a display-less embedding has none, and the indicator shows nowhere.
    element = (mount ? indicators.corner("top-right") : document.createElement("div")).appendChild(document.createElement("div"));
    element.id = "gpu-status";
    element.className = "page-indicator";
    element.setAttribute("role", "status");
    mount?.addEventListener("pointerdown", function putAway() {
      if (!element.isConnected) mount.removeEventListener("pointerdown", putAway, { capture: true });
      else if (element.dataset.gpu !== "hardware" && element.checkVisibility()) element.dataset.putAway = "";
    }, { capture: true, passive: true });
  }
  const adapter = unavailable ? undefined
    : [info.vendor, info.architecture, info.description].filter(Boolean).join(" ") || "unnamed WebGPU adapter";
  // SwiftShader and llvmpipe are software adapters even where a browser does not flag them.
  const state = unavailable ? "unavailable" : info.isFallbackAdapter || /swiftshader|llvmpipe/i.test(adapter) ? "software" : "hardware";
  const changed = element.dataset.gpu !== state;
  if (changed) delete element.dataset.putAway;
  element.dataset.gpu = state;
  element.style.borderColor = `var(--dolly-ui-${{ unavailable: "alert", software: "accent", hardware: "quiet" }[state]})`;
  element.replaceChildren({ unavailable: `No GPU: ${unavailable}`, hardware: "GPU",
    software: "This browser draws without your graphics card: expect it to be slow" }[state]);
  if (adapter) element.append(Object.assign(document.createElement("span"), { className: "indicator-details",
    textContent: ` · ${adapter} · ${info.f16 ? "" : "no "}shader-f16` }));
  // The site's docs say how to enable WebGPU; another embedding has none.
  if (unavailable && site) {
    if (matchMedia("(any-pointer: fine)").matches) element.append(" · Ctrl+Shift+F: how to enable WebGPU");
    const steps = element.appendChild(Object.assign(document.createElement("span"), { className: "indicator-details", textContent: " · " }));
    steps.append(Object.assign(document.createElement("a"), { textContent: "How to enable WebGPU ↗",
      href: new URL("docs/gpu.md#enabling-webgpu", site).href, target: "_blank", rel: "noopener" }));
  }
  // The page shows its indicators once it is ready: at boot the word waits for that.
  if (state === "hardware" ? !atBoot : changed || state === "unavailable") indicators.show(state === "hardware");
  if (!atBoot) for (const brief of element.getAnimations()) brief.currentTime = 0;
  return { adapter, isFallbackAdapter: info?.isFallbackAdapter };
}

export function browser(page) {
  const { mount, send } = page;
  let box, canvas, surface, fitted, provider, displayed = false, inView = false, sized = false;
  // Whether the canvas is displayed, for the GPU Worker, which presents no frame while it is not
  // (worker.mjs display): some of it in view and of some size, as an IntersectionObserver and a
  // ResizeObserver report it (not display:none, scrolled away, clipped to nothing, fitted to a box
  // of none), and seen, as checkVisibility reads it at each frame the Worker reports (not
  // visibility:hidden or opacity:0, which no observer reports).
  const update = () => {
    const now = inView && sized && canvas.checkVisibility({ visibilityProperty: true, opacityProperty: true });
    if (now === displayed) return;
    displayed = now;
    provider?.postMessage({ type: "displayed", displayed });
  };
  if (mount) {
    // Over the terminal, in the frame's cell of Dolly's element (page/browser.mjs): beside a smaller
    // surface, its letterbox is the terminal's background, as display@0's is, and the page's view
    // of the frame (input@0's zoom) is the display's.
    box = mount.appendChild(document.createElement("div"));
    box.hidden = true;
    box.style.cssText = "position:relative;grid-area:1/1;overflow:hidden;pointer-events:none;background:var(--dolly-ui-background);" +
      "transform:var(--dolly-frame-view,none);transform-origin:0 0";
    canvas = box.appendChild(document.createElement("canvas"));
    canvas.id = "gpu-display";
    canvas.style.position = "absolute";
    surface = canvas.transferControlToOffscreen();
    new ResizeObserver(() => { fitted = null; fit(); }).observe(box);
    // A busy page hears of several changes at once, the newest last.
    new IntersectionObserver(changes => {
      const { width, height } = changes.at(-1).intersectionRect;
      inView = width > 0 && height > 0;
      update();
    }, { threshold: [0, Number.MIN_VALUE] }).observe(canvas);
    new ResizeObserver(changes => {
      const { width, height } = changes.at(-1).contentRect;
      sized = width > 0 && height > 0;
      update();
    }).observe(canvas);
  }
  let status = {};
  // The frame fills the box at its own shape, centred. The canvas may be wider than the frame
  // (worker.mjs): its other columns are clipped.
  function fit() {
    const { width, height, canvasWidth } = status, bounds = { width: box.clientWidth, height: box.clientHeight };
    if (!status.active || fitted === `${width} ${height} ${canvasWidth}`) return;
    fitted = `${width} ${height} ${canvasWidth}`;
    const scale = Math.min(bounds.width / width, bounds.height / height);
    Object.assign(canvas.style, { left: `${(bounds.width - width * scale) / 2}px`, top: `${(bounds.height - height * scale) / 2}px`,
      width: `${canvasWidth * scale}px`, height: `${height * scale}px`, clipPath: `inset(0 ${(canvasWidth - width) * scale}px 0 0)` });
  }
  return {
    configuration: { shown: Boolean(surface) },
    page: { get gpu() { return status; } },
    get surfaceSize() { return status.active ? { width: status.width, height: status.height } : undefined; },
    messages: {
      // The GPU Worker (worker.mjs), made here from its own file as the runtime Worker's others are
      // (host/runtime/runtime.mjs pageWorkers), once the runtime Worker starts the module: loaded,
      // it takes the port that Worker sent and the canvas; one that failed says so on the port, or later by message.
      "gpu-start"({ port }) {
        provider?.terminate();
        provider = new Worker(new URL("./worker.mjs", import.meta.url), { type: "module", name: "dolly-gpu" });
        provider.onmessage = () => {
          provider.postMessage({ port, canvas: surface }, surface ? [port, surface] : [port]);
          provider.postMessage({ type: "displayed", displayed });
          port = null;
        };
        provider.onerror = event => {
          event.preventDefault();
          const message = event.message || "GPU provider worker failed";
          if (port) port.postMessage({ type: "failed", message }); else send({ type: "gpu-failed", message });
        };
      },
      // The provider reports at each program's opening the adapter it gets, or why it has none.
      "gpu-status"({ info, unavailable, ...message }) {
        if (info || unavailable) Object.assign(message, indicate(page, info, unavailable));
        status = { ...status, ...message };
        if (canvas) update();
        if (message.active) delete status.error;
        if (box && message.active !== undefined) {
          box.hidden = !message.active;
          fit();
        }
        if (message.error) console.warn("Dolly GPU:", message.error);
      },
    },
    dispose() { provider?.terminate(); box?.remove(); },
    // Disabled while the page goes on: a session without gpu@0 shows no adapter.
    disabled() {
      document.querySelector("#gpu-status")?.remove();
      page.indicators.hold("gpu", false);
    },
  };
}

export function worker({ send, configuration, get }) {
  let bridge, animation = 0, status = {};
  // This Worker's animation frames, counted while a program draws: the GPU Worker retires a
  // presented frame at one of them, so a surface goes at the display's rate. The page's would
  // make Chrome hold its pointer and wheel events for a frame; Chrome gave the GPU Worker none
  // when this one made it.
  const shown = configuration.shown && new Int32Array(new SharedArrayBuffer(4));
  const count = () => { Atomics.add(shown, 0, 1); Atomics.notify(shown, 0); animation = requestAnimationFrame(count); };
  const counting = active => {
    if (shown && active && !animation) animation = requestAnimationFrame(count);
    if (shown && active === false) { cancelAnimationFrame(animation); animation = 0; }
  };
  return {
    get surfaceSize() { return status.active ? { width: status.width, height: status.height } : undefined; },
    bindings: { "env.dolly_gpu_dispatch": (address, bytes) => {
      if (!bridge) return -E.ENOSYS;
      return bridge.dispatch({ address, bytes });
    } },
    messages: { "gpu-failed": ({ message }) => bridge?.stop(message) },
    // The page makes the GPU Worker (browser above) and hands it the other end of the port.
    async start({ kernel, memory }) {
      const { port1, port2 } = new MessageChannel();
      send({ type: "gpu-start", port: port2 }, [port2]);
      bridge = await createGpuBridge(memory, Number(kernel.dolly_gpu_mailbox_address()), port1, shown?.buffer,
        () => get("runtime").serviceDeferred(), message => {
          status = { ...status, ...message };
          counting(message.active);
          send({ ...message, type: "gpu-status" });
        });
    },
    dispose() { counting(false); bridge?.dispose(); bridge = null; },
  };
}
