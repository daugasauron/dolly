# On a phone without WebGPU the "No GPU" note takes swipes and cannot be closed

- STATUS: OPEN
- PRIORITY: 40
- TAGS: page,phone

- The note lies over the bottom right for 10 seconds and returns when another program finds no GPU. A swipe that starts on its link does
  nothing; a tap opens the help page in a new tab. By touch it cannot be closed, only with Ctrl+Shift+F. Every version has this.
- Not for 0.1.12. A page-side change: a close button of touch size, or a link that lets swipes through; no image rebuilds.
- 25 December: `next/gpu-line` gives the note a button of touch size and lets touches through its text; its link still takes them. State in
  `20261224-145527-gpu-note-over-buttons-on-a-phone`.
