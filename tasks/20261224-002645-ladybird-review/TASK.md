# Ladybird: faults a review found, some of them in the released browser

- STATUS: OPEN
- PRIORITY: 80
- TAGS: ladybird,security

- Agent 06 read `swarm/web-ladybird-next` (24 December, nothing run in a browser): 15 findings with file, line and input. The author checked them against
  the code and found none wrong. In full: `work/swarm/index/godot-blender.md`, "Review of agent 08's".
- Older than the branch, so in the released Ladybird as well: a second tab's dialog takes the first one's place under the person's OK, and the first page
  is never answered (4); a very long address can show another site's name than the one it loads (7, not tried).
- From upstream, and reachable only by the branch's saving of links: a file name with HTML in it runs when the folder's page is opened (3).
- New in the branch, the worst: the assistant's press and fill go to the tab in front, not to the one it read (1), and take the focus from a typing person (2).
- Mended on `swarm/web-ladybird-next-safe` (c75dd21fb), all but the folder page's own escaping; not compiled yet. No other Ladybird branch with the shared
  window is to be merged.
- Done when that branch is built, its tests cover 1, 2, 4 and 7, and pass 10 of 10 in Chrome and Firefox.
