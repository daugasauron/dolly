# cyndi's small things seen on camera: the pip header, ssl warnings, :w feedback, a lasting download message

- STATUS: OPEN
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
