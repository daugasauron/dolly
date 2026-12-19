// The window managers in Mojo (cher, phone-shell, solo, nest) as a session builds them for the window
// system's tests: their sources, served as fixtures, put where `mojo build` finds them, and tina's C
// side compiled where cc finds it (tinaFlags: its header and object, which a Mojo program that opens a
// window links too); the commands; and the packages they need.
const aretha = ["__init__", "compose", "compositor", "draws"];
const tina = ["__init__", "clip", "device", "errors", "files", "leases", "pixels", "processes", "shown", "triangles", "windows"];
const whitney = ["__init__", "draw", "text", "window"];
const windows = ["bindings.mojo", "desk.mojo", "shell.mojo", "screen.mojo", "held.mojo", "pace.mojo", "titles.mojo", "cher.mojo",
  "phone-shell.mojo", "solo.mojo", "nest.mojo", "nest.c", "text.c", "text.h", "bar.c"];

export const managerFixtures = {
  ...Object.fromEntries(aretha.map(name => [`aretha-${name}.mojo`, `demos/aretha/aretha/${name}.mojo`])),
  ...Object.fromEntries(tina.map(name => [`tina-${name}.mojo`, `demos/tina/tina/${name}.mojo`])),
  ...Object.fromEntries(whitney.map(name => [`whitney-${name}.mojo`, `demos/whitney/whitney/${name}.mojo`])),
  ...Object.fromEntries(windows.map(name => [name, `demos/cher/${name}`])),
  "stb_truetype.h": "dist/static/default/stb_truetype.h",
  "tina.h": "demos/tina/tina.h",
  "tina.c": "demos/tina/tina.c",
};
// The C programs' flags for tina, beside tina's Mojo package.
export const tinaFlags = "-I /tmp/ws/tina /tmp/ws/tina/tina.o";

// The session's fetch of the sources into /tmp/ws, each where the build looks for it.
export const fetchManagers = origin => "mkdir -p /tmp/ws/aretha/aretha /tmp/ws/tina/tina /tmp/ws/whitney/whitney && " + Object.keys(managerFixtures).map(name => {
  const path = name.startsWith("aretha-") ? `aretha/aretha/${name.slice(7)}` : name.startsWith("tina-") ? `tina/tina/${name.slice(5)}`
    : name.startsWith("whitney-") ? `whitney/whitney/${name.slice(8)}` : ["tina.h", "tina.c"].includes(name) ? `tina/${name}` : name;
  return `curl -fsS ${origin}/fixture/${name} -o /tmp/ws/${path}`;
}).join(" && ") + " && cc -O2 -I /tmp/ws/tina -c /tmp/ws/tina/tina.c -o /tmp/ws/tina/tina.o";

const libraries = ["dolly-display", "dolly-input", "dolly-clipboard"].map(name => `-Xlinker -l${name}`).join(" ");
const builds = {
  cher: `cc -O2 -c text.c -o text.o && mojo build -I aretha -I tina -I . cher.mojo -Xlinker text.o ${libraries} -o cher`,
  "phone-shell": `mojo build -I aretha -I tina -I . phone-shell.mojo ${libraries} -Xlinker -ldolly-touch -o phone-shell`,
  solo: `mojo build -I tina -I . solo.mojo ${libraries} -o solo`,
  nest: "cc -O2 -c text.c -o text.o && cc -O2 -I tina -c nest.c -o nest.o && " +
    `mojo build -I aretha -I tina -I whitney -I . nest.mojo -Xlinker text.o -Xlinker nest.o -Xlinker tina/tina.o ${libraries} -o nest`,
};
// The managers named, built in /tmp/ws.
export const buildManagers = names => `cd /tmp/ws && ${names.map(name => builds[name]).join(" && ")}; status=$?; cd /workspace; test $status = 0`;

export const managerPackages = ["max", "libdolly-clipboard", "libdolly-touch", "libdolly-aretha", "libdolly-display", "libdolly-input"];
