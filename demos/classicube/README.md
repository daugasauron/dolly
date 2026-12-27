# ClassiCube

ClassiCube, a block world to explore and build in, compiled in Dolly over SDL2.

## Images

- `classicube-game`: ClassiCube over Dolly's SDL2: an X window, or the page.

`amy install classicube-game` adds the game, `classicube`; the front page and the desktop have it as a
tile. `classicube --singleplayer` opens a world of its own. Click the world to capture the mouse:
WASD moves, Space jumps, clicks break and place, B opens the inventory, Escape releases the mouse.

## How it works

[`Dollyfile-classicube-game`](Dollyfile-classicube-game) compiles pinned upstream C with
[`config.h`](config.h) and three small ports: [`platform.c`](platform.c), [`logger.c`](logger.c) and
[`http.c`](http.c).

## Limits

- Single player: no sockets, skins, web texture packs or sound.
- Block textures are Dolly's own procedural tiles ([`textures.mjs`](textures.mjs));
  upstream's default pack names no licence, so it is not shipped.

Test: `npm run test:demos -- classicube` ([`test/`](test/)).
