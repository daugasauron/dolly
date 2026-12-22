# Seven Kingdoms

Seven Kingdoms: Ancient Adversaries 2.15.7, a real-time strategy game, compiled in Dolly over SDL2
from upstream's unchanged source.

## Images

- `seven-kingdoms`: Seven Kingdoms, alone against the computer: an X window, or the page.

`amy install seven-kingdoms` adds the game; the front page and the desktop have it as a tile.
`seven-kingdoms -win` starts it.

[`Makefile`](Makefile) compiles it with [`config.h`](config.h); [`OAUDIO.h`](OAUDIO.h) is a sound
class that plays nothing.

## Limits

- No sound, no multiplayer.

Test: `npm run test:demos -- rts` ([`test/`](test/)).
