import * as A from "./abi.mjs";
import { terminalLibrary, terminalPackage } from "./terminal.mjs";
export { DOLLY_DISPLAY_ABI_DIGEST as digest } from "./abi.mjs";

const textDecoder = new TextDecoder("utf-8", { ignoreBOM: true });
// The cursor styles of dolly-display-0.wat: the page's own cursors, nothing a guest draws.
const cursorStyles = new Map([[A.DOLLY_DISPLAY_CURSOR_TEXT, "text"], [A.DOLLY_DISPLAY_CURSOR_DEFAULT, "default"],
  [A.DOLLY_DISPLAY_CURSOR_CROSSHAIR, "crosshair"], [A.DOLLY_DISPLAY_CURSOR_POINTER, "pointer"],
  [A.DOLLY_DISPLAY_CURSOR_HIDDEN, "none"], [A.DOLLY_DISPLAY_CURSOR_NS_RESIZE, "ns-resize"],
  [A.DOLLY_DISPLAY_CURSOR_EW_RESIZE, "ew-resize"], [A.DOLLY_DISPLAY_CURSOR_NWSE_RESIZE, "nwse-resize"],
  [A.DOLLY_DISPLAY_CURSOR_NESW_RESIZE, "nesw-resize"], [A.DOLLY_DISPLAY_CURSOR_MOVE, "move"],
  [A.DOLLY_DISPLAY_CURSOR_WAIT, "wait"], [A.DOLLY_DISPLAY_CURSOR_PROGRESS, "progress"],
  [A.DOLLY_DISPLAY_CURSOR_NOT_ALLOWED, "not-allowed"], [A.DOLLY_DISPLAY_CURSOR_HELP, "help"]]);
// The presenter keeps requesting animation frames this long after the last
// frame, so the next one is painted on the frame after it is published.
const lingerMilliseconds = 250;

// The terminal's colours are the page's: an embedding sets these on boot()'s
// element or above it (docs/embedding.md), and the canvas inherits them. The
// first three are the popups' too. Unset, they are Dolly's, and of the 16
// colours programs name, black is the background, yellow and bright yellow the
// accent, bright black #77736c and the rest the text's colour.
const shared = { background: "--dolly-background", color: "--dolly-color", accent: "--dolly-accent" };
const paletteProperties = Array.from({ length: 16 }, (_, index) => `--dolly-display-palette-${index}`);
const themeProperties = [...Object.values(shared), ...paletteProperties];
function readPalette(style, rgb) {
  const read = (name, fallback) => {
    const value = style.getPropertyValue(name).trim();
    return CSS.supports("color", value) ? value : fallback;
  };
  const background = read(shared.background, "#262626"), color = read(shared.color, "#e8e3d7"),
    accent = read(shared.accent, "#f2d45c");
  const unset = [background, color, color, accent, color, color, color, color,
    "#77736c", color, color, accent, color, color, color, color];
  return { background: rgb(background), foreground: rgb(color), cursor: rgb(accent),
    colors: paletteProperties.map((name, index) => rgb(read(name, unset[index]))) };
}

// The Worker's end of the display mailbox: it reads frames, the terminal's
// geometry and its selection, and writes the surface and the animation frame.
export class DisplayTransport {

  // The copy buffer's size is the contract's; a test may shrink it.
  constructor(buffer, address, copyAddress, { copyCapacity = A.DOLLY_DISPLAY_COPY_CAPACITY } = {}) {
    if (!(buffer instanceof SharedArrayBuffer)) {
      throw new Error("Dolly display transport requires shared Wasm memory");
    }
    const within = (start, length) => Number.isSafeInteger(start) && Number.isSafeInteger(length) &&
      start > 0 && length > 0 && start <= buffer.byteLength - length;
    if (address % 4 !== 0 || !within(address, A.DOLLY_DISPLAY_MAILBOX_SIZE) || !within(copyAddress, copyCapacity)) {
      throw new Error("Dolly supplied an invalid display mailbox");
    }
    this.bytes = new Uint8Array(buffer);
    this.words = new Int32Array(buffer);
    this.address = address;
    this.word = address / 4;
    this.copyAddress = copyAddress;
    this.copyCapacity = copyCapacity;
  }

