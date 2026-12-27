import * as A from "./abi.mjs";
export { DOLLY_INPUT_ABI_DIGEST as digest } from "./abi.mjs";

const encoder = new TextEncoder();
const textDecoder = new TextDecoder("utf-8", { ignoreBOM: true });
// A record's strings are encoded here: TextEncoder does not write shared memory.
const recordData = new Uint8Array(A.DOLLY_INPUT_EVENT_DATA_SIZE);

// Appends value's UTF-8 to recordData; returns the new length, or -1 when the
// record's strings do not fit.
function appendString(value, length) {
  if (length < 0 || value === "") return length;
  const { read, written } = encoder.encodeInto(value, recordData.subarray(length));
  return read === value.length ? length + written : -1;
}

// The largest relative motion of one record, in thousandths of a CSS pixel.
const clampMotion = value => Math.max(-32_768_000, Math.min(32_768_000, value));

// AltGr is AltGraph. Browsers on Windows report it as Ctrl and Alt as well: AltGraph with both
// keeps neither. Otherwise Ctrl and Alt are as the event has them (Option on macOS may be Alt
// and AltGraph at once). A pointer event reaches the Worker as pointerEvent's copy.
const altGraphHeld = event => event.altGraph ?? event.getModifierState?.("AltGraph") === true;
const windowsAltGr = event => altGraphHeld(event) && event.ctrlKey && event.altKey;
function modifiers(event) {
  const altGr = windowsAltGr(event);
  return (event.shiftKey ? A.DOLLY_INPUT_MOD_SHIFT : 0) | (event.ctrlKey && !altGr ? A.DOLLY_INPUT_MOD_CONTROL : 0) |
    (event.altKey && !altGr ? A.DOLLY_INPUT_MOD_ALT : 0) | (event.metaKey ? A.DOLLY_INPUT_MOD_META : 0) |
    (altGraphHeld(event) ? A.DOLLY_INPUT_MOD_ALTGRAPH : 0);
}

// The Worker's end of the input mailbox, the one producer of its records:
// the page sends it what it sees.
export class InputTransport {
  // The ring and paste sizes are the contract's; a test may shrink them.
  // dropped(count) reports every record the ring had no room for.
  constructor(buffer, address, pasteAddress, { eventCapacity = A.DOLLY_INPUT_EVENT_CAPACITY,
    pasteCapacity = A.DOLLY_INPUT_PASTE_CAPACITY, dropped = () => {} } = {}) {
    if (!(buffer instanceof SharedArrayBuffer)) {
      throw new Error("Dolly input transport requires shared Wasm memory");
    }
    const within = (start, length) => Number.isSafeInteger(start) && Number.isSafeInteger(length) &&
      start > 0 && length > 0 && start <= buffer.byteLength - length;
    if (address % 4 !== 0 || !Number.isSafeInteger(eventCapacity) ||
        eventCapacity <= 1 || (eventCapacity & (eventCapacity - 1)) !== 0 ||
        !within(address, A.DOLLY_INPUT_HEADER_SIZE + eventCapacity * A.DOLLY_INPUT_EVENT_SIZE) ||
        !within(pasteAddress, pasteCapacity)) {
      throw new Error("Dolly supplied an invalid input mailbox");
    }
    this.bytes = new Uint8Array(buffer);
    this.words = new Int32Array(buffer);
    this.view = new DataView(buffer);
    this.dropped = dropped;
    this.droppedRecords = 0;
    this.lossMarked = false;
    this.movementX = 0;
    this.movementY = 0;
    this.position = null;
    this.waiting = [];
    this.address = address;
    this.word = address / 4;
    this.eventCapacity = eventCapacity;
    this.pasteAddress = pasteAddress;
    this.pasteCapacity = pasteCapacity;
  }

