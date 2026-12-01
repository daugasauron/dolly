# Dollyfile

An image's recipe: ordered rows that `/bin/dollyfile` runs inside Dolly. Every
image and file a recipe reads is pinned by its SHA-256, so a recipe and its
image are the same bytes in every release that does not change them.

```text
DOLLY 8
PACKAGE hello
REQUIRES HOST runtime@0

FROM /Dollyfile-system-build <sha256>
FILE /tmp/hello.c
    #include <stdio.h>
    int main(void) { puts("hello"); }
SLOP cc /tmp/hello.c -o /usr/bin/hello
EXPORTS TOOL hello
```

```mermaid
flowchart LR
  T["Dollyfile text"] --> V["site/dollyfile-view.mjs<br/>the one parser"]
  V -- "rows" --> E["/bin/dollyfile<br/>engine, in Wasm"]
  E --> S["sealed snapshot<br/>+ packs"]
  S --> PIN["new SHA-256 in<br/>the rows that pin it"]
```

## Roles

| Role | Opened by people | Keeps |
| --- | --- | --- |
| `APPLICATION name` | yes, at `/name/` | its base and what it declares; needs `ENTRY` |
| `TOOLCHAIN name` | if it has `ENTRY` | its base and what it declares; others build `FROM` it |
| `PACKAGE name` | no | only what it declares; others `INSTALL` it |

## Rows

| Row | |
| --- | --- |
| `REQUIRES HOST name@0` | A host module the image uses when it runs |
| `HTTP METHOD URL [HEADER…]` | A request it may make; with one, no other |
| `FROM RECIPE SHA256` | Start from an application or toolchain |
| `INSTALL RECIPE SHA256` | Add a package: files, exports, environment |
| `USE RECIPE SHA256` | `INSTALL` for this build only |
| `COPY RECIPE SHA256 SRC DEST` | Copy a retained file out of another image |
| `SOURCE LOCATION SHA256 DEST` | Fetch a pinned file |
| `RUN [CWD dir] /program …`, `SLOP [CWD dir] command` | Run a step |
| `FILE /path`, `FOLDER /path` | Write and keep a file; keep a directory |
| `EXPORTS TOOL\|FILE\|LIB\|HEADER\|FOLDER\|ENV …` | What the image offers |
| `REQUIRES TOOL\|LIB\|HEADER name` | Assert something is there |
| `ENTRY /program …` | What runs when the image opens |

Engine: [`programs/dollyfile.c`](../programs/dollyfile.c). Parser:
[`site/dollyfile-view.mjs`](../site/dollyfile-view.mjs). Paths: core recipes at
the top level, a demo's in `demos/DEMO/`
([`scripts/recipe-files.mjs`](../scripts/recipe-files.mjs)).

## Building

```sh
npm run image -- default --plan   # what would rebuild
npm run image -- default          # build it and what it needs
```

- A change rebuilds the images that depend on it, and their pins change.
- A browser builds them ([`scripts/build-image.mjs`](../scripts/build-image.mjs));
  `/IMAGE/rebuild/` on the site does the same in your tab.
- `/custom/` builds a Dollyfile you give it ([`host/build/`](../host/build/module.json)).

## Packages

A package is the unit of reuse: `amy install NAME` in a session runs the same
`INSTALL` row a recipe has ([packages](packages.md)).
