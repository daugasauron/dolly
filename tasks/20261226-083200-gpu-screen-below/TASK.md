# When a program's surface closes, the one below is not put on the page

- STATUS: OPEN
- PRIORITY: 40
- TAGS: gpu, 0.1.13

## Finding

Read, not seen. `hideSurface` (`host/gpu/worker.mjs`) tells the page that the scope below is shown,
but does not put that scope's own texture into the canvas: the page keeps the closed program's last
picture until the one below draws. cher draws everything on the FOCUS record; another program that
rests would leave the old picture standing. Of the same kind as SHOW's lost first frame (16e5ac17d).

R1 (26 December): not in 0.1.12, since it touches every program's end and nobody has seen it.

## Done when

- A test like `gpu-offscreen --once`: a program below that has drawn and draws no more, one above
  that shows itself and ends; the page then shows the first one's colour. Red before the mend, green
  after, Chrome and Firefox.
- `hideSurface` calls `display` for the scope below while the canvas is displayed.
