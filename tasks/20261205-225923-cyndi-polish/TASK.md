# cyndi's small things seen on camera: the pip header, ssl warnings, :w feedback, a lasting download message

- STATUS: CLOSED
- PRIORITY: 130
- TAGS: demo,python

Seen recording cyndi's demo video on 6 December 2026 (work/videos-2026-12-06/cyndi.mp4, README
there), on feat/cyndi 0a584af8c, which is in 0.1.10's round 8. Each is small. They come after the
release because round 8 had started.

- The pip block's header in the transcript reads "pip pip install calplot": the command's own
  `pip` is printed after the block's label.
- Every install starts with two pip warnings that Python has no `ssl` module. They are true, since
  HTTPS goes through the page's broker and not Python's ssl, but read as an error. Either pip's
  configuration says so (`/etc/pip.conf`), or the transcript shows one line explaining it.
- `:w` in vim mode gives no feedback in the status line. The file only stops showing as edited.
  It should say "written" as vim does.
- "download: requested figure-5-10.png" stays in the status line until something else replaces
  it. It should fade, or clear on the next action.

Done when each is fixed, with the test checking the pip header and the `:w` message, in Chrome and
Firefox.

## State, 6 December 2026

Fixed on `feat/cyndi-agent` (`ed06190c8`), seen in a session on 9082 (`build/cyndi/dev/polish-*.png`
in `work/nina`):
- the block's title is "install ARGUMENTS" under its label, "pip": "pip install humanize";
- pip's two warnings become one line, "pip: this Python has no ssl module; its HTTPS goes through
  the page's broker" (the kernel replaces them as pip prints them; pip's configuration can quiet
  the truststore warning only); kernel-check.py checks it;
- `:w` says `"FILE" written` in the status line;
- the status line's message goes after eight seconds, download's too.

The test of the header and of `:w`'s message is the console's in `cyndi-browser.mjs` (the cyndi
command writes them to files a cell checks): it runs once images of these recipes exist.

## Closed, 9 December 2026, not done

Closed in the triage of 9 December 2026 without being done: the owner asked for no open tasks, "doesn't mean all of them have to be done". Last worked on 6 December. Small polish; cyndi's console defects (tasks/20261207-140128-cyndi-console-pi) come first.
