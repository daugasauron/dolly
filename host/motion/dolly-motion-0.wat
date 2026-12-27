(module
  ;; How the device is held in the room, for a program that shows its screen as a hole into one. No
  ;; callable host import and no process operation: the page writes the newest turn, the kernel gives
  ;; it as lines of /dev/motion. No acceleration, no turning rate, no compass: the turn alone, rounded
  ;; to thousandths, at most sixty a second, only while a program has the file open and the page is seen.
  (import "env" "memory" (memory i64 1024 262144 shared))

  ;; Eight atomic little-endian 32-bit words. The kernel writes the first alone: nonzero while a
  ;; program has /dev/motion open. The page writes the others: 1 while a turn may come (0, where there
  ;; is no sensor or the user said no: an open is ENODEV and a read the file's end); the count of turns
  ;; given, written last; and the turn, a unit quaternion x, y, z, w in thousandths, from the screen's
  ;; own axes (x right, y up, z out of it, as the screen is rotated now) to axes fixed in the room,
  ;; y up. Which way they face about the vertical is the browser's.
  (global (export "DOLLY_MOTION_WORD_LEASE") i32 (i32.const 0))
  (global (export "DOLLY_MOTION_WORD_ENABLED") i32 (i32.const 1))
  (global (export "DOLLY_MOTION_WORD_COUNT") i32 (i32.const 2))
  (global (export "DOLLY_MOTION_WORD_TURN") i32 (i32.const 4))
  (func (export "dolly_motion_mailbox_address") (result i64)
    i64.const 0)
)
