# What whitney's text cannot do is written nowhere, and it shows boxes instead

- STATUS: CLOSED
- PRIORITY: 120
- TAGS: audit,whitney,design,parked

## State
Found by running, 24 December 2026, at main 53bd3e93a, with the fonts every image has (Iosevka Term, Droid Sans Fallback, Noto Emoji). Nothing is changed. 900 random frames of mixed letters at sizes 1 to 90 are, pixel for pixel, the glyphs laid one by one: what whitney does, it does right.

## The finding
`whitney_text` (`whitney.h:75`: "The text in whitney's font") lays one codepoint after another, left to right (`text.mojo:169-182`). A program's author learns the rest by looking:
- **A tab and a newline are drawn as an empty box**, as wide as a letter. A line read from a file with fgets ends in one.
- **Hebrew, Arabic, Devanagari and Thai are boxes**: no font here has them. With one, they would stand in the wrong order and unjoined.
- **An emoji made of several** (a family, a flag, a skin colour) is each part beside the next, and the joiner between them (U+200D) is drawn as a mark.
- **Text that is not UTF-8** loses letters: "caf\xe9 au lait" in Latin-1 swallows the space and the "a" after it. It does not read past the string's end.
- What works, and is as little said: accents written as a letter and a mark (Iosevka's stand over the letter), Chinese, Japanese, Korean, single emoji in one colour. A size of 0 draws nothing, a negative one runs backwards, one whose letter is over 1,024 pixels gives -1.

## Ways to reconcile
Recommended: four lines in `whitney.h` and the README saying this, and in `Atlas.line` nothing drawn for control characters and U+200D (a tab as spaces is the program's affair). Rebuilds whitney and what links it, no core.
- Shaping (HarfBuzz) and order (FriBidi), both built already for GTK: right for a browser or an editor, too much for this library until a program needs it.

## Done when
A line with a tab, its newline and a family emoji shows no box, and the header says which writing systems it draws.

## Closed, not done (26 December 2026)

Parked: nobody works on it, and the open list holds only what is being worked on (the owner, 9 December). The finding stands as written
and was not checked against 0.1.12 one by one. `tatr ls -c :parked` lists these; take one up by setting it OPEN.
