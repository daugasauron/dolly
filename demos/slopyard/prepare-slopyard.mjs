#!/usr/bin/env node
import {execFileSync} from "node:child_process";
import {readFile,writeFile} from "node:fs/promises";
import {createHash} from "node:crypto";
import {dirname,resolve} from "node:path";
import {siteReference} from "../../page/static-asset.mjs";
const root=resolve(import.meta.dirname, "../..");
const output=process.argv[2]??resolve(root,"dist/static/slopyard/source.tar");
// Box3D's build files go in an archive of their own: a change to the game does not rebuild it.
const box3d=resolve(dirname(output),"box3d.tar");
execFileSync(process.execPath,[resolve(root,"scripts/build-source-tar.mjs"),output,
  "demos/slopyard/src","/usr/src/dolly/slopyard"],{cwd:root,stdio:"inherit"});
execFileSync(process.execPath,[resolve(root,"scripts/build-source-tar.mjs"),box3d,
  "demos/slopyard/src/box3d.mk","/usr/src/dolly/slopyard/box3d.mk",
  "demos/slopyard/src/box3d-simd.c","/usr/src/dolly/slopyard/box3d-simd.c"],{cwd:root,stdio:"inherit"});
const hash=bytes=>createHash("sha256").update(bytes).digest("hex");
const pin=async path=>`${siteReference(path)} ${hash(await readFile(resolve(root,path)))}`;
await writeFile(resolve(root,"demos/slopyard/Dollyfile-slopyard-box3d"),`DOLLY 8
PACKAGE slopyard-box3d
REQUIRES HOST runtime@0
REQUIRES HOST threads@0

# Box3D from gamedev-sdk's sources as Slopyard links it: its SIMD paths
# (box3d-simd.c, SSE2 through wasm-sse) and pthreads, built by box3d.mk, with
# Box3D's licence.
FROM ${await pin("demos/slopyard/Dollyfile-gamedev-sdk")}
USE ${await pin("demos/tools/Dollyfile-wasm-sse")}
REQUIRES TOOL cc
REQUIRES TOOL ar
REQUIRES TOOL make
REQUIRES TOOL tar
REQUIRES TOOL cp
REQUIRES TOOL mkdir
REQUIRES TOOL rm
SOURCE ${siteReference("dist/static/slopyard/box3d.tar")} ${hash(await readFile(box3d))} /tmp/slopyard-box3d.tar
SLOP tar -xf /tmp/slopyard-box3d.tar -C / && rm /tmp/slopyard-box3d.tar
SLOP make -f /usr/src/dolly/slopyard/box3d.mk
SLOP rm -rf /tmp/slopyard-box3d
EXPORTS LIB slopyard-box3d /usr/lib/libslopyard-box3d.a
SLOP mkdir -p /usr/share/licenses/slopyard-box3d && cp /usr/share/licenses/box3d/LICENSE /usr/share/licenses/slopyard-box3d/
SLOP cp -R /usr/share/licenses/wasm-sse /usr/share/licenses/slopyard-box3d/
FOLDER /usr/share/licenses/slopyard-box3d
`);
await writeFile(resolve(root,"demos/slopyard/Dollyfile-slopyard-game"),`DOLLY 8
PACKAGE slopyard-game
REQUIRES HOST runtime@0
REQUIRES HOST display@0
REQUIRES HOST input@0
REQUIRES HOST touch@0
REQUIRES HOST download@0
REQUIRES HOST gpu@0
REQUIRES HOST http@0
REQUIRES HOST threads@0

# Slopyard compiled with the lua5.5 package and Slopyard's Box3D, and the sources
# it reads when it runs: the game the slopyard application opens.
FROM ${await pin("demos/slopyard/Dollyfile-gamedev-sdk")}
USE ${await pin("Dollyfile-libdolly-gpu")}
USE ${await pin("demos/javascript/Dollyfile-janis")}
USE ${await pin("demos/slopyard/Dollyfile-lua5.5")}
USE ${await pin("demos/slopyard/Dollyfile-slopyard-box3d")}
REQUIRES TOOL cc
REQUIRES TOOL tar
REQUIRES TOOL cp
REQUIRES TOOL mkdir
REQUIRES TOOL rm
REQUIRES HEADER libc
REQUIRES LIB raylib
REQUIRES LIB slopyard-box3d
REQUIRES LIB dolly-raylib
REQUIRES LIB dolly-js
REQUIRES LIB quickjs
REQUIRES LIB lua55
REQUIRES HEADER lua55
REQUIRES HEADER gpu
REQUIRES HEADER quickjs
REQUIRES HEADER quickjs-runner

SOURCE ${siteReference("dist/static/slopyard/source.tar")} ${hash(await readFile(output))} /tmp/slopyard.tar
SLOP tar -xf /tmp/slopyard.tar -C / && rm /tmp/slopyard.tar
SLOP cc -std=c17 -O2 -pthread -I/usr/include/lua5.5 /usr/src/dolly/slopyard/main.c /usr/src/dolly/slopyard/data.c /usr/src/dolly/slopyard/pi.c /usr/src/dolly/slopyard/character.c /usr/src/dolly/slopyard/render.c /usr/src/dolly/slopyard/world.c /usr/src/dolly/slopyard/terrain.c /usr/src/dolly/slopyard/magnet.c -ldolly-gpu -llua5.5 -ldolly-js -lquickjs -ldolly-raylib -lraylib -lslopyard-box3d -lm -o /usr/bin/slopyard
SLOP /usr/bin/slopyard --check
EXPORTS TOOL slopyard
EXPORTS FOLDER slopyard-source /usr/src/dolly/slopyard
# The licences of the libraries linked into the game.
SLOP mkdir -p /usr/share/licenses/slopyard && cp -R /usr/share/licenses/lua5.5 /usr/share/licenses/quickjs-ng \\
  /usr/share/licenses/raylib /usr/share/licenses/slopyard-box3d /usr/share/licenses/slopyard/
FOLDER /usr/share/licenses/slopyard
FILE /usr/share/man/cat1/slopyard.1
    slopyard: build walkers, boats, cranes and aircraft from boxes and servo
    joints, program them in Lua and let an embedded Pi agent drive them, in a
    coastal scrapyard where two teams deliver cargo.
    slopyard --check runs the game's own checks.
`);
await writeFile(resolve(root,"demos/slopyard/Dollyfile-slopyard-build"),`DOLLY 8
TOOLCHAIN slopyard-build
REQUIRES HOST runtime@0
REQUIRES HOST display@0
REQUIRES HOST input@0
REQUIRES HOST touch@0
REQUIRES HOST download@0
REQUIRES HOST upload@0
REQUIRES HOST html@0
REQUIRES HOST gpu@0
REQUIRES HOST http@0
REQUIRES HOST threads@0

# Where Slopyard's tests compile: the game and its sources, the lua5.5 package and
# Slopyard's Box3D, on gamedev-sdk.
FROM ${await pin("demos/slopyard/Dollyfile-gamedev-sdk")}
INSTALL ${await pin("Dollyfile-libdolly-gpu")}
INSTALL ${await pin("demos/javascript/Dollyfile-janis")}
INSTALL ${await pin("demos/slopyard/Dollyfile-lua5.5")}
INSTALL ${await pin("demos/slopyard/Dollyfile-slopyard-box3d")}
INSTALL ${await pin("demos/slopyard/Dollyfile-slopyard-game")}

ENTRY /bin/foreground -i /bin/slop
`);
await writeFile(resolve(root,"demos/slopyard/Dollyfile-slopyard"),`DOLLY 8
APPLICATION slopyard
REQUIRES HOST runtime@0
REQUIRES HOST display@0
REQUIRES HOST input@0
REQUIRES HOST snapshot@0
REQUIRES HOST touch@0
REQUIRES HOST gpu@0
REQUIRES HOST download@0
REQUIRES HOST upload@0
REQUIRES HOST html@0
REQUIRES HOST http@0
REQUIRES HOST threads@0

INSTALL ${await pin("Dollyfile-core")}
INSTALL ${await pin("Dollyfile-posix")}
INSTALL ${await pin("Dollyfile-display")}
# download and upload, which the game runs to export and import designs (transfer).
INSTALL ${await pin("Dollyfile-transfer")}
INSTALL ${await pin("demos/pi/Dollyfile-pi-dolly")}
INSTALL ${await pin("demos/slopyard/Dollyfile-slopyard-game")}

FILE /etc/dolly/init.slop
    /bin/foreground /usr/bin/slopyard
    /bin/foreground -i /bin/slop

ENTRY /bin/foreground -i /bin/slop /etc/dolly/init.slop
`);