  // Free slots for records: the ring's last slot is kept for a loss mark. This
  // page is the ring's one producer, so they stay free until it writes.
  freeRecords() {
    const read = Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_READ) >>> 0;
    const write = Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_WRITE) >>> 0;
    return this.eventCapacity - 1 - ((write - read) >>> 0);
  }

  // Writes one record if the ring has room and the record's strings fit.
  writeRecord({ type, action = 0, modifiers = 0, flags = 0, x = 0, y = 0, first = 0, key = "", code = "", text = "" }) {
    const keyEnd = appendString(key, 0), codeEnd = appendString(code, keyEnd), textEnd = appendString(text, codeEnd);
    const lossMark = type === A.DOLLY_INPUT_EVENT_DROPPED;
    if (textEnd < 0 || this.freeRecords() < (lossMark ? 0 : 1)) return false;
    this.lossMarked = lossMark;
    const write = Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_WRITE) >>> 0;
    const offset = this.address + A.DOLLY_INPUT_HEADER_SIZE +
      (write & (this.eventCapacity - 1)) * A.DOLLY_INPUT_EVENT_SIZE;
    const view = this.view;
    view.setUint32(offset, type, true);
    view.setUint32(offset + 4, action, true);
    view.setUint32(offset + 8, modifiers, true);
    view.setUint32(offset + 12, flags, true);
    view.setInt32(offset + 16, x, true);
    view.setInt32(offset + 20, y, true);
    view.setUint32(offset + 24, first, true);
    view.setUint32(offset + 28, 0, true);
    view.setUint16(offset + 32, keyEnd, true);
    view.setUint16(offset + 34, codeEnd - keyEnd, true);
    view.setUint16(offset + 36, textEnd - codeEnd, true);
    view.setUint16(offset + 38, 0, true);
    recordData.fill(0, textEnd);
    this.bytes.set(recordData, offset + 40);

    Atomics.store(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_WRITE, (write + 1) | 0);
    // Wakes the record's reader (worker().start): a program holding the lease
    // reads every record, the terminal's reader keys, text and paste. The
    // terminal handles its own pointer and scroll records on its tick, all of
    // them before it draws one frame.
    if (this.leased() || (type !== A.DOLLY_INPUT_EVENT_POINTER && type !== A.DOLLY_INPUT_EVENT_SCROLL)) {
      Atomics.notify(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_WRITE);
    }
    return true;
  }

  // The ring is the only queue of input but for typed text (pushTyped), so a
  // record it has no room for is lost. It is counted and reported, and one mark in the ring's last slot
  // tells the reader where; the next mark follows only after later records.
  refuse() {
    this.dropped(++this.droppedRecords);
    if (!this.lossMarked) this.writeRecord({ type: A.DOLLY_INPUT_EVENT_DROPPED, action: this.droppedRecords });
    return false;
  }

  pushRecord(record) {
    if (this.waiting.length) return this.wait([record]);
    this.flushMotion(1);
    return this.writeRecord(record) || this.refuse();
  }

  // The keys of text put in at once, by a phone's dictation or an input method: more than the ring
  // holds waits here, and what comes after it behind it, and goes on as the program reads
  // (sendWaiting). As many records as a paste has bytes at most.
  pushTyped(records) {
    this.flushMotion(records.length);
    return this.wait(records);
  }

  wait(records) {
    if (this.waiting.length + records.length > this.pasteCapacity) return this.refuse();
    this.waiting = this.waiting.concat(records);
    this.sendWaiting();
    return true;
  }

  sendWaiting() {
    let sent = 0;
    while (sent < this.waiting.length && this.writeRecord(this.waiting[sent])) sent++;
    if (sent) this.waiting = this.waiting.slice(sent);
  }

  // Pointer motion is a sample, not an event: relative deltas add up and the
  // newest position replaces an unsent one. The sample is sent at each service
  // tick while more than half the ring is free (flushMotion(eventCapacity / 2)),
  // and ahead of any other record that leaves room for both. So motion never
  // takes a key's slot, and a program that does not read delays it but never
  // loses it.
  flushMotion(reserve) {
    if ((this.movementX || this.movementY) && this.freeRecords() > reserve) {
      const x = clampMotion(this.movementX), y = clampMotion(this.movementY);
      this.writeRecord({ type: A.DOLLY_INPUT_EVENT_POINTER_MOTION, x, y });
      this.movementX -= x;
      this.movementY -= y;
    }
    if (this.position && this.freeRecords() > reserve) {
      this.writeRecord(this.position);
      this.position = null;
    }
  }

  motionPending() {
    return this.movementX !== 0 || this.movementY !== 0 || this.position !== null;
  }

  pushSyntheticKey(key, code, modifiers = 0, action = A.DOLLY_KEY_ACTION_PRESS, flags = 0) {
    return this.pushRecord({ type: A.DOLLY_INPUT_EVENT_KEY, action, modifiers, flags, key, code });
  }

  // All or nothing: a partially delivered paste or command would be worse
  // than a visible refusal. This page is the sole producer, so free records
  // counted here cannot disappear before they are written.
  pushText(text) {
    const bytes = encoder.encode(text), chunks = [];
    for (let offset = 0; offset < bytes.length;) {
      let end = Math.min(offset + recordData.length, bytes.length);
      while (end > offset && end < bytes.length && (bytes[end] & 0xc0) === 0x80) end--;
      chunks.push(textDecoder.decode(bytes.subarray(offset, end)));
      offset = end;
    }
    const records = chunks.map(text => ({ type: A.DOLLY_INPUT_EVENT_TEXT, text }));
    if (this.waiting.length) return this.wait(records);
    this.flushMotion(records.length);
    if (records.length > this.freeRecords()) return this.refuse();
    for (const record of records) this.writeRecord(record);
    return true;
  }

  // A program holding the lease reads a paste as text; the terminal takes the
  // bytes from the paste buffer, one paste at a time.
  pushPaste(text) {
    const bytes = encoder.encode(text);
    if (bytes.length > this.pasteCapacity) return false;
    if (this.leased()) return this.pushText(text);
    const published = Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_PASTE_SEQUENCE) >>> 0;
    const consumed = Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_PASTE_CONSUMED_SEQUENCE) >>> 0;
    if (published !== consumed || this.waiting.length) return false;

    // The record must follow its bytes; the caller reports a paste that is not delivered.
    this.flushMotion(1);
    if (this.freeRecords() <= 0) return false;
    this.bytes.set(bytes, this.pasteAddress);
    Atomics.store(this.words, this.word + A.DOLLY_INPUT_WORD_PASTE_LENGTH, bytes.length);
    Atomics.store(this.words, this.word + A.DOLLY_INPUT_WORD_PASTE_SEQUENCE, (published + 1) | 0);
    return this.writeRecord({ type: A.DOLLY_INPUT_EVENT_PASTE });
  }

  pushPointer(x, y, action, event) {
    const record = {
      type: A.DOLLY_INPUT_EVENT_POINTER,
      action,
      modifiers: modifiers(event),
      flags: Math.max(0, Math.min(4, event.button ?? 0)) << 8,
      x: Math.max(0, Math.round(x)),
      y: Math.max(0, Math.round(y)),
    };
    if (action !== A.DOLLY_POINTER_ACTION_DRAG) return this.pushRecord(record);
    this.position = record;
    return true;
  }

  // A wheel delta in its own unit, as WheelEvent.deltaMode numbers them:
  // 0 CSS pixels, 1 lines, 2 pages.
  pushScroll(delta, unit) {
    const y = Math.max(-2_000_000_000, Math.min(2_000_000_000, Math.round(delta * 1000)));
    if (y === 0) return true;
    return this.pushRecord({ type: A.DOLLY_INPUT_EVENT_SCROLL, action: unit, y });
  }

  pushPointerMotion(event) {
    this.movementX += Math.round(event.movementX * 1000);
    this.movementY += Math.round(event.movementY * 1000);
  }

  pushFocus(focused) {
    return this.pushRecord({ type: A.DOLLY_INPUT_EVENT_FOCUS, action: focused ? 1 : 0 });
  }

  pushPointerCapture(captured) {
    return this.pushRecord({ type: A.DOLLY_INPUT_EVENT_POINTER_CAPTURE, action: captured ? 1 : 0 });
  }

  pushPointerPresence(inside) {
    return this.pushRecord({ type: A.DOLLY_INPUT_EVENT_POINTER_PRESENCE, action: inside ? 1 : 0 });
  }

  // The canvas's size in device pixels, and the device's scale in thousandths
  // (as display@0's), for the program holding the lease.
  pushSurface(width, height, scale) {
    return !this.leased() || this.pushRecord({ type: A.DOLLY_INPUT_EVENT_SURFACE, x: width, y: height,
      first: Math.max(500, Math.min(4000, Math.round(scale * 1000))) });
  }

  inputIdle() {
    return !this.waiting.length && Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_READ) ===
      Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_EVENT_WRITE);
  }

  // A foreground program holds the lease and reads every record.
  leased() {
    return (Atomics.load(this.words, this.word + A.DOLLY_INPUT_WORD_FLAGS) & A.DOLLY_INPUT_LEASED) !== 0;
  }

  // Tells the kernel whether this page listens: without it no lease is given.
  enable(enabled) {
    Atomics.store(this.words, this.word + A.DOLLY_INPUT_WORD_ENABLED, enabled ? 1 : 0);
  }
}

// The record of a key event, as pushSyntheticKey takes it.
function keyRecord(event) {
  return { key: event.key, code: event.code || event.key, modifiers: modifiers(event) |
    (event.getModifierState?.("CapsLock") ? A.DOLLY_INPUT_MOD_CAPS_LOCK : 0) |
    (event.getModifierState?.("NumLock") ? A.DOLLY_INPUT_MOD_NUM_LOCK : 0),
    action: event.type === "keyup" ? A.DOLLY_KEY_ACTION_RELEASE
      : event.repeat ? A.DOLLY_KEY_ACTION_REPEAT : A.DOLLY_KEY_ACTION_PRESS,
    flags: event.isComposing ? A.DOLLY_INPUT_FLAG_COMPOSING : 0 };
}

