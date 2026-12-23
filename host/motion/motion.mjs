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

// The page listens to the device's orientation only while a program has /dev/motion open and the page is
// seen. Where the browser asks the user first (Safari), it asks at the next tap on the canvas.
export function browser({ canvas, send }) {
  let started = false, wanted = false, asked = false, allowed = false, last = 0;
  const Orientation = globalThis.DeviceOrientationEvent;
  const asks = typeof Orientation?.requestPermission === "function";
  function moved(event) {
    if (document.visibilityState !== "visible" || ![event.alpha, event.beta, event.gamma].every(Number.isFinite) ||
        event.timeStamp - last < RATE) return;
    last = event.timeStamp;
    send({ type: "motion-turn", turn: turn(event, screen.orientation?.angle ?? 0) });
  }
  function follow() {
    window.removeEventListener("deviceorientation", moved);
    if (started && wanted && (allowed || !asks)) window.addEventListener("deviceorientation", moved);
  }
  async function tapped() {
    if (!started || !wanted || !asks || asked) return;
    asked = true;
    allowed = await Orientation.requestPermission().catch(() => "denied") === "granted";
    follow();
  }
  canvas.addEventListener("click", tapped);
  return {
    messages: { "motion-lease"(message) { wanted = message.lease !== 0; follow(); } },
    start() { started = Orientation !== undefined; follow(); },
    dispose() {
      started = false;
      follow();
      canvas.removeEventListener("click", tapped);
    },
  };
}

// The Worker's end of the mailbox.
export function worker({ get, send }) {
  let words, at = 0, reported = 0;
  return {
    messages: {
      "motion-turn"({ turn }) {
        if (!words || !Atomics.load(words, at + M.DOLLY_MOTION_WORD_LEASE)) return;
        turn.forEach((value, axis) => Atomics.store(words, at + M.DOLLY_MOTION_WORD_TURN + axis, value));
        Atomics.add(words, at + M.DOLLY_MOTION_WORD_COUNT, 1);
        Atomics.notify(words, at + M.DOLLY_MOTION_WORD_COUNT);
      },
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
      Atomics.store(words, at + M.DOLLY_MOTION_WORD_ENABLED, 1);
      this.stop = get("runtime").serviceOnNotify(words, at + M.DOLLY_MOTION_WORD_COUNT);
      return {};
    },
    dispose() {
      if (words) Atomics.store(words, at + M.DOLLY_MOTION_WORD_ENABLED, 0);
      words = undefined;
      this.stop?.();
    },
  };
}
