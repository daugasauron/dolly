(module
  ;; The browser's time zone, by its IANA name ("Europe/Paris"): what the
  ;; runtime host hands over, once, before the image is restored, as it gives
  ;; every image the clocks. The kernel makes it TZ of the environment every
  ;; process starts from, which an image's own environment may replace; libc
  ;; reads the zone's rules from the image's /usr/share/zoneinfo (the tzdata
  ;; package), and shows UTC for a name it has no rules for. No offset, locale
  ;; or rule comes from the host, and no process calls these exports. A host
  ;; that hands over nothing leaves no TZ: UTC.

  ;; Where the host writes the name, in kernel memory: at most this many bytes
  ;; of letters, digits, "_", "+", "-" and "/".
  (global (export "DOLLY_TIMEZONE_NAME_BYTES") i32 (i32.const 64))
  (func (export "dolly_timezone_name_address") (result i64)
    i64.const 0)
  ;; TZ becomes the first `length` bytes there: zero, -EINVAL for a length or
  ;; a byte outside those, -ENOMEM.
  (func (export "dolly_timezone_set") (param i64) (result i32)
    i32.const 0)
)
