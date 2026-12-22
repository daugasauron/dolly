# Slopyard

A physics sandbox: build walkers, boats, cranes and aircraft from boxes and servo
joints, program them in Lua, and let an embedded Pi agent learn to drive them in
a shared coastal scrapyard where two teams compete to deliver cargo.

## Images

- `slopyard`: Build machines, haul cargo and compete in a scrapyard. Requires WebGPU.
- `slopyard-game`: the game the `slopyard` image opens, with the sources it reads when it runs.
- `slopyard-build`: where Slopyard's tests compile, with the game and its sources.
- `slopyard-box3d`: Box3D with its SIMD paths and pthreads, as Slopyard links it.
- `gamedev-sdk`: the `raylib`, `box3d` and `transfer` packages and Box3D's sources.
- `raylib`: raylib 6.2 with its software renderer and a Dolly platform backend.
- `box3d`: libbox3d, the Box3D physics library.
- `lua5.5`: Lua 5.5: `lua5.5`, `luac5.5` and its library, beside Lua 5.1.

`raylib`'s Dolly platform: `InitWindow` shows the frames through `display@0`, keys, text and the
pointer come from `input@0`, and `GetTime` runs. A hidden window, or a program holding the display
itself (`<dolly/raylib.h>`), renders to memory.

Open `/slopyard/`; build with `npm run image -- slopyard`. Slopyard needs
`threads@0` and a WebGPU adapter.

## Use

- The workshop opens with Starter Car. Place boxes, hinges, pistons, wheels,
  turntables, thrusters, winches, magnets and Eyes; Enter tests, Escape returns,
  Ctrl-Z undoes, World enters the shared map. Driving uses WASD, E and Q for the
  magnet, Backslash for the Eyes camera.
- Design library and Workshop Export/Import keep blueprints with their optional
  Lua controller; World Export/Import saves the whole population.
- The Pi panel (Tab) runs an agent inside the game process whose tools build,
  observe, hold joints, run trials and install Lua controllers. Connect it with a
  [local Codex relay](#local-codex-relay); its state lives in
  `/workspace/slopyard-agent`.
- The world autosaves to `/workspace/slopyard-world.lua`; save a Dolly session to
  keep it across reloads.

## Local Codex relay

[`codex-relay.mjs`](codex-relay.mjs) lets the game's agent use your native Codex login. It runs on
your computer, outside the browser:

```sh
node demos/slopyard/codex-relay.mjs 9002 http://127.0.0.1:9000   # port, then Dolly page origins
```

It prints the path of a temporary Pi `models.json` to upload in the game; never upload the native
`~/.codex/auth.json`, which only the relay reads. It answers on loopback alone, to those origins and
its own random capability ([`local-relay.mjs`](local-relay.mjs)): whoever holds that can spend the
account's quota until the relay stops.

## How it works

- Box3D runs real 3D physics at 60 Hz with a SIMD, pthread build compiled in
  Dolly; a WGSL renderer draws boxes, water and shadows through `gpu@0`; raylib
  draws the editor panels in software.
- Controllers run at 20 Hz by default in separate Lua 5.5 states with no I/O.
- Buoyancy samples each block's volume; it is not a fluid simulation.
- Key files: [`prepare-slopyard.mjs`](prepare-slopyard.mjs), which writes the `slopyard`, `slopyard-game`,
  `slopyard-box3d` and `slopyard-build` recipes, [`Dollyfile-gamedev-sdk`](Dollyfile-gamedev-sdk),
  [`src/main.c`](src/main.c),
  [`src/pi.mjs`](src/pi.mjs), catalog programs in [`src/programs/`](src/programs/);
  tests in [`test/`](test/).

## Limits

- An unfinished experiment.
- Winch cables do not collide with terrain.
- Walking after rescue and repeated combat rounds are incomplete.

Test: `node demos/slopyard/test/slopyard-browser.mjs` with `DISPLAY` set plays the game in a GPU
window; `npm run test:demos -- slopyard` checks its world and its packages without one
([`test/`](test/)).