// The key a US keyboard types each character with, and whether with Shift.
const usKeys = new Map();
const letters = row => [...row].map(letter => `Key${letter}`);
for (const [plain, shifted, codes] of [
  ["`1234567890-=", "~!@#$%^&*()_+", ["Backquote", ..."1234567890".split("").map(digit => `Digit${digit}`), "Minus", "Equal"]],
  ["qwertyuiop[]\\", "QWERTYUIOP{}|", [...letters("QWERTYUIOP"), "BracketLeft", "BracketRight", "Backslash"]],
  ["asdfghjkl;'", "ASDFGHJKL:\"", [...letters("ASDFGHJKL"), "Semicolon", "Quote"]],
  ["zxcvbnm,./", "ZXCVBNM<>?", [...letters("ZXCVBNM"), "Comma", "Period", "Slash"]],
  [" \t", "", ["Space", "Tab"]],
]) codes.forEach((code, index) => {
  usKeys.set(plain[index], [code, false]);
  if (shifted[index]) usKeys.set(shifted[index], [code, true]);
});

// How a fling runs out: its speed falls to 1/e in each flingMilliseconds, and it ends below
// slowestFling (CSS pixels a millisecond), as slow as a finger is lifted that means to stop.
const flingMilliseconds = 325, slowestFling = 0.05;
// The speed the text has as the finger is lifted, from its last tenth of a second of PATH ([time,
// y] of each move): 0 where the finger rested before.
export function flingSpeed(path, lifted) {
  const recent = path.filter(([time]) => time >= lifted - 100), [first, last] = [recent[0], recent.at(-1)];
  return recent.length < 2 || lifted - last[0] > 50 || last[0] === first[0] ? 0 : (first[1] - last[1]) / (last[0] - first[0]);
}

// What a pointer record keeps of its event.
const pointerEvent = event => ({ shiftKey: event.shiftKey, ctrlKey: event.ctrlKey, altKey: event.altKey,
  metaKey: event.metaKey, altGraph: event.getModifierState?.("AltGraph") === true, button: event.button });

