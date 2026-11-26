# Input

Keys, the pointer, the wheel, window focus, IME text and paste reach Wasm as
bounded records in one ring ([`host/input/dolly-input-0.wat`](../host/input/dolly-input-0.wat),
[`input.h`](../host/input/input.h), [`input.mjs`](../host/input/input.mjs)).
The page copies ordinary DOM event data and sends it to the runtime Worker,
which writes the records; what a record means is decided in Wasm. An image gets records only if it declares `REQUIRES HOST input@0`.

```mermaid
flowchart LR
  page["Page: keys, pointer, wheel, focus, text, paste"] -- "128-byte records" --> ring["Kernel input ring"]
  ring -- "no lease" --> decoder["Terminal decoder: bytes for stdin, selection, scrollback"]
  ring -- "input lease" --> app["Foreground process: dolly_input_next_event"]
```

## Who reads the ring

- Without a lease the terminal does. Keys, text and paste go through the
  decoder that the display library registered
  ([display](display.md#terminal)) and become the bytes the foreground program
  reads from its terminal. Pointer and scroll records are the terminal's,
  handled ahead of unread keys on the display's tick: reports for a program
  that asked for the mouse, else selection and scrollback
  ([display](display.md#terminal)). The page sends the primary button, every
  move of the pointer and the wheel, and while the terminal shows the arrow,
  a program asking for the mouse, the middle and secondary buttons too: the
  browser's menu and the middle button's actions then give way, unless
  Shift is held. Other buttons reach only a program holding the lease. A finger's drag is sent as scroll records at the
  finger's position, so it scrolls where a mouse's drag selects.
  Two fingers moving apart or together are sent as the keys Ctrl+= and
  Ctrl+-, a font size for each 20 CSS px.
- A phone or a tablet has no paste chord, nor does a phone's stylus, which
  its browser reports as a fine pointer that does not hover. Where no pointer
  hovers and a finger, never a mouse, has touched the page, the page shows its
  own Paste button beside the buttons a program shows in the bar below the
  terminal (`dolly_touch_buttons`), and nowhere else: it reads the clipboard
  only inside the user's press of it and delivers the text as a paste, to the
  terminal or to a program holding the lease. A laptop with a touchscreen
  shows none: its browser reports the touchpad as a pointer that hovers, or,
  where it calls the laptop a tablet (Chrome on Windows may), the touchpad
  moves a mouse's pointer.
- `dolly_input_acquire` gives the foreground process or a descendant the
  lease, one at a time. It then reads every record with
  `dolly_input_next_event`, and the terminal reads none. The page sends it
  every button, pointer presence and a paste as text records, and a
  `SURFACE` record with the canvas's size in device pixels whenever the page
  resizes the canvas.
- A descendant of the lessee takes the lease over it, as the display lease
  does: the lessee's reads wait as if no record came, and when the
  descendant's lease ends it reads again, a focus record first. Records
  published during a lease are its owner's alone.
- Release, exit or forced termination ends the lease; records the program had
  not read are dropped. So are the unread keys of a foreground program that
  ends without a lease, while the terminal keeps its pointer and scroll
  records.
- The display and input leases are independent
  ([graphics processes](display.md#graphics-processes)).
- Pointer lock: `dolly_input_set_pointer_relative` asks for relative motion.
  The page captures the pointer only on a user's press on the canvas while the
  lessee asks, or when the lessee asks in answer to such a press, within a
  second of it, as the X server does when a press in a game's window starts the
  game's grab. It ends the capture on Escape, release or exit.

## The ring

- The ring in Wasm memory is the only queue of input; neither the page nor
  the Worker holds a record back. Pointer motion is a sample: relative deltas
  add up and the newest position wins. The page sends the first move after a
  frame without motion at once, then one sample at each animation frame while
  it moves. The Worker writes it while half the ring is free, so it never
  takes a key's slot and a program that does not read delays it without
  losing it.
- Any other record needs a free slot. One that finds none is lost: the Worker
  counts it and writes one `DROPPED` record into the slot it keeps for that,
  where the first lost record would have been, and the page shows the count in
  `data-input-dropped` on `<html>` and in its status line. A program that reads
  it lets go of the keys and buttons it holds: a release may be among the lost.
- The Worker notifies the kernel's readers of each record one waits on (all
  under a lease; keys, text, paste and focus for the terminal), so the reader
  resumes then, not at the next 16 ms tick.

## Touch

`touch@0` gives a program the fingers on a touchscreen: every finger that is
down, each with an id from its down to its up or cancel, and buttons of its
own on the page
([`host/touch/dolly-touch-0.wat`](../host/touch/dolly-touch-0.wat),
[`touch.h`](../host/touch/touch.h), [`touch.mjs`](../host/touch/touch.mjs)).
What fingers mean, a tap, a drag or two of them moving apart, is the
program's to decide.

- A record is one finger at one moment: its id, its phase (down, move, up,
  cancel), its position in the frame's pixels as a pointer record's, the
  browser's pressure in thousandths and the event's time in milliseconds. At
  most ten fingers are down at once.
- `dolly_touch_acquire` gives the foreground process or a descendant the
  lease, one at a time, as for input. `dolly_touch_read` returns up to 64
  records and waits for the first. While a program holds the lease every
  finger that goes down on the canvas is its record and none is the pointer,
  also for a program holding the input lease; a finger already down stays the
  pointer's until it lifts. Without a holder a finger scrolls the terminal and
  two change its font, as above.
- The ring holds 512 records and is the only queue. The Worker writes every
  move the browser reports, coalesced ones included, while more than 20
  records are free, and a down only while the ring keeps room for it and the
  end of every finger that is down: a delivered finger's up or cancel is never
  lost. What is not written, a move without room, an eleventh finger or one
  whose down found no room, is counted in the next record's `dropped`.
- `dolly_touch_buttons` shows up to 12 labels as the holder's buttons in the
  page's bar below the terminal, before Paste, drawn as Paste is; each call
  replaces the ones before. A press of one is a record of phase `PRESS` whose
  id is the button's index. A press of buttons the holder has since replaced
  is not read, and the buttons go with the lease.
- A program at the terminal gets the terminal's frame and finds a cell by
  the cell size the terminal reports (`CSI 16 t`). The terminal's padding,
  12 by 10 CSS pixels, is not reported: a cell found so is the finger's or
  the one right of or below it.
- Release, exit or forced termination ends the lease; unread records are
  dropped. `nena` may switch the module; a holder's read then returns
  `ENOSYS`.
- C SDK: `<dolly/touch.h>` and `libdolly-touch.a`, from the `libdolly-touch`
  package; calling it stamps `touch@0` into the executable.

## Clipboard

`clipboard@0` is the page's clipboard, as text a program reads and writes
([`host/clipboard/dolly-clipboard-0.wat`](../host/clipboard/dolly-clipboard-0.wat),
[`clipboard.h`](../host/clipboard/clipboard.h), [`clipboard.mjs`](../host/clipboard/clipboard.mjs)).
The kernel keeps its text, 256 KiB at most.

- `dolly_clipboard_acquire` gives the foreground process or a descendant the
  clipboard; a descendant takes it over, as the input lease nests, and the
  holder has it back when the descendant's ends. The newest holder writes it
  (`dolly_clipboard_write`) and reads it (`dolly_clipboard_read`); exit
  releases it, and its text stays.
- A write is offered to the browser's clipboard only while the page has the
  focus and the user's activation, a key press or a click on the page moments
  before: the copy's own Ctrl+C or menu click gives it. Otherwise the text
  stays the clipboard's in Dolly, and the page marks it
  (`data-clipboard-copy="inactive"` on `<html>`).
- Every paste the user makes into the page is written into the clipboard.
  While a program holds the clipboard and the input lease, the paste reaches
  it as the keys of the chord the user pasted with (Ctrl+V, Cmd+V or
  Shift+Insert, Ctrl+V from the Paste button) instead of text records, and
  the program reads the text from the clipboard, as its own paste does on a
  desktop. Without a holder a paste reaches the program or the terminal as
  above.
- The page never reads the browser's clipboard by itself: a program reads
  what was pasted into the page or copied in Dolly last.
- C SDK: `<dolly/clipboard.h>` and `libdolly-clipboard.a`, from the
  `libdolly-clipboard` package; calling it stamps `clipboard@0` into the
  executable.
- `clip`, the `clip` package's command, copies its standard input to the
  clipboard: the end of a pipeline, or tmux's copy mode
  (`bind -T copy-mode-vi y send -X copy-pipe-and-cancel clip`), whose job
  descends from the foreground command when that started tmux's server.

## Images without one of the two

- `display@0` without `input@0`: the terminal shows output and reads no key,
  a program that links the input client is refused before it runs, and the
  lease itself is `ENOSYS` wherever no page listens, a build included.
- `input@0` without `display@0`: a program that takes the lease reads keys,
  text, focus and paste. There is no canvas, so no pointer records, and no
  decoder, so a terminal read returns nothing and unread records stay queued.
