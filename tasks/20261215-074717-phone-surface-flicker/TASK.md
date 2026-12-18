# Phone: the app's surface alternates by one CSS pixel at each app switch (Android Chrome)

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: phone,window-system,page

On the emulated Android phone (Android 17 AVD, Chrome 145, DPR 2.625), the phone shell's SURFACE
refits about a dozen times a minute: width and height grow together (411×463 to 412×464) for
130-150 ms at each app switch. The page is 1080/2.625 = 411.43 CSS px wide, so a 0.02% change of
Android Chrome's page scale during the gesture crosses clientWidth's rounding. Dolly's layout sizes
nothing from content, and a desktop Chrome repro at exactly 411 px (DPR 2.625, mobile, touch) made no
resize in 12 switches (lane B, window-system task; work/evidence-2026-12-15/window-system/
surface-repro.mjs). Unconfirmed on a device.

Options, both page-side: pin the scale in terminal.html's viewport (disables pinch zoom), or debounce
SURFACE (delays real resizes). The owner, 15 December: "leave it for now, keep the tatr task open."

## Closed (18 December 2026, 18:59)

Not done: left by the owner (15 December); reopen with cher's phone sketch if it shows there.
