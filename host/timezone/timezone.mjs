import { DOLLY_TIMEZONE_NAME_BYTES } from "./abi.mjs";

// timezone@0: the browser's time zone name, handed to the kernel once, before
// the image is restored (dolly-timezone-0.wat). The name is the browser's own
// answer, an IANA zone's: components of letters, digits, "_", "+" and "-"
// between slashes. Anything else, or a browser without an answer, hands over
// nothing, and the session's clock stays UTC.
const zoneName = /^[A-Za-z0-9_+-]+(?:\/[A-Za-z0-9_+-]+)*$/;

export function worker() {
  return {
    start({ kernel, memory }) {
      const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
      if (typeof zone !== "string" || zone.length > DOLLY_TIMEZONE_NAME_BYTES || !zoneName.test(zone)) return;
      const bytes = new Uint8Array(memory.buffer, Number(kernel.dolly_timezone_name_address()), DOLLY_TIMEZONE_NAME_BYTES);
      bytes.set(new TextEncoder().encode(zone));
      if (kernel.dolly_timezone_set(BigInt(zone.length)) !== 0) throw new Error("Dolly refused the browser's time zone name");
    },
  };
}
