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
  indicate(page, { vendor, architecture, description, isFallbackAdapter, f16: adapter?.features.has("shader-f16") }, reason);
  if (reason) page.showStatus?.(`No WebGPU adapter (${reason}): programs that need the GPU cannot open it`);
  return null;
}

// A new adapter state shows the indicators again, and so does each program that finds no adapter.
function announce({ indicators }, element, state, borderColor) {
  if (element.dataset.gpu !== state || state === "unavailable") indicators.show();
  element.dataset.gpu = state;
  element.style.borderColor = borderColor;
}

// The page's indicator names the adapter, or says why there is none, in the
// bottom right corner. Trusted page DOM over the display: guest frames cannot
// draw, cover or remove it, and only its link takes clicks.
function indicate(page, info, unavailable) {
  let element = document.querySelector("#gpu-status");
  if (!element) {
    // In Dolly's element; a display-less embedding has none, and the indicator shows nowhere.
    element = (page.mount ? page.indicators.corner("bottom-right") : document.createElement("div"))
      .appendChild(document.createElement("div"));
    element.id = "gpu-status";
    element.className = "page-indicator";
    element.setAttribute("role", "status");
  }
  if (unavailable) {
    element.replaceChildren(`No GPU: ${unavailable}`);
    // The site's docs say how to enable WebGPU; another embedding has none. The link comes first, away from
    // the corner, where a program has its buttons: clicks go through the text.
    if (page.site) {
      element.prepend(Object.assign(document.createElement("a"), { textContent: "How to enable WebGPU ↗",
        href: new URL("docs/gpu.md#enabling-webgpu", page.site).href, target: "_blank", rel: "noopener" }), " · ");
    }
    announce(page, element, "unavailable", "var(--dolly-ui-alert)");
    return {};
  }
  const adapter = [info.vendor, info.architecture, info.description].filter(Boolean).join(" ") || "unnamed WebGPU adapter";
  // SwiftShader and llvmpipe are software adapters even where a browser does not flag them.
  const software = info.isFallbackAdapter || /swiftshader|llvmpipe/i.test(adapter);
  element.textContent = `${software ? "Software adapter, not a GPU" : "GPU"}: ${adapter} · ${info.f16 ? "" : "no "}shader-f16`;
  announce(page, element, software ? "software" : "hardware", software ? "var(--dolly-ui-accent)" : "var(--dolly-ui-quiet)");
  return { adapter, isFallbackAdapter: info.isFallbackAdapter };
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
    new IntersectionObserver(([{ intersectionRect }]) => { inView = intersectionRect.width > 0 && intersectionRect.height > 0; update(); },
      { threshold: [0, Number.MIN_VALUE] }).observe(canvas);
    new ResizeObserver(([{ contentRect }]) => { sized = contentRect.width > 0 && contentRect.height > 0; update(); }).observe(canvas);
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
      // The provider reports the adapter of each device it creates, or why it has none.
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