// The page's input: keys, pointer, wheel, focus, IME text and paste become
// messages to the Worker, which writes them into the mailbox as bounded
// records; interpretation stays in Wasm. This is the one listener that
// decides which keys the guest reads: the page's own chords are taken before
// it (page/page-chords.mjs) and module UIs claim theirs through it. Records
// flow once the Worker's side has started.
export function browser({ mount, canvas, keyboard, showStatus, claimsKey, pageButtons, framePoint, frameSize, send, ask, get }) {
  // selecting: the primary button's press went to the terminal; held: the
  // middle or secondary button's.
  let started = false, selecting = false, held = -1, flags = 0, pressed = -Infinity;
  // clipboard@0's paste hook, and the chord of the paste the browser is about to deliver.
  let clipboardPaste = null, pasteChord = null;
  // Every message that may write records is counted: input is idle once the
  // Worker reports its ring empty after the last of them.
  let sent = 0, idleThrough = 0;
  const heldKeys = new Map();
  const leased = () => (flags & A.DOLLY_INPUT_LEASED) !== 0;
  const relativePointerRequested = () => leased() && (flags & A.DOLLY_INPUT_POINTER_RELATIVE) !== 0;
  // Pointer motion and the newest position go at once after a frame that sent
  // none; more waits for the next animation frame, coalesced, so continuous
  // motion is one sample a frame. Motion goes ahead of any other record.
  let movementX = 0, movementY = 0, position = null, motionScheduled = false, motionQuiet = true;
  function flushMotion() {
    if (!movementX && !movementY && !position) return;
    send({ type: "input-motion", movementX, movementY, position, sequence: ++sent });
    movementX = movementY = 0;
    position = null;
  }
  // Sends a record; tell() resolves to whether the Worker wrote it.
  const post = message => {
    if (!started) return;
    flushMotion();
    send({ ...message, sequence: ++sent });
  };
  const tell = message => {
    if (!started) return Promise.resolve(false);
    flushMotion();
    return ask({ ...message, sequence: ++sent });
  };
  function scheduleMotion() {
    if (motionScheduled) return;
    motionScheduled = true;
    if (motionQuiet) flushMotion();
    requestAnimationFrame(motionFrame);
  }
  // A frame that sends motion watches the next one; one without makes it quiet.
  function motionFrame() {
    motionQuiet = !movementX && !movementY && !position;
    if (started) flushMotion();
    motionScheduled = started && !motionQuiet;
    if (motionScheduled) requestAnimationFrame(motionFrame);
  }
  const client = {
    // What pushPointer's action is: the page's handle selects the screen with these.
    pointerActions: { press: A.DOLLY_POINTER_ACTION_PRESS, drag: A.DOLLY_POINTER_ACTION_DRAG,
      release: A.DOLLY_POINTER_ACTION_RELEASE },
    pushKey: event => tell({ type: "input-key", ...keyRecord(event) }),
    pushSyntheticKey: (key, code, modifiers = 0, action = A.DOLLY_KEY_ACTION_PRESS, flags = 0) =>
      tell({ type: "input-key", key, code, modifiers, action, flags }),
    pushText: text => tell({ type: "input-text", text }),
    pushPaste: text => tell({ type: "input-paste", text }),
    pushPointer(x, y, action, event) {
      const { width, height } = frameSize(), place = { x, y, frame: { width, height }, event: pointerEvent(event) };
      if (action !== A.DOLLY_POINTER_ACTION_DRAG) return tell({ type: "input-pointer", ...place, action });
      if (started) {
        position = place;
        scheduleMotion();
      }
      return Promise.resolve(started);
    },
    pushPointerMotion(event) {
      if (!started) return;
      movementX += event.movementX;
      movementY += event.movementY;
      scheduleMotion();
    },
    pushScroll: (delta, unit) => tell({ type: "input-scroll", delta, unit }),
    leased, relativePointerRequested,
    inputIdle: () => idleThrough === sent && !movementX && !movementY && !position,
  };

  // Resolves to the shell's status for the command typed.
  const submit = (command, text = `${command}\r`) => started ? ask({ type: "input-submit", text, sequence: ++sent })
    : Promise.reject(new Error("Dolly input is not started"));

  function releaseHeldKeys() {
    for (const key of heldKeys.values()) post({ type: "input-key", ...keyRecord({ ...key, type: "keyup",
      ctrlKey: false, shiftKey: false, altKey: false, metaKey: false }) });
    heldKeys.clear();
  }

  // The terminal's interrupt key (VINTR, Ctrl+C unless a program sets another,
  // as Emacs sets C-g): the control character of Ctrl+letter, [, \ or ].
  const controlCharacter = event => !event.ctrlKey || event.shiftKey || event.altKey || event.metaKey ? 0
    : /^Key[A-Z]$/.test(event.code) ? event.code.charCodeAt(3) - 64
    : { BracketLeft: 27, Backslash: 28, BracketRight: 29 }[event.code] ?? 0;
  const interruptChord = event => event.type === "keydown" && controlCharacter(event) !== 0 &&
    controlCharacter(event) === get("runtime").terminal.foregroundInterruptKey();
  // A key's record. Any control chord may be the interrupt key: the Worker decides on the
  // key the terminal holds then, and otherwise writes the key. The page's
  // copy lags a command just started, and a Ctrl+C written as input waits
  // for a reader that may never come.
  const sendKey = event => post(event.type === "keydown" && controlCharacter(event) !== 0
    ? { type: "input-interrupt-key", ...keyRecord(event), interrupt: controlCharacter(event) }
    : { type: "input-key", ...keyRecord(event) });

  function handleKeyboardEvent(event) {
    if (event.type === "keydown") stopFling();
    // Module UIs claim their keys first and the guest lets go of held keys.
    // A UI waiting on the foreground program claims with "interrupt": its key
    // still interrupts that program. "key" claims one key and leaves the
    // rest of the keyboard with the guest.
    const claim = claimsKey(event);
    if (claim === "key") return;
    if (claim) {
      releaseHeldKeys();
      if (claim === "interrupt" && interruptChord(event)) {
        event.preventDefault();
        void get("runtime").terminal.interruptForeground(controlCharacter(event));
      }
      return;
    }
    // A key typed into the embedding's own controls, outside Dolly's element,
    // is the embedding's; with nothing focused (the body) it is the guest's.
    if (!started || (event.target !== document.body && !mount.contains(event.target))) return;
    // The phone's keyboard's key events have no code (Firefox's on Android, Chrome's 229s): what
    // it types reaches the focused textarea, whose text goes to the guest, and the events around
    // its replacements (Firefox's Process) are its own; a key it names (Enter, Backspace) is that
    // key. Without the textarea's focus a key without a code (an emoji a tool types) is a key.
    if (!event.code && document.activeElement === keyboard &&
        !/^(Enter|Backspace|Tab|Escape|Delete|Home|End|Page(Up|Down)|Arrow(Left|Right|Up|Down))$/.test(event.key)) return;
    if (event.type === "keydown" && event.key === "Escape" && document.pointerLockElement === canvas) {
      document.exitPointerLock();
      event.preventDefault();
      return;
    }
    const terminalPaste = event.ctrlKey && event.shiftKey && !event.altKey && !event.metaKey && event.code === "KeyV";
    const programPaste = leased() && !event.altKey && (
      (event.code === "KeyV" && (event.ctrlKey || event.metaKey)) ||
      (event.code === "Insert" && event.shiftKey && !event.ctrlKey && !event.metaKey));
    if (programPaste || terminalPaste) {
      // Let the browser deliver clipboard bytes through a user-initiated
      // PasteEvent. It goes to the focused element, and a click on page text
      // leaves none: the paste handler would not see it.
      if (event.type === "keydown") {
        keyboard.focus({ preventScroll: true });
        pasteChord = keyRecord(event);
      }
      return;
    }
    // Windows holds AltGr's Control with a ControlLeft keydown just before
    // AltGr's own, and again with each of its repeats. A program that reads
    // which keys are held (the X server) would take AltGr+W for Ctrl+Alt+W:
    // that Control is let go as AltGr comes, and its repeats are not sent.
    if (event.type === "keydown" && windowsAltGr(event)) {
      if (event.code === "ControlLeft") {
        event.preventDefault();
        event.stopImmediatePropagation();
        return;
      }
      if (heldKeys.has("ControlLeft")) {
        post({ type: "input-key", ...keyRecord({ ...heldKeys.get("ControlLeft"), type: "keyup", ctrlKey: false }) });
        heldKeys.delete("ControlLeft");
      }
    }
    sendKey(event);
    const code = event.code || event.key;
    if (event.type === "keyup") heldKeys.delete(code);
    else {
      heldKeys.set(code, {key:event.key,code,type:"keydown",repeat:false,
        ctrlKey:event.ctrlKey,shiftKey:event.shiftKey,altKey:event.altKey,metaKey:event.metaKey});
      if (!event.isComposing) forget();
    }
    event.preventDefault();
    event.stopImmediatePropagation();
  }

  window.addEventListener("keydown", handleKeyboardEvent, { capture: true });
  window.addEventListener("keyup", handleKeyboardEvent, { capture: true });
  // Focus moving into a module UI (a dialog, a panel button) also takes the keyboard.
  document.addEventListener("focusin", event => { if (event.target !== keyboard) releaseHeldKeys(); });

  // Positions are pixels of the frame the canvas shows.
  function pushPointer(event, action) {
    const { x, y } = framePoint(event);
    void client.pushPointer(x, y, action, event);
  }

  function pushPointerPresence(inside) {
    if (leased()) post({ type: "input-presence", inside });
  }

  // The program holding the lease follows the canvas when the page resizes it,
  // as a window follows its frame on a desktop, and learns it as it takes the
  // lease, as a window its frame as it opens.
  function pushSurface() {
    if (leased()) post({ type: "input-surface", width: Math.round(canvas.clientWidth * devicePixelRatio),
      height: Math.round(canvas.clientHeight * devicePixelRatio), scale: devicePixelRatio });
  }
  const surfaceObserver = new ResizeObserver(() => {
    pushSurface();
    keepView();
  });
  surfaceObserver.observe(canvas);
  canvas.addEventListener("pointerenter", () => pushPointerPresence(true));
  canvas.addEventListener("pointerleave", () => pushPointerPresence(false));
  window.addEventListener("blur", () => {
    pushPointerPresence(false);
    post({ type: "input-focus", focused: false });
  });
  window.addEventListener("focus", () => {
    post({ type: "input-focus", focused: true });
    pushPointerPresence(canvas.matches(":hover"));
  });

  // The terminal takes the primary button and every move, for its selection
  // or for a program that asked for the mouse, which also gets the middle and
  // secondary buttons; a program holding the lease reads every button and
  // every move. A finger's drag on the terminal
  // scrolls instead, as a wheel does: its distance in the
  // frame's pixels, so the text follows the finger. Two fingers moving apart
  // or together change the font's size as Ctrl+= and Ctrl+- do, a step for
  // each 20 CSS px.
  const fingers = new Map();
  // A finger lifted in its movement leaves the text running on, slower and slower, until it is touched.
  let touch = null, span = 0, fling = 0;
  const spread = () => { const [a, b] = fingers.values(); return Math.hypot(a.x - b.x, a.y - b.y); };
  const scrollBy = pixels => post({ type: "input-scroll", delta: pixels * canvas.height / canvas.clientHeight, unit: A.DOLLY_SCROLL_UNIT_PIXEL });
  function startFling(speed, began) {
    const flung = now => {
      if (leased()) return stopFling();
      const slowed = speed * Math.exp((began - now) / flingMilliseconds);
      scrollBy((speed - slowed) * flingMilliseconds);
      [speed, began] = [slowed, now];
      fling = Math.abs(speed) < slowestFling ? 0 : requestAnimationFrame(flung);
    };
    fling = requestAnimationFrame(flung);
  }
  function stopFling() {
    cancelAnimationFrame(fling);
    fling = 0;
  }
  const lifted = (event) => {
    if (event.type === "pointerup" && touch?.id === event.pointerId && fingers.size === 1 && !leased()) {
      const speed = flingSpeed(touch.path, event.timeStamp);
      if (Math.abs(speed) >= slowestFling) startFling(speed, event.timeStamp);
    }
    fingers.delete(event.pointerId);
    // The finger that stays scrolls on from where it is.
    const [id, finger] = fingers.entries().next().value ?? [];
    touch = finger ? { id, y: finger.y, path: [] } : null;
    if (!fingers.size) pinch = null;
  };

  // The page's view of a frame a program holding the lease draws (the desktop): two fingers zoom it,
  // from the whole frame up to four CSS pixels a frame pixel, and pan it. It is the canvas's
  // transform (gpu@0's box shares it), which framePoint reads positions through; the guest is not
  // told. Where the zoomed frame is larger than the canvas it covers it, else it is centred.
  let view = { zoom: 1, x: 0, y: 0 }, pinch = null, lastPress = null;
  // The frame's box in the canvas's own CSS pixels, as object-fit: contain lays it out.
  function frameBox() {
    const { width, height } = frameSize(), scale = Math.min(canvas.clientWidth / width, canvas.clientHeight / height);
    return { scale, left: (canvas.clientWidth - width * scale) / 2, top: (canvas.clientHeight - height * scale) / 2,
      width: width * scale, height: height * scale };
  }
  const zoomOf = zoom => { const { scale } = frameBox(); return Math.min(Math.max(zoom, 1), scale > 0 ? Math.max(1, 4 / scale) : 1); };
  function setView(zoom, x, y) {
    const box = frameBox(), along = (offset, start, length, size) => length * zoom <= size
      ? (size - length * zoom) / 2 - start * zoom : Math.min(-start * zoom, Math.max(size - (start + length) * zoom, offset));
    zoom = zoomOf(zoom);
    view = zoom === 1 ? { zoom, x: 0, y: 0 } : { zoom, x: along(x, box.left, box.width, canvas.clientWidth),
      y: along(y, box.top, box.height, canvas.clientHeight) };
    mount.style.setProperty("--dolly-frame-view", zoom === 1 ? "none" : `translate(${view.x}px, ${view.y}px) scale(${zoom})`);
  }
  // The frame's point under the fingers' midpoint stays under it as they move.
  const midpoint = () => { const [a, b] = fingers.values(); return [(a.x + b.x) / 2, (a.y + b.y) / 2]; };
  function startPinch() {
    const bounds = canvas.getBoundingClientRect(), [x, y] = midpoint(), origin = [bounds.left - view.x, bounds.top - view.y];
    pinch = { origin, span: spread(), zoom: view.zoom, at: [(x - bounds.left) / view.zoom, (y - bounds.top) / view.zoom] };
  }
  function movePinch() {
    const [x, y] = midpoint(), zoom = zoomOf(pinch.zoom * spread() / pinch.span);
    setView(zoom, x - pinch.origin[0] - pinch.at[0] * zoom, y - pinch.origin[1] - pinch.at[1] * zoom);
  }
  // A resize (the phone's keyboard opening, a turn) keeps the zoom, and the point last pressed in view.
  function keepView() {
    if (view.zoom === 1 || !lastPress) return setView(view.zoom, view.x, view.y);
    const box = frameBox(), into = (at, size) => Math.min(Math.max(at, Math.min(48, size / 4)), size - Math.min(48, size / 4)) - at;
    setView(view.zoom, view.x + into(view.x + (box.left + lastPress.x * box.scale) * view.zoom, canvas.clientWidth),
      view.y + into(view.y + (box.top + lastPress.y * box.scale) * view.zoom, canvas.clientHeight));
  }

  // The first finger down, where it landed and whether it has moved 10 CSS pixels. Lifted where
  // it landed, without a second finger, it is a tap: on the terminal the phone's keyboard opens.
  // On a frame a program holding the lease draws it is the pointer: it comes where the finger
  // landed at once, no button held (a page moving under it stops there), and its buttons once it
  // is plain what the finger does: a tap is the primary button's click where it landed, a move the
  // primary button's drag from there, and a finger held still for half a second the secondary
  // button's press. A second finger lets go of the first (its drag ends where it is) and moves the view.
  let finger = null;
  function pressFinger(button) {
    clearTimeout(finger.timer);
    finger.button = button;
    const at = { clientX: finger.x, clientY: finger.y, button };
    lastPress = framePoint(at);
    pushPointer(at, A.DOLLY_POINTER_ACTION_PRESS);
  }
  function endFinger(up, [x, y]) {
    clearTimeout(finger.timer);
    if (!leased()) {
      if (up && !finger.moved) openKeyboard();
    } else {
      if (finger.button < 0 && up) pressFinger(0);
      if (finger.button >= 0) pushPointer({ clientX: x, clientY: y, button: finger.button }, A.DOLLY_POINTER_ACTION_RELEASE);
    }
    finger = null;
  }
  // The phone's keyboard opens as the textarea takes the focus in the user's tap: Firefox opens
  // it for no focus the textarea already has, nor for one a finger's down gives.
  function openKeyboard() {
    keyboard.blur();
    keyboard.focus({ preventScroll: true });
  }
  function fingerDown(event) {
    fingers.set(event.pointerId, { x: event.clientX, y: event.clientY });
    const flung = fling !== 0;
    stopFling();
    if (fingers.size === 1) {
      // The touch that stops a fling is no tap.
      finger = { id: event.pointerId, x: event.clientX, y: event.clientY, moved: flung, button: -1,
        timer: leased() ? setTimeout(() => pressFinger(2), 500) : 0 };
      if (leased()) pushPointer(event, A.DOLLY_POINTER_ACTION_DRAG);
    } else if (finger) endFinger(false, Object.values(fingers.get(finger.id)));
    if (!leased()) {
      touch ??= { id: event.pointerId, y: event.clientY, path: [] };
      if (fingers.size === 2) span = spread();
    } else if (fingers.size === 2) startPinch();
  }
  function fingerMove(event) {
    fingers.set(event.pointerId, { x: event.clientX, y: event.clientY });
    if (finger?.id === event.pointerId && !finger.moved && Math.hypot(event.clientX - finger.x, event.clientY - finger.y) >= 10) {
      finger.moved = true;
      if (leased() && finger.button < 0) pressFinger(0);
    }
    if (leased()) {
      if (pinch && fingers.size >= 2) movePinch();
      else if (finger?.id === event.pointerId && finger.button >= 0) {
        pushPointer({ clientX: event.clientX, clientY: event.clientY, button: finger.button }, A.DOLLY_POINTER_ACTION_DRAG);
      }
    } else if (fingers.size === 2) {
      for (const now = spread(); Math.abs(now - span) >= 20; span += now > span ? 20 : -20) {
        void client.pushSyntheticKey(now > span ? "=" : "-", now > span ? "Equal" : "Minus", A.DOLLY_INPUT_MOD_CONTROL);
      }
    } else if (touch?.id === event.pointerId) {
      // The wheel is reported where the finger is, as where the mouse is.
      pushPointer(event, A.DOLLY_POINTER_ACTION_DRAG);
      scrollBy(touch.y - event.clientY);
      touch.y = event.clientY;
      touch.path.push([event.timeStamp, event.clientY]);
    }
  }
  function fingerUp(event) {
    if (finger?.id === event.pointerId) endFinger(event.type === "pointerup", [event.clientX, event.clientY]);
    lifted(event);
  }

  // A program holding the lease has every button, and one that asks the
  // terminal for the mouse, which the terminal shows by the arrow
  // (programs/ghostty/display.c), the middle and secondary too. The browser's
  // menu and middle-button actions then give way; Shift keeps them.
  const programHasMouse = event => leased() || (!event.shiftKey && canvas.style.cursor === "default");
  canvas.addEventListener("pointerdown", (event) => {
    if (!started || (event.button !== 0 && !leased() && !(event.button <= 2 && programHasMouse(event)))) return;
    if (event.isTrusted) pressed = performance.now();
    // A finger leaves the focus where it is on a frame a program draws: the bar's Keyboard opens
    // the phone's keyboard there, and a tap into a text field leaves it open.
    if (event.pointerType === "touch") {
      fingerDown(event);
      event.preventDefault();
      return;
    }
    if (relativePointerRequested()) {
      keyboard.blur();
      event.preventDefault();
      if (!event.isTrusted) return;
      if (document.pointerLockElement !== canvas) {
        // Browsers may refuse capture; the program then keeps absolute pointer input.
        try { void Promise.resolve(canvas.requestPointerLock()).catch(() => {}); } catch {}
      } else {
        pushPointer(event, A.DOLLY_POINTER_ACTION_PRESS);
      }
      return;
    }
    canvas.setPointerCapture(event.pointerId);
    if (leased()) keyboard.blur();
    else keyboard.focus({ preventScroll: true });
    if (event.button === 0) selecting = true;
    else held = event.button;
    pushPointer(event, A.DOLLY_POINTER_ACTION_PRESS);
    event.preventDefault();
  });
  canvas.addEventListener("pointermove", (event) => {
    if (document.pointerLockElement === canvas) {
      if (relativePointerRequested()) client.pushPointerMotion(event);
      event.preventDefault();
      return;
    }
    if (fingers.has(event.pointerId)) {
      fingerMove(event);
      event.preventDefault();
      return;
    }
    if (!started) return;
    // A release the page did not see, outside the window, comes before the move.
    if (selecting && !leased() && (event.buttons & 1) === 0) {
      selecting = false;
      pushPointer(event, A.DOLLY_POINTER_ACTION_RELEASE);
    }
    pushPointer(event, A.DOLLY_POINTER_ACTION_DRAG);
    if (selecting || leased()) event.preventDefault();
  });
  canvas.addEventListener("pointerup", (event) => {
    if (fingers.has(event.pointerId)) {
      fingerUp(event);
      return;
    }
    if (!started || (!leased() && !(event.button === 0 ? selecting : event.button === held))) return;
    if (event.button === 0) selecting = false;
    else held = -1;
    pushPointer(event, A.DOLLY_POINTER_ACTION_RELEASE);
    if (canvas.hasPointerCapture(event.pointerId)) {
      canvas.releasePointerCapture(event.pointerId);
    }
    event.preventDefault();
  });
  canvas.addEventListener("contextmenu", event => {
    if (programHasMouse(event)) event.preventDefault();
  });
  // A middle press may start the browser's autoscroll, and its release paste
  // X11's selection.
  for (const type of ["mousedown", "mouseup", "auxclick"]) {
    canvas.addEventListener(type, event => {
      if (event.button === 1 && programHasMouse(event)) event.preventDefault();
    });
  }
  canvas.addEventListener("pointercancel", (event) => {
    if (fingers.has(event.pointerId)) {
      fingerUp(event);
      return;
    }
    if (selecting || held >= 0) {
      selecting = false;
      held = -1;
      pushPointer(event, A.DOLLY_POINTER_ACTION_RELEASE);
    }
  });
  // A capture ends when its program stops asking, also one granted late.
  function endStaleCapture() {
    if (document.pointerLockElement === canvas && !relativePointerRequested()) document.exitPointerLock();
  }
  // A program that starts asking within a second of a press on the canvas, as the X server asks when
  // a press in a game's window starts its grab, has that press's capture: the browser still counts it
  // as the user's gesture. Only the start of a request, and not after the user ended a capture (the
  // browser's Escape) until a press captures again: Chrome takes such a capture back at once, which a
  // game reads as its focus lost (ClassiCube's menu came back over the level it had just made).
  let userEnded = false;
  function captureForPress() {
    if (!userEnded && document.pointerLockElement !== canvas && relativePointerRequested() &&
        performance.now() - pressed < 1000) {
      try { void Promise.resolve(canvas.requestPointerLock()).catch(() => {}); } catch {}
    }
  }
  document.addEventListener("pointerlockchange", () => {
    if (document.pointerLockElement === canvas) userEnded = false;
    else if (relativePointerRequested()) userEnded = true;
    selecting = false;
    post({ type: "input-capture", captured: document.pointerLockElement === canvas });
    endStaleCapture();
  });
  canvas.addEventListener("wheel", (event) => {
    if (!started) return;
    stopFling();
    // The wheel is reported where the mouse is, which no move may have said yet.
    if (document.pointerLockElement !== canvas) pushPointer(event, A.DOLLY_POINTER_ACTION_DRAG);
    post({ type: "input-scroll", delta: event.deltaY, unit: event.deltaMode });
    event.preventDefault();
  }, { passive: false });

  // What the phone's keyboard or another input method writes in the textarea, which holds the
  // text typed since the last key: each change goes to the guest as it is typed, as the
  // Backspaces and text that make the guest's line the same (autocorrect's replacements too).
  // Gboard writes each letter so, without a key event. A program holding the lease reads a
  // composition (an input method's, an emoji picker's) once it ends, as SDL's text input is
  // committed text: not its steps, nor the Backspaces between them.
  let typed = [];
  function forget() {
    keyboard.value = "";
    typed = [];
  }
  function typeChanges() {
    const now = [...keyboard.value];
    let kept = 0;
    while (kept < typed.length && kept < now.length && typed[kept] === now[kept]) kept++;
    const erased = typed.length - kept;
    typed = now;
    for (let count = 0; count < erased; count++) tapKey("Backspace", "Backspace");
    typeText(now.slice(kept).join(""));
  }
  keyboard.addEventListener("input", event => {
    if (!event.isComposing || !leased()) typeChanges();
  });
  keyboard.addEventListener("compositionend", typeChanges);
  // The terminal reads text; a program holding the lease, and the bar's Ctrl for one character, read
  // keys: each character's key on a US keyboard, as the X server reads them, or text where it has none. A
  // line break (Enter in Firefox's textarea) is the Enter key, after which the textarea starts over.
  function typeText(text) {
    let [line, ...after] = text.split("\n");
    if (ctrlDown() && line) {
      const [character] = line, [code, shiftKey] = usKeys.get(character) ?? [];
      if (code) tapKey(character, code, { shiftKey });
      line = line.slice(code ? character.length : 0);
    }
    if (line && leased()) {
      post({ type: "input-typed", records: [...line].flatMap(character => {
        const [code, shiftKey] = usKeys.get(character) ?? [];
        return code ? tap(character === "\t" ? "Tab" : character, code, { shiftKey }).map(event => ({ type: A.DOLLY_INPUT_EVENT_KEY, ...keyRecord(event) }))
          : [{ type: A.DOLLY_INPUT_EVENT_TEXT, text: character }];
      }) });
    } else if (line) post({ type: "input-text", text: line });
    if (!after.length) return;
    tapKey("Enter", "Enter");
    forget();
    typeText(after.join("\n"));
  }
  // A key pressed and let go, with Shift held around it where asked and Ctrl while the bar's
  // Ctrl is down, which it then lets go: the X server reads which keys are held.
  const tapKey = (key, code, options) => tap(key, code, options).forEach(sendKey);
  function tap(key, code, { shiftKey = false } = {}) {
    const ctrlKey = ctrlDown(), held = [...ctrlKey ? [["Control", "ControlLeft"]] : [], ...shiftKey ? [["Shift", "ShiftLeft"]] : []];
    setCtrl(false);
    const keyEvent = (type, [key, code]) => ({ type, key, code, ctrlKey, shiftKey });
    return [...held, [key, code]].map(pair => keyEvent("keydown", pair))
      .concat([[key, code], ...held.reverse()].map(pair => keyEvent("keyup", pair)));
  }
  // A module that keeps a clipboard (clipboard@0) takes each paste first and
  // says whether a program reads it from there: the program holding the lease
  // then gets the chord the user pasted with (Ctrl+V from the Paste button).
  const deliverPaste = async text => {
    const chord = pasteChord ?? { key: "v", code: "KeyV", modifiers: A.DOLLY_INPUT_MOD_CONTROL };
    pasteChord = null;
    if (!text) return;
    if (clipboardPaste?.(text) && leased()) {
      for (const action of [A.DOLLY_KEY_ACTION_PRESS, A.DOLLY_KEY_ACTION_RELEASE]) {
        void client.pushSyntheticKey(chord.key, chord.code, chord.modifiers, action);
      }
      return;
    }
    if (!await client.pushPaste(text)) showStatus("Paste not delivered: the program's input buffer is full or too small");
  };
  window.addEventListener("paste", (event) => {
    if (event.target !== keyboard && (!leased() ||
        (event.target !== document.body && event.target !== canvas))) return;
    event.preventDefault();
    void deliverPaste(event.clipboardData?.getData("text/plain") ?? "");
  });
  // The page's bar below the canvas: the buttons of the program holding the
  // touch lease (touch@0) and, beside them alone, Paste, which reads the
  // clipboard only inside the user's press of it, for a device without a paste
  // chord (a phone or a tablet): no pointer hovers, and a finger has touched
  // the page, never a mouse. A phone's stylus is a fine pointer that does not
  // hover (Chrome and Firefox on Android). A laptop with a touchscreen has its
  // touchpad and Ctrl+V: its browser reports a pointer that hovers or, where it
  // calls the laptop a tablet (as Chrome on Windows may beside a rotation
  // sensor), the touchpad moves a mouse's pointer. A zoomed frame passes under it.
  const bar = mount.appendChild(document.createElement("div"));
  bar.id = "buttons";
  bar.style.cssText = "grid-area:2/1;display:none;flex-wrap:wrap;gap:0.3rem;padding:0.25rem 0.3rem;position:relative;z-index:1;" +
    "background:var(--dolly-ui-background)";
  const button = (label, press) => {
    const node = document.createElement("button");
    node.type = "button";
    node.textContent = label;
    node.style.cssText = "padding:0.2rem 0.5rem;color:inherit;background:var(--dolly-ui-raised);border:1px solid var(--dolly-ui-accent);" +
      "font:inherit;font-size:15px;touch-action:none";
    node.addEventListener("click", press);
    return node;
  };
  // The keys that follow are the terminal's again, as after any panel's button.
  // A button that leaves the focus where it was, and the phone's keyboard open.
  const focusKeeping = (label, press) => {
    const node = button(label, press);
    node.addEventListener("pointerdown", event => event.preventDefault());
    return node;
  };
  const pasteButton = button("Paste", () => {
    keyboard.focus({ preventScroll: true });
    void navigator.clipboard.readText()
      .then(deliverPaste, () => showStatus("Paste refused: the browser did not let the page read the clipboard"));
  });
  pasteButton.id = "paste";
  // The keys a phone's keyboard lacks, on such a device while no program reads the fingers
  // itself: Esc, Tab, Ctrl, which holds for the next key (here or on the phone's keyboard), and
  // the arrows; and, while a program holds the lease, Keyboard, which opens the phone's keyboard
  // that a tap on the program's frame does not; where the program reads the fingers itself, beside
  // the buttons it shows (a phone's window manager, whose apps type), and with none, not at all.
  const ctrl = focusKeeping("Ctrl", () => setCtrl(!ctrlDown()));
  const ctrlDown = () => ctrl.ariaPressed === "true";
  function setCtrl(down) {
    ctrl.ariaPressed = String(down);
    ctrl.style.background = down ? "var(--dolly-ui-accent)" : "var(--dolly-ui-raised)";
    ctrl.style.color = down ? "var(--dolly-ui-background)" : "inherit";
  }
  const keyboardButton = focusKeeping("Keyboard", openKeyboard);
  const keys = [["Esc", "Escape", "Escape"], ["Tab", "Tab", "Tab"], ctrl, ["←", "ArrowLeft", "ArrowLeft"],
    ["↑", "ArrowUp", "ArrowUp"], ["↓", "ArrowDown", "ArrowDown"], ["→", "ArrowRight", "ArrowRight"], keyboardButton]
    .map(key => Array.isArray(key) ? focusKeeping(key[0], () => {
      tapKey(key[1], key[2]);
      forget();
    }) : key);
  setCtrl(false);
  // What other modules' page sides offer a finger (snapshot@0's Save), at the row's end: the page's, not the
  // program's, which neither asks for it nor learns of it. Not in a window smaller than the screen, whose row is the demo's.
  const own = document.createElement("span");
  own.style.display = "contents";
  const small = () => window.parent !== window && innerWidth < 0.8 * screen.width;
  const hoverless = matchMedia("not (any-hover: hover)"), watching = new AbortController();
  let programButtons = 0, touched = false, moused = false, fingersTaken = false, shown = [];
  const showBar = () => {
    const phone = hoverless.matches && touched && !moused, paste = programButtons > 0 && phone;
    pasteButton.hidden = !paste;
    // Made anew only when they are others: a press may be under way.
    const offered = phone && !small() ? pageButtons() : [];
    if (offered.length !== shown.length || offered.some(({ press }, index) => press !== shown[index].press)) {
      own.replaceChildren(...offered.map(({ label, press }) => focusKeeping(label, press)));
      shown = offered;
    }
    for (const key of keys) key.hidden = !phone || (key === keyboardButton ? !leased() || (fingersTaken && !programButtons) : fingersTaken);
    bar.style.display = programButtons || paste || (phone && !fingersTaken) || own.childElementCount ? "flex" : "none";
  };
  bar.append(pasteButton, ...keys, own);
  // A finger counts once lifted where it came down: one that only scrolls asks for no keys. The bar changes
  // after the event's own handlers: a press and its release land in one layout.
  let landed = null;
  const pointerSeen = ({ pointerType, type, clientX, clientY }) => {
    if (type === "pointerdown") landed = { clientX, clientY };
    if (pointerType === "mouse" && !moused) moused = true;
    else if (pointerType === "touch" && type === "pointerup") { // Each lift: a module may have been enabled since.
      if (landed && Math.hypot(clientX - landed.clientX, clientY - landed.clientY) < 12) touched = true;
    }
    else return;
    setTimeout(showBar);
  };
  addEventListener("resize", showBar, { signal: watching.signal });
  for (const type of ["pointerdown", "pointermove", "pointerup"]) {
    window.addEventListener(type, pointerSeen, { capture: true, passive: true, signal: watching.signal });
  }
  showBar();
  hoverless.addEventListener("change", showBar, { signal: watching.signal });
  // The browser's Back (its button, a phone's back gesture) as the key BrowserBack of the program
  // holding the lease: a press on the page while it holds it adds one history entry, which Back
  // takes again. One Back for each press, so a Back after it leaves the page as ever. In a frame the
  // history is the embedding page's, and gets no entry.
  let backEntry = false;
  window.addEventListener("pointerdown", () => {
    if (!leased() || backEntry || window.parent !== window) return;
    history.pushState(history.state, "");
    backEntry = true;
  }, { capture: true, passive: true, signal: watching.signal });
  window.addEventListener("popstate", () => {
    if (!backEntry) return;
    backEntry = false;
    if (leased()) tapKey("BrowserBack", "BrowserBack");
  }, { signal: watching.signal });

  return {
    page: {
      get inputTransport() { return started ? client : undefined; },
      submit,
      input: data => client.pushText(data),
      paste: data => client.pushPaste(data),
      key: (key, code, modifiers = 0) => client.pushSyntheticKey(key, code, modifiers),
    },
    // clipboard@0's: take(text) is called with each paste the user makes and
    // returns whether the program holding the lease reads it from the clipboard.
    pastes(take) { clipboardPaste = take; },
    // touch@0's: the holder's labels, each a button that calls press(index,
    // event); a press keeps the focus where it was.
    buttons(labels, press) {
      bar.replaceChildren(...labels.map((label, index) => focusKeeping(label, event => press(index, event))), pasteButton, ...keys, own);
      programButtons = labels.length;
      showBar();
    },
    // touch@0's: whether a program reads the fingers itself, which leaves it no use for the keys.
    fingersTaken(taken) {
      fingersTaken = taken;
      showBar();
    },
    messages: {
      // The kernel's lease and pointer request, as the Worker saw them change.
      "input-flags"(message) {
        const asked = relativePointerRequested(), wasLeased = leased();
        flags = message.flags;
        // A program taking the lease closes the phone's keyboard, which the bar's Keyboard opens
        // again; the view is the whole frame at each change.
        if (leased() !== wasLeased) {
          if (leased()) {
            keyboard.blur();
            pushSurface();
          }
          // The lease's Back entry goes with it.
          else if (backEntry) history.back();
          setView(1, 0, 0);
          showBar();
        }
        endStaleCapture();
        if (!asked) captureForPress();
      },
      "input-idle"(message) { idleThrough = message.through; },
      "input-dropped"(message) {
        document.documentElement.dataset.inputDropped = message.count;
        showStatus("Input dropped: the program is not reading it");
      },
    },
    start() { started = true; },
    dispose() {
      started = false;
      endStaleCapture();
      watching.abort();
      surfaceObserver.disconnect();
      bar.remove();
    },
  };
}

