# The desktop's app menu: a Pi extensions category, with Pi Desktop under it

- STATUS: CLOSED
- PRIORITY: 150
- TAGS: ui,pi,0.1.10

The owner, 5 December 2026: "it's weird to have pi/pi-desktop, I want a new category - pi
extensions - and pi desktop should be under there."

Today `/usr/share/amy-categories/categories` (`demos/desktop/Dollyfile-amy-categories`) lists Pi and
Pi Desktop side by side under Agents, with Codex. Pi Desktop is not a second agent: it is Pi's
`desktop.js` extension and the `x11-shot` tool it runs (`demos/pi/Dollyfile-pi-desktop`).

That file is the only list of the two: amy-gui reads it (`demos/desktop/amy-gui/amy-gui.zig`), and
the site's menus do not name either.

Done when the desktop's menu has a Pi extensions category holding Pi Desktop and Agents keeps Pi
and Codex, on main with round 6's images.

## State, 5 December 2026

`fix/pi-extensions` (`e85df3ec0`): the category, after Agents (nine categories, which the category
apps test still reaches: five rows from the top, five from the end). Merged into round 6
(`3ff53cc9d`, restarted 10:05); closes when round 6 passes and main takes it.

## Closed, 9 December 2026

In v0.1.10 (`e85df3ec0`): `demos/desktop/Dollyfile-amy-categories` has the Pi extensions category
with Pi Desktop, and Agents keeps Pi and Codex. Round 10o (`b08125a3f`, the release's round)
passed `desktop-category-apps-browser.mjs` in both browsers.
