**Lack:** the first chart of a session waits for Matplotlib's list of fonts, made anew in every tab: 34 s (third stranger, 25 December, PC busy), later ones 15 s.

- STATUS: CLOSED
- PRIORITY: 110
- TAGS: python,packages,parked

## State

Found by the demo swarm of 24 December 2026; explored, not mended (the owner: "This work should not implement/fix those tasks"). Branches named below
hold evidence or a first try and are not merged. Lines of code are those of commit edf841846, on the branch `round/0.1.12` and not on main.

## The finding

**Wanted:** the `matplotlib` package holds that list: at the end of `demos/python/Dollyfile-matplotlib`, one import with `MPLCONFIGDIR` in a folder the package keeps, and that folder found by Matplotlib without a variable set by the user.
**Tried by the stranger in a recipe of their own, and it worked:** `SLOP MPLCONFIGDIR=/usr/share/rain python3 -c 'import matplotlib.pyplot'` and `FOLDER /usr/share/rain`, with the same variable in the script.
**Reaches:** the `matplotlib` package and the images that install it, no core. For the next batch that builds them.
**Done** (25 December, 20:20): branch next/matplotlib-fonts, 4aa36ca1f, given to R4 for the round. Not built yet; six images.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