export function worker({ get, send, frameSize, expectFrame }) {
  let transport, stop, handled = 0, reported = 0;
  // Each record the page sends, in its order; `sequence` counts them.
  const record = write => message => {
    if (!transport) return false;
    const written = write(message);
    handled = message.sequence;
    expectFrame();
    return written;
  };
  // The page's canvas may still have the size of a frame before: the pointer is at the same share of the one last published.
  function pushPointer({ x, y, frame, action, event }) {
    const { width, height } = frameSize() ?? frame, placed = (at, from, to) => from > 0 && to > 0 ? at * to / from : at;
    return transport.pushPointer(placed(x, frame.width, width), placed(y, frame.height, height), action, event);
  }
  return {
    messages: {
      "input-key": record(({ key, code, modifiers, action, flags }) => transport.pushSyntheticKey(key, code, modifiers, action, flags)),
      // The interrupt key: the foreground program is interrupted if the
      // terminal lets it, and reads the key otherwise.
      "input-interrupt-key": record(({ key, code, modifiers, action, flags, interrupt }) =>
        get("runtime").terminal.interruptForeground(interrupt) || transport.pushSyntheticKey(key, code, modifiers, action, flags)),
      "input-text": record(({ text }) => transport.pushText(text)),
      "input-typed": record(({ records }) => transport.pushTyped(records)),
      "input-paste": record(({ text }) => transport.pushPaste(text)),
      "input-pointer": record(pushPointer),
      "input-scroll": record(({ delta, unit }) => transport.pushScroll(delta, unit)),
      "input-motion": record(({ movementX, movementY, position }) => {
        transport.pushPointerMotion({ movementX, movementY });
        if (position) pushPointer({ ...position, action: A.DOLLY_POINTER_ACTION_DRAG });
        transport.flushMotion(transport.eventCapacity / 2);
        return true;
      }),
      "input-focus": record(({ focused }) => transport.pushFocus(focused)),
      "input-capture": record(({ captured }) => transport.pushPointerCapture(captured)),
      "input-presence": record(({ inside }) => transport.pushPointerPresence(inside)),
      "input-surface": record(({ width, height, scale }) => transport.pushSurface(width, height, scale)),
      // A command typed at the shell, resolving to the shell's status for it.
      // The page hears of the foreground the shell left before it hears the status.
      async "input-submit"(message) {
        const runtime = get("runtime"), sequence = runtime.terminal.currentResultSequence();
        if (!record(({ text }) => transport.pushText(text))(message)) throw new Error("Dolly input mailbox is full");
        const status = await runtime.terminal.waitForResult(sequence);
        runtime.reportForeground();
        return status;
      },
    },
    // Motion the ring had no room for, and whether the ring is empty after
    // the last record the page sent.
    service() {
      if (!transport) return;
      transport.sendWaiting();
      transport.flushMotion(transport.eventCapacity / 2);
      if (handled !== reported && transport.inputIdle() && !transport.motionPending()) {
        reported = handled;
        send({ type: "input-idle", through: handled });
      }
    },
    start({ kernel, memory }) {
      const address = Number(kernel.dolly_input_mailbox_address());
      const started = transport = new InputTransport(memory.buffer, address, Number(kernel.dolly_input_paste_buffer_address()),
        { dropped: count => send({ type: "input-dropped", count }) });
      started.enable(true);
      // The page notifies the write word for a record a reader waits on: a
      // program waiting for input resumes then, not at the next service tick.
      stop = get("runtime").serviceOnNotify(started.words, started.word + A.DOLLY_INPUT_WORD_EVENT_WRITE);
      // The kernel notifies the flags word when the lease or its pointer
      // request changes; the page decides with what it was last told.
      const index = started.word + A.DOLLY_INPUT_WORD_FLAGS;
      let wasLeased = started.leased();
      const follow = () => {
        if (transport !== started) return;
        // Typed text still waiting was the former reader's, as the ring's unread records were.
        if (started.leased() !== wasLeased) started.waiting = [];
        wasLeased = started.leased();
        const seen = Atomics.load(started.words, index);
        send({ type: "input-flags", flags: seen });
        void Promise.resolve(Atomics.waitAsync(started.words, index, seen).value).then(follow);
      };
      follow();
      return {};
    },
    dispose() {
      transport?.enable(false);
      transport = undefined;
      stop?.();
    },
  };
}