  copySelection() {
    for (let attempt = 0; attempt < 3; attempt++) {
      const before = Atomics.load(
        this.words,
        this.word + A.DOLLY_DISPLAY_WORD_COPY_SEQUENCE,
      ) >>> 0;
      const flags = Atomics.load(
        this.words,
        this.word + A.DOLLY_DISPLAY_WORD_COPY_FLAGS,
      ) >>> 0;
      const length = Atomics.load(
        this.words,
        this.word + A.DOLLY_DISPLAY_WORD_COPY_LENGTH,
      ) >>> 0;
      if ((flags & A.DOLLY_DISPLAY_COPY_AVAILABLE) === 0) return null;
      if ((flags & A.DOLLY_DISPLAY_COPY_TRUNCATED) !== 0 ||
          length > this.copyCapacity) {
        throw new Error("Dolly selection exceeds the clipboard bridge capacity");
      }
      const bytes = new Uint8Array(
        new Uint8Array(this.bytes.buffer, this.copyAddress, length),
      );
      const after = Atomics.load(
        this.words,
        this.word + A.DOLLY_DISPLAY_WORD_COPY_SEQUENCE,
      ) >>> 0;
      if (before === after) return textDecoder.decode(bytes);
    }
    throw new Error("Dolly selection changed while copying");
  }

  // The surface frames are shown on: the terminal lays its grid out for it.
  publishSurface(width, height, devicePixelRatio) {
    Atomics.add(this.words, this.word + A.DOLLY_DISPLAY_WORD_SURFACE_SEQUENCE, 1);
    Atomics.store(this.words, this.word + A.DOLLY_DISPLAY_WORD_SURFACE_WIDTH, Math.max(1, Math.round(width)));
    Atomics.store(this.words, this.word + A.DOLLY_DISPLAY_WORD_SURFACE_HEIGHT, Math.max(1, Math.round(height)));
    Atomics.store(this.words, this.word + A.DOLLY_DISPLAY_WORD_SURFACE_SCALE_MILLI,
      Math.max(500, Math.min(4000, Math.round(devicePixelRatio * 1000))));
    Atomics.add(this.words, this.word + A.DOLLY_DISPLAY_WORD_SURFACE_SEQUENCE, 1);
  }

  // The terminal's colours, 0xRRGGBB each: { background, foreground, cursor, colors: [16] }.
  publishPalette({ background, foreground, cursor, colors }) {
    const words = [background, foreground, cursor, ...colors];
    if (colors.length !== 16 || !words.every(word => Number.isInteger(word) && word >= 0 && word <= 0xffffff)) {
      throw new Error("Dolly display palette must be 19 colours of 0xRRGGBB");
    }
    Atomics.add(this.words, this.word + A.DOLLY_DISPLAY_WORD_PALETTE_SEQUENCE, 1);
    for (const [index, word] of words.entries()) {
      Atomics.store(this.words, this.word + A.DOLLY_DISPLAY_WORD_PALETTE_BACKGROUND + index, word);
    }
    Atomics.add(this.words, this.word + A.DOLLY_DISPLAY_WORD_PALETTE_SEQUENCE, 1);
  }

