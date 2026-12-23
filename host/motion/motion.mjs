import * as M from "./abi.mjs";

const RATE = 1000 / 60 - 1;  // Milliseconds between two turns at least.
const half = degrees => degrees * Math.PI / 360;
const times = ([a, b, c, d], [x, y, z, w]) => [
  d * x + a * w + b * z - c * y, d * y - a * z + b * w + c * x, d * z + a * y - b * x + c * w, d * w - a * x - b * y - c * z];

// The turn from the screen's axes to the room's, y up, of a deviceorientation event's angles (degrees)
// on a screen rotated by `rotated` degrees, in thousandths.
export function turn({ alpha, beta, gamma }, rotated) {
  const about = (axis, angle) => [0, 0, 0].map((_, index) => index === axis ? Math.sin(angle) : 0).concat(Math.cos(angle));
  // The event's room has z up: a quarter turn about x stands its y axis up.
  const held = times(times(about(2, half(alpha)), about(0, half(beta))), about(1, half(gamma)));
  const upright = times(about(0, half(-90)), times(held, about(2, half(-rotated))));
  return upright.map(value => Math.round(value * 1000));
}

// The page's question, in a row of its own under its bar: a program's frame never covers it, and a tap
// already on its way when it came answers nothing. answered(allowed) is called inside the user's click.
function question(mount, answered) {
  const row = mount.appendChild(document.createElement("div")), came = performance.now();
  row.id = "motion-question";
  row.setAttribute("role", "alertdialog");
  row.style.cssText = "grid-area:3/1;display:flex;flex-wrap:wrap;align-items:center;gap:0.4rem;padding:0.4rem;font-size:15px;" +
    "color:var(--dolly-ui-color);background:var(--dolly-ui-background);border-top:1px solid var(--dolly-ui-accent)";
  row.append("A program asks how you hold this device.");
  for (const [label, allowed] of [["Allow", true], ["No", false]]) {
    const button = Object.assign(document.createElement("button"), { type: "button", textContent: label });
    button.style.cssText = "padding:0.2rem 0.9rem;color:inherit;font:inherit;background:var(--dolly-ui-raised);border:1px solid var(--dolly-ui-accent)";
    button.addEventListener("pointerdown", event => event.preventDefault());  // The focus stays where it is.
    button.addEventListener("click", () => { if (performance.now() - came > 500) { row.remove(); answered(allowed); } });
    row.append(button);
  }
  return row;
}

// The page listens to the device's orientation only while a program has /dev/motion open, the page is
// seen and its user has said yes, asked once a page when a program first opens the file.
export function browser({ mount, send }) {
  const Orientation = globalThis.DeviceOrientationEvent;
  // A desktop has the event and no sensor: it is not asked, and an open there is ENODEV.
  const device = Orientation !== undefined && navigator.maxTouchPoints > 0;
  let started = false, wanted = false, consent, asking, last = 0;
  function moved(event) {
    if (![event.alpha, event.beta, event.gamma].every(Number.isFinite) || event.timeStamp - last < RATE) return;
    last = event.timeStamp;
    send({ type: "motion-turn", turn: turn(event, screen.orientation?.angle ?? 0) });
  }
  async function answered(allowed) {
    asking = undefined;
    // Safari's own prompt, which it shows only inside a click.
    if (allowed && Orientation.requestPermission) {
      allowed = await Orientation.requestPermission().catch(() => "denied") === "granted";
    }
    consent = allowed;
    if (!consent) send({ type: "motion-refused" });
    follow();
  }
  function follow() {
    window.removeEventListener("deviceorientation", moved);
    const wants = started && device && wanted;
    if (wants && consent && document.visibilityState === "visible") window.addEventListener("deviceorientation", moved);
    if (wants && consent === undefined) asking ??= question(mount, answered);
    else if (!wants && asking?.isConnected) {
      asking.remove();
      asking = undefined;
    }
  }
  document.addEventListener("visibilitychange", follow);
  return {
    configuration: { device },
    messages: { "motion-lease"({ lease }) { wanted = lease !== 0; follow(); } },
    start() { started = true; },
    dispose() {
      started = false;
      follow();
      document.removeEventListener("visibilitychange", follow);
    },
  };
}

// The Worker's end of the mailbox.
export function worker({ get, send, configuration }) {
  let words, at = 0, reported = 0;
  // A reader that waits looks again when the count changes.
  function counted() {
    Atomics.add(words, at + M.DOLLY_MOTION_WORD_COUNT, 1);
    Atomics.notify(words, at + M.DOLLY_MOTION_WORD_COUNT);
  }
  // No turn comes any more: a reader is at the file's end, and a later open is ENODEV.
  function close() {
    if (!words) return;
    Atomics.store(words, at + M.DOLLY_MOTION_WORD_ENABLED, 0);
    counted();
  }
  return {
    messages: {
      "motion-turn"({ turn }) {
        if (!words || !Atomics.load(words, at + M.DOLLY_MOTION_WORD_LEASE)) return;
        turn.forEach((value, axis) => Atomics.store(words, at + M.DOLLY_MOTION_WORD_TURN + axis, value));
        counted();
      },
      "motion-refused": close,
    },
    service() {
      const lease = words ? Atomics.load(words, at + M.DOLLY_MOTION_WORD_LEASE) : 0;
      if (lease !== reported) send({ type: "motion-lease", lease: reported = lease });
    },
    start({ kernel, memory }) {
      const address = Number(kernel.dolly_motion_mailbox_address());
      if (!Number.isSafeInteger(address) || address <= 0 || address % 4 !== 0 || address > memory.buffer.byteLength - 32) {
        throw new Error("Dolly supplied an invalid motion mailbox");
      }
      words = new Int32Array(memory.buffer);
      at = address / 4;
      Atomics.store(words, at + M.DOLLY_MOTION_WORD_ENABLED, configuration.device ? 1 : 0);
      this.stop = get("runtime").serviceOnNotify(words, at + M.DOLLY_MOTION_WORD_COUNT);
      return {};
    },
    dispose() {
      close();
      words = undefined;
      this.stop?.();
    },
  };
}
