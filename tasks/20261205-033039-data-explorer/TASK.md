# A Dolly-native interactive Python environment for data exploration: a demo image and an amy package, small on purpose

- STATUS: OPEN
- PRIORITY: 220
- TAGS: demo,python,packages,0.1.10

The owner, 5 December 2026: "create one 'jupyter like' image. It should not BE jupyter, it should be
a dolly native interactive python environment for data exploration. I want this as a demo image
and an amy package (so it can be installed in the desktop). Use a fable agent to think this through
properly and design a useful small scope. I don't want it to grow like jupyter did and becomes a
full IDE, I want it to be useful for research and exploration (pandas, matplotlib) etc." In the
scope of 0.1.10. Then: "the main thing you missed is being able to install other packages from pip
[...] One 'advantage' of dolly is that we never have to care about virtual environments etc or
security stuff, should make things easier."

Done when:
- the design's v1 stories pass in browser tests in Chrome and Firefox, on its own page and on the
  desktop, installed there with amy;
- a package pip installs from PyPI imports and runs in the same session, with no virtual
  environment;
- the design's non-goals are written down in its README, so that it stays small.

## State, 5 December 2026

A Fable design (read-only) is under way. It covers the interaction model, where Python runs,
DataFrame and matplotlib output, files and sessions, the toolkit and look, packaging, a ranked v1
scope with non-goals, tests and steps. An Opus subagent implements from that design.