  graphicsActive() {
    return (Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_FLAGS) & A.DOLLY_DISPLAY_GRAPHICS_ACTIVE) !== 0;
  }

  publishAnimationFrame() {
    if (!this.graphicsActive()) return;
    Atomics.add(this.words, this.word + A.DOLLY_DISPLAY_WORD_ANIMATION_FRAME_SEQUENCE, 1);
    Atomics.notify(this.words, this.word + A.DOLLY_DISPLAY_WORD_ANIMATION_FRAME_SEQUENCE);
  }

  cursorStyle() {
    return Atomics.load(
      this.words,
      this.word + A.DOLLY_DISPLAY_WORD_CURSOR_STYLE,
    ) >>> 0;
  }

  fontSize() {
    return Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_FONT_SIZE_MILLI) / 1000;
  }

  dimensions() {
    return {
      cols: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_TERMINAL_COLS),
      rows: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_TERMINAL_ROWS),
    };
  }

  geometry() {
    return {
      cursorCol: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_CURSOR_COL) >>> 0,
      cursorRow: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_CURSOR_ROW) >>> 0,
      cellWidth: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_CELL_WIDTH) >>> 0,
      cellHeight: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_CELL_HEIGHT) >>> 0,
      paddingX: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_PADDING_X) >>> 0,
      paddingY: Atomics.load(this.words, this.word + A.DOLLY_DISPLAY_WORD_PADDING_Y) >>> 0,
    };
  }
}

// Paints the published frames on the page's canvas, from the Worker (an
// OffscreenCanvas). draw() has the terminal draw what changed, before each animation
// frame's paint; painted(sequence) follows each frame painted, cursor(style)
// each change of the pointer's cursor.
export class FramebufferPresenter {
  constructor(surface, buffer, frameAddresses, capacity, displayTransport, { fatal, draw, painted, cursor }) {
    this.context = surface.getContext("2d", { alpha: false });
    if (!this.context) throw new Error("Dolly requires a 2D canvas context");
    this.surface = surface;
    this.buffer = buffer;
    this.frameAddresses = frameAddresses;
    this.capacity = capacity;
    this.transport = displayTransport;
    this.fatal = fatal;
    this.draw = draw;
    // When the last animation frame began (performance.now()).
    this.framed = -Infinity;
    this.painted = painted;
    this.cursor = cursor;
    this.cursorStyle = undefined;
    // The sequence of the frame painted last: before Dolly publishes its first,
    // 0, and the mailbox's geometry describes no frame.
    this.sequence = 0;
    this.running = true;
  }

  // Paints once per animation frame while frames arrive or a program owns the
  // display. After lingerMilliseconds without either it requests no frames
  // and waits for wake(), which input calls, or on the frame sequence:
  // worker().service notifies it of a new frame, lease or cursor.
  start() {
    const { words, word } = this.transport;
    let requested = false, waiting = false, activeUntil = 0;
    const frame = now => {
      requested = false;
      if (!this.running) return;
      try {
        this.framed = now;
        this.transport.publishAnimationFrame();
        this.draw();
        this.updateCursor();
        if (this.paint() || this.transport.graphicsActive()) activeUntil = now + lingerMilliseconds;
      } catch (error) {
        this.stop();
        this.fatal(error.message);
        return;
      }
      if (now < activeUntil) return request();
      // One wait at a time: any notify after it began ends it.
      if (!waiting) {
        const parked = Atomics.waitAsync(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE, this.sequence | 0);
        waiting = parked.async;
        if (waiting) parked.value.then(() => { waiting = false; this.wake(); });
        else this.wake();
      }
      // A lease or cursor set before the wait began was notified to nobody.
      if (this.transport.graphicsActive() || this.transport.cursorStyle() !== this.cursorStyle) this.wake();
    };
    const request = () => {
      if (requested || !this.running) return;
      requested = true;
      requestAnimationFrame(frame);
    };
    this.wake = () => {
      activeUntil = performance.now() + lingerMilliseconds;
      request();
    };
    this.wake();
  }

  stop() {
    this.running = false;
  }

  updateCursor() {
    const cursor = this.transport.cursorStyle();
    if (cursor === this.cursorStyle) return;
    this.cursor(this.cursorStyle = cursor);
  }

