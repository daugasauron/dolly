# Staged Mesa and Wine trees are keyed without the flex and Bison that generate their lexers and parsers

- STATUS: CLOSED
- PRIORITY: 280
- TAGS: bug,reproducibility,build,0.1.11

## State (15 December 2026, 03:00)

Found by lane A after upgrade step 3 (flex 2.6.4 to 2.7.18, demos/tools/source-pins.sh). Round
11p accepts it: its night-1201 tree reuses Mesa and Wine trees made by flex 2.6.4. From step 3's
merge (d074a7303) until the fix lands and a round restages, main's Mesa and Wine source
archives are not reproducible from a clean checkout. The fix (below) is on branch
fix/staging-generator-keys 26dfb50d5, for the round after 11p; staged twice from scratch, it
gave the same bytes both times (Verified, below). Left: merge it and let a round restage.

## Found

The staging scripts that run a generator built for the host name their prepared tree after
their inputs, but leave the generator out:

- demos/ghostty-gtk/prepare-mesa.sh runs Bison and flex (scripts/build-bison.sh,
  demos/wine/build-flex.sh) on Mesa's GLSL, glcpp and ARB program grammars and lexers; its tree,
  build/generated/mesa-SHA-KEY, is keyed by Mesa's sha256, the script and mesa-dolly.patch.
- demos/wine/prepare-wine.sh runs Bison and flex (wpp, wrc and widl's lexers); keyed by its
  patch and itself.
- demos/wine/prepare-netsurf.sh runs gperf (demos/wine/build-gperf.sh) for libhubbub; keyed by
  its patch and itself.
- scripts/generate-awk.sh does it right: its key includes the bison binary's sha256.

So when a generator's pin changes, a tree that already holds the prepared directory keeps the
old generator's output, while a clean checkout of the same commit produces the new one. Lane A's
slim tree at upgrades/step3 b933b4d99 had build/generated/mesa-4e4e438eac7b840a-c83de83434bc06a7
from flex 2.6.4. Deleting it and staging again gave a different archive:

| dist/static/ghostty-gtk/mesa.tar.gz | sha256 |
|---|---|
| reused tree (flex 2.6.4), also night-1201's | 2a87c8fa4d06ad1f31f61dd0afefed71ed16f0844cb21795a2f234cc7688c3af |
| restaged from scratch (flex 2.7.18) | e35dffee4aa7e0544b1a91f41fb111eca16b99e2a404732880fbb98b94eb90e8 |

`diff -r` of the two extracted archives: only the three flex outputs differ
(src/compiler/glsl/glcpp/glcpp-lex.c, src/compiler/glsl/glsl_lexer.cpp,
src/mesa/program/lex.yy.c; `YY_FLEX_MINOR_VERSION` 6 against 7). Wine's tree in night-1201,
build/generated/wine-4.0.4-14573c8521386561 of 2 December, is the same case.

## Reproduce

In a tree at a commit whose flex pin is 2.7.18 (d074a7303 or later) that still has a
build/generated/mesa-* made with flex 2.6.4:

```sh
bash demos/ghostty-gtk/prepare-mesa.sh     # prints the reused tree
node scripts/build-source-tar.mjs /tmp/a.tar.gz "$(bash demos/ghostty-gtk/prepare-mesa.sh)" /tmp/mesa/mesa
rm -rf build/generated/mesa-*              # then the same two commands give /tmp/b.tar.gz
sha256sum /tmp/a.tar.gz /tmp/b.tar.gz      # differ
```

## Fix

Each script adds its generators' binaries to its key, as generate-awk.sh does, so a generator
that changes gives a new tree. Impact: no core file. The next round restages Mesa and Wine with
flex 2.7.18, so their archives change and Mesa, Wine and the images above them (the GTK stack,
the desktop, Wine's apps) rebuild once; NetSurf restages to the same bytes if gperf is unchanged.

## Verified (15 December, 02:53)

Lane A's step 3 tree at d074a7303 with 26dfb50d5 applied: each script run, its tree deleted, run
again (work/lanea-pkgs/stage-twice.sh, log work/evidence-2026-12-15/staging-flex-key.log). Both
runs gave the same tree digest (sha256 over the sorted files' sha256), and Mesa's archive the
restaged-from-scratch digest above both times:

| Script | Tree | Digest, runs 1 and 2 |
|---|---|---|
| prepare-mesa.sh | mesa-4e4e438eac7b840a-78052676690ff50c | bfc03977c78ae6e5…; mesa.tar.gz e35dffee4aa7e054… |
| prepare-wine.sh | wine-4.0.4-47c279f6ca945816 | 2b09dd3c81149bfd… |
| prepare-netsurf.sh | netsurf-3.11-458d7a4d9e53e34a | 689143e5ec27cee0… |

## Done when

The fix is merged, and each of the three scripts staged twice from scratch, on a clean tree,
gives the same archive digest both times (recorded here), and a round has restaged with it.

## Closed (17 December 2026)

fix/staging-generator-keys is in main and in round/seed-10. The round's tree (work/night-1201) restaged
with it on 16 December 00:34-00:36: build/generated/mesa-4e4e438eac7b840a-78052676690ff50c,
wine-4.0.4-47c279f6ca945816 and netsurf-3.11-458d7a4d9e53e34a, the keys of the Verified table, and
dist/static/ghostty-gtk/mesa.tar.gz is e35dffee4aa7e054…, the from-scratch digest.

## Closed (26 December 2026)

Its work is in v0.1.11 (the merge is in that tag's history).
