# A wheel event does not say which keys are held

- STATUS: OPEN
- PRIORITY: 40
- TAGS: input,host-module

- `pushScroll` in `host/input/input.mjs` sends no modifiers, so a program cannot tell Ctrl and the wheel from the wheel. Found in Ladybird,
  where zooming that way never worked; `swarm/web-pointer` now remembers the keys of the last key or pointer event.
- Look first how other records carry modifiers, and whether the scroll record has room without a new version of the module. The page side
  rebuilds nothing, but it is the contract every program builds against, so it goes with other changes of `input`.
