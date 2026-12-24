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

// The page's answer, for its life: a module switched off and on (nena@0) asks no second time. A sensor that
// gives nothing within SENSOR milliseconds of listening is none, and that is a no.
let consent, sensed = false;
const SENSOR = 3000;

// The page listens to the device's orientation only while a program has /dev/motion open, the page is
// seen and its user has said yes, asked when a program first opens the file.
export function browser({ question, send }) {
  const Orientation = globalThis.DeviceOrientationEvent;
  // A desktop has the event and no sensor: it is not asked, and an open there is ENODEV.
  const device = Orientation !== undefined && navigator.maxTouchPoints > 0;
  let started = false, wanted = false, asking, prompting = false, last = 0, waiting;
  function moved(event) {
    if (![event.alpha, event.beta, event.gamma].every(Number.isFinite) || event.timeStamp - last < RATE) return;
    last = event.timeStamp;
    sensed = true;
    clearTimeout(waiting);
    send({ type: "motion-turn", turn: turn(event, screen.orientation?.angle ?? 0) });
  }
  function decide(allowed) {
    consent = allowed;
    if (!consent) send({ type: "motion-refused" });
    follow();
  }
  async function answered(allowed) {
    asking = undefined;
    if (allowed && Orientation.requestPermission) {
      // Safari's own prompt, which it shows only inside a click; the page asks nothing while it is open.
      prompting = true;
      allowed = await Orientation.requestPermission().catch(() => "denied") === "granted";
      prompting = false;
    }
    decide(allowed);
  }
  function follow() {
    window.removeEventListener("deviceorientation", moved);
    clearTimeout(waiting);
    const wants = started && device && wanted;
    if (wants && consent && document.visibilityState === "visible") {
      window.addEventListener("deviceorientation", moved);
      if (!sensed) waiting = setTimeout(decide, SENSOR, false);
    }
    if (wants && consent === undefined && !prompting) {
      asking ??= question("motion", "A program asks how you hold this device.", answered);
    } else if (!wants) {
      asking?.withdraw();
      asking = undefined;
    }
  }
  document.addEventListener("visibilitychange", follow);
  return {
    configuration: { device: device && consent !== false },
    messages: { "motion-lease"({ lease }) { wanted = lease !== 0; follow(); } },
    claimsKey: event => asking?.holds(event) ?? false,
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