  // Copies a newly published frame to the canvas; returns whether it painted one.
  paint() {
    const { words, word } = this.transport;
    const sequence = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE) >>> 0;
    if (sequence === this.sequence) return false;
    for (let attempt = 0; attempt < 3; attempt++) {
      const before = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE) >>> 0;
      const index = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_INDEX) >>> 0;
      const width = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_WIDTH) >>> 0;
      const height = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_HEIGHT) >>> 0;
      const stride = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_STRIDE) >>> 0;
      const length = stride * height;
      const address = this.frameAddresses[index];
      if (index >= A.DOLLY_DISPLAY_FRAME_COUNT || width === 0 || height === 0 || stride !== width * 4 ||
          width > A.DOLLY_DISPLAY_MAX_WIDTH || height > A.DOLLY_DISPLAY_MAX_HEIGHT ||
          length > this.capacity || address + length > this.buffer.byteLength) {
        throw new Error("Dolly published an invalid framebuffer");
      }
      // One image, and one view of each frame buffer, per frame size: a frame
      // costs one copy out of shared memory and allocates nothing.
      if (this.image?.width !== width || this.image.height !== height) {
        this.image = new ImageData(width, height);
        this.frames = [];
      }
      this.image.data.set(this.frames[index] ??= new Uint8ClampedArray(this.buffer, address, length));
      const after = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE) >>> 0;
      if (before !== after) continue;
      // A frame is opaque, as a window is: the fourth byte of a pixel is not shown.
      const pixels = this.image.data;
      for (let alpha = 3; alpha < pixels.length; alpha += 4) pixels[alpha] = 255;
      if (this.surface.width !== width || this.surface.height !== height) {
        this.surface.width = width;
        this.surface.height = height;
      }
      this.context.putImageData(this.image, 0, 0);
      this.sequence = after;
      this.painted(after);
      return true;
    }
    return false;
  }
}

