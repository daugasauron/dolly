# Staging fetches a Go module anew in every round

- STATUS: OPEN
- PRIORITY: 40
- TAGS: packaging,go,sources

- `demos/go/prepare-sources.sh`, `stage_go_program`: `go mod vendor` runs with an empty environment and a module cache of its own, so esbuild's
  `golang.org/x/sys` is fetched in every seed stage (`go: downloading`, once, in 0.1.12's seed.log). It is checked against go.sum, so its bytes are safe;
  but a round needs the network for it, and the proxy that is to refuse everything does not reach it.
- Found by agent 05 on 23 December while it prepared a second tree for the full variant. The Ghostty GTK tree is the same kind: Zig's packages are
  fetched when `build/generated` lacks the made tree, and `.cache` keeps none of them.
- Fix: what each fetches goes to `.cache` under its digest, as the pinned archives do.
- Done when the seed stage passes in a fresh tree with `.cache` alone and no network at all (`unshare -n`).