// The page's display: the canvas, handed to the Worker that paints it, the
// surface it measures, the colours it reads, and the copy chord. What the
// terminal publishes (its grid, geometry, cursor, the lease) the Worker
// reports by message.
export function browser({ canvas, keyboard, fatal, showStatus, send, ask, imageDefinition }) {
  const surface = canvas.transferControlToOffscreen();
  let state, resizeObserver;
  // A CSS colour as 0xRRGGBB: #rrggbb, as the defaults are, says it; any other as a canvas paints it,
  // whose first one holds the page until the browser's GPU process is up.
  let probe;
  const rgb = color => {
    if (/^#[0-9a-f]{6}$/i.test(color)) return parseInt(color.slice(1), 16);
    probe ??= new OffscreenCanvas(1, 1).getContext("2d", { willReadFrequently: true });
    probe.clearRect(0, 0, 1, 1);
    probe.fillStyle = color;
    probe.fillRect(0, 0, 1, 1);
    const [red, green, blue] = probe.getImageData(0, 0, 1, 1).data;
    return red << 16 | green << 8 | blue;
  };
  let palette = readPalette(getComputedStyle(canvas), rgb);
  const publishPalette = () => {
    const read = readPalette(getComputedStyle(canvas), rgb);
    if (JSON.stringify(read) === JSON.stringify(palette)) return;
    palette = read;
    send({ type: "display-palette", palette });
  };
  // A change of the properties, by whatever rule or media query, ends a
  // transition of them on the canvas, which shows nothing.
  canvas.style.transition = themeProperties.map(name => `${name} 1ms allow-discrete`).join(", ");
  canvas.addEventListener("transitionend", publishPalette);
  // The terminal is the canvas's box: what the element holds beside it (input@0's bar) is not. It
  // is published when the ResizeObserver reports it, at the page's next frame, and before anything
  // else the page sends (beforeSend): a command typed or submitted right after a resize, and a
  // lease it takes, start at the page's size.
  let published;
  const publishSurface = () => {
    const surface = { type: "display-surface", width: canvas.clientWidth, height: canvas.clientHeight, devicePixelRatio };
    if (JSON.stringify(surface) === published) return;
    published = JSON.stringify(surface);
    send(surface);
  };
  const copySelection = () => ask({ type: "display-copy" });

  // Ctrl+Shift+C writes the terminal's selection to the clipboard.
  async function copyToClipboard() {
    try {
      const text = await copySelection();
      if (text === null) {
        document.documentElement.dataset.clipboard = "empty";
        return;
      }
      await navigator.clipboard.writeText(text).then(
        () => { document.documentElement.dataset.clipboard = "copied"; },
        () => { document.documentElement.dataset.clipboard = "denied"; },
      );
    } catch (error) {
      document.documentElement.dataset.clipboard = "failed";
      showStatus(`Copy failed: ${error.message}`);
    }
  }

  const transport = {
    graphicsActive: () => state.graphicsActive,
    cursorStyle: () => state.cursor,
    fontSize: () => state.fontSize,
    dimensions: () => ({ cols: state.cols, rows: state.rows }),
    geometry: () => state.geometry,
    copySelection,
  };
  return {
    // The terminal's catalog record, from the route's records or the catalog (terminal.mjs).
    configuration: { canvas: surface, palette, terminal: imageDefinition(terminalPackage) ?? null }, transfers: [surface],
    page: {
      get transport() { return state && transport; },
      get graphicsActive() { return state.graphicsActive; },
      get fontSize() { return state.fontSize; },
      copySelection,
      // The last frame painted, as ImageData, or null before the first.
      frame: () => ask({ type: "display-frame" }),
    },
    // The copy chord is the page's: the guest reads neither its press nor its
    // release. A key typed into a module's own UI is that module's to claim.
    claimsKey(event) {
      if (!state || !event.ctrlKey || !event.shiftKey || event.altKey || event.metaKey ||
          event.code !== "KeyC" || ![keyboard, document.body].includes(event.target)) return false;
      event.preventDefault();
      event.stopImmediatePropagation();
      if (event.type === "keydown") void copyToClipboard();
      return "key";
    },
    messages: {
      "display-state"(message) {
        const dataset = document.documentElement.dataset;
        if (message.cursor !== state?.cursor) canvas.style.cursor = cursorStyles.get(message.cursor) ?? "default";
        if (message.frame !== state?.frame) dataset.frameSequence = message.frame;
        if (message.cols !== state?.cols) dataset.terminalCols = message.cols;
        if (message.rows !== state?.rows) dataset.terminalRows = message.rows;
        state = message;
      },
      "display-failed"({ message }) { fatal(message); },
      // The last frame stays on screen once the image has ended, behind the
      // canvas whose Worker is gone.
      "display-ended"({ image }) {
        const kept = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
        kept.getContext("2d").putImageData(image, 0, 0);
        kept.toBlob(blob => {
          if (blob) canvas.style.background = `url(${URL.createObjectURL(blob)}) left top / contain no-repeat`;
        });
      },
    },
    // The initial surface, then every change of the terminal area; the colours
    // as they are now, for a hidden canvas transitions nothing.
    entryStarted() {
      canvas.hidden = false;
      publishSurface();
      publishPalette();
      resizeObserver = new ResizeObserver(publishSurface);
      resizeObserver.observe(canvas);
      document.documentElement.dataset.terminal = "ghostty-rgba-wasm";
    },
    beforeSend() { if (resizeObserver) publishSurface(); },
    dispose() { resizeObserver?.disconnect(); },
  };
}

export function worker({ get, send, configuration, packageFiles }) {
  let kernel, transport, presenter, words, word, seen = {}, reported = "", plugin;
  // Read while the image loads.
  // The terminal's files (terminal.mjs), from its catalog record, which the page gave.
  const terminal = packageFiles(terminalPackage, configuration.terminal);
  terminal.catch(() => {});
  // What the page reads of the terminal, sent when it changes.
  function report() {
    if (!transport) return;
    const { cols, rows } = transport.dimensions();
    const state = { graphicsActive: transport.graphicsActive(), cursor: transport.cursorStyle(),
      fontSize: transport.fontSize(), cols, rows, geometry: transport.geometry(),
      frame: Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE) >>> 0 };
    const text = JSON.stringify(state);
    if (text === reported) return;
    reported = text;
    send({ type: "display-state", ...state });
  }
  // The terminal takes the pointer and scroll records and draws at most one frame.
  function draw() {
    const status = kernel.dolly_terminal_present_pending();
    if (status !== 0) throw new Error(`Dolly terminal presentation failed with status ${status}`);
  }
  return {
    // The last frame's, in the bounds paint() holds it to: the guest writes these words.
    get publishedSize() {
      return { width: Math.min(Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_WIDTH) >>> 0, A.DOLLY_DISPLAY_MAX_WIDTH),
        height: Math.min(Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_HEIGHT) >>> 0, A.DOLLY_DISPLAY_MAX_HEIGHT) };
    },
    service() {
      if (!kernel) return;
      // While the presenter has animation frames each draws what it paints: a
      // tick between two would show its frame late, or draw one never shown.
      if (performance.now() - presenter.framed > 50) draw();
      report();
      // Wakes the presenter, which waits on the frame sequence while idle.
      const frame = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE);
      const flags = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_FLAGS);
      const cursor = Atomics.load(words, word + A.DOLLY_DISPLAY_WORD_CURSOR_STYLE);
      if (frame === seen.frame && flags === seen.flags && cursor === seen.cursor) return;
      seen = { frame, flags, cursor };
      Atomics.notify(words, word + A.DOLLY_DISPLAY_WORD_FRAME_SEQUENCE);
    },
    // Input came: its echo or movement is painted in the next animation frames.
    expectFrame() { presenter?.wake(); },
    messages: {
      "display-surface"({ width, height, devicePixelRatio }) {
        transport?.publishSurface(width, height, devicePixelRatio);
        presenter?.wake();
      },
      "display-palette"({ palette }) { transport?.publishPalette(palette); },
      "display-copy"() { return transport.copySelection(); },
      "display-frame"() { return presenter?.image ?? null; },
    },
    // The terminal's files lie over the image's (or the saved session's); its library waits for start.
    async imageRestored({ files }) {
      for (const [path, { data }] of await terminal) {
        if (path === terminalLibrary) plugin = data;
        else files.write(path, data);
      }
      if (!plugin) throw new Error(`the terminal has no ${terminalLibrary}`);
    },
    start({ kernel: exports, memory }) {
      kernel = exports;
      const display = get("runtime").kernelPlugin(plugin, kernel);
      plugin = undefined;
      const getDriver = display.exports.dolly_display_driver_get_v6;
      const mailbox = Number(kernel.dolly_display_mailbox_address());
      transport = new DisplayTransport(memory.buffer, mailbox, Number(kernel.dolly_display_copy_buffer_address()));
      // The driver draws its first frame in the page's colours.
      transport.publishPalette(configuration.palette);
      if (typeof getDriver !== "function" || kernel.dolly_display_install(getDriver()) !== 0) {
        throw new Error("Dolly display installation failed");
      }
      words = transport.words;
      word = transport.word;
      const capacity = A.DOLLY_DISPLAY_MAX_WIDTH * A.DOLLY_DISPLAY_MAX_HEIGHT * 4, limit = memory.buffer.byteLength;
      const frameAddresses = Array.from({ length: A.DOLLY_DISPLAY_FRAME_COUNT },
        (_, index) => Number(kernel.dolly_display_framebuffer_address(index)));
      if (frameAddresses.some(address => !Number.isSafeInteger(address) || address <= 0 || address > limit - capacity)) {
        throw new Error("invalid display framebuffer range");
      }
      presenter = new FramebufferPresenter(configuration.canvas, memory.buffer, frameAddresses, capacity, transport, {
          fatal: message => send({ type: "display-failed", message }),
          draw,
          painted: report,
          cursor: report,
        });
      presenter.start();
      // The page notifies the animation frame: a program waiting for it
      // resumes then, not at the next service tick.
      get("runtime").serviceOnNotify(words, word + A.DOLLY_DISPLAY_WORD_ANIMATION_FRAME_SEQUENCE);
      report();
    },
    // The image has ended: the page keeps the last frame it published.
    dispose() {
      try { presenter?.paint(); } catch {}
      presenter?.stop();
      if (presenter?.image) send({ type: "display-ended", image: presenter.image });
    },
  };
}
