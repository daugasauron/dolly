#!/usr/bin/env python3
"""mariah staged for two offline Cargo builds in Dolly, as demos/pi-gpui is. The first (crates-NN.part,
mariah-crates) has every crate its lock names, with nothing in the places of GPUI, gpui-component and the
program; the second (app.tar.gz, mariah) has those three. An edit of ours compiles them alone."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "rust"))
from rust_sources import cargo_config, crate_licences, download, inputs_key, keep, kept, lock_sdk_libc, project, vendor  # noqa: E402

demo = project / "demos/mariah"
gpui = project / "demos/gpui"
root = "/opt/mariah"

output = project / "build/mariah"
outputs = [output / "crates", output / "app"]
key = inputs_key(Path(__file__), demo / "src", demo / "config", demo / "Cargo.toml", demo / "Cargo.lock", gpui)
if all([kept(path, key) for path in outputs]):
    sys.exit()
stage = output / "sources"
shutil.rmtree(stage, ignore_errors=True)
stage.mkdir(parents=True)


def apply(directory, patch):
    subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", str(directory), "-i", str(patch)], check=True)


app = stage / "mariah"
app.mkdir()
shutil.copytree(demo / "src", app / "src")
for name in ["Cargo.toml", "Cargo.lock"]:
    shutil.copyfile(demo / name, app / name)
libc = lock_sdk_libc(app / "Cargo.lock")
vendored = stage / "vendor"
archives = vendor(app / "Cargo.lock", vendored, stage / "archives")

# These two are paths, since they are changed here.
(stage / "gpui").mkdir()
shutil.copytree(gpui / "gpui-whitney", stage / "gpui/gpui-whitney", ignore=shutil.ignore_patterns("Cargo.lock", ".gitignore"))
apply(stage / "gpui/gpui-whitney", demo / "config/gpui-whitney.patch")
versions = {"gpui": "0.2.2", "gpui-component": "0.5.1"}
for name, checksum in json.loads((demo / "config/sources.json").read_text()).items():
    crate = f"{name}-{versions[name]}"
    archive = archives / f"{crate}.crate"
    shutil.copyfile(download(f"https://static.crates.io/crates/{name}/{crate}.crate", checksum), archive)
    with tarfile.open(archive) as source:
        source.extractall(stage / "gpui", filter="data")
apply(stage / "gpui/gpui-0.2.2", gpui / "gpui-0.2.2/gpui.patch")
shutil.copyfile(gpui / "gpui-0.2.2/whitney.rs", stage / "gpui/gpui-0.2.2/src/platform/whitney.rs")
apply(stage / "gpui/gpui-component-0.5.1", demo / "config/gpui-component.patch")

for crate in ["gpui_util", "gpui_http_client"]:
    apply(vendored / f"{crate}-0.2.2", gpui / f"gpui-0.2.2/{crate}.patch")
apply(vendored / "cosmic-text-0.14.2", gpui / "gpui-0.2.2/cosmic-text.patch")
apply(vendored / libc[0], project / "demos/rust" / libc[1])
for rustix in vendored.glob("rustix-*"):
    apply(rustix, project / "demos/rust/config/patches/rustix.patch")
# These take the wasm family for a browser's one thread, which Dolly's programs are not on.
for crate in ["async-channel", "async-lock", "blocking", "event-listener", "event-listener-strategy"]:
    for path in [*vendored.glob(f"{crate}-[0-9]*/src/**/*.rs"), *vendored.glob(f"{crate}-[0-9]*/Cargo.toml")]:
        text = path.read_text()
        path.write_text(text.replace('target_family = "wasm"', 'all(target_family = "wasm", not(target_os = "emscripten"))'))
for directory in sorted(vendored.iterdir()):
    # Locked on every platform and compiled on none of Dolly's: a manifest and an empty library.
    if re.match(r"(winapi|windows)[-_]|(objc2|wayland|x11rb|metal|core-|cocoa|blade|naga)", directory.name):
        for path in directory.iterdir():
            if path.name not in {"Cargo.toml", ".cargo-checksum.json"}:
                shutil.rmtree(path) if path.is_dir() else path.unlink()
        (directory / "src").mkdir()
        (directory / "src/lib.rs").touch()
cargo_config(app, f"{root}/vendor", f'''
[profile.dev.package."*"]
opt-level = 3

[patch.crates-io]
gpui = {{ path = "{root}/gpui/gpui-0.2.2" }}
gpui-component = {{ path = "{root}/gpui/gpui-component-0.5.1" }}

[env]
CFLAGS = "-O2"
''')


def tar(archive, *mappings):
    subprocess.run(["node", str(project / "scripts/build-source-tar.mjs"), str(archive), "--exclude-suffix=.snap",
                    *map(str, mappings)], check=True)


for path in outputs:
    shutil.rmtree(path, ignore_errors=True)
    path.mkdir()
tar(output / "app/app.tar.gz", app, f"{root}/mariah", stage / "gpui", f"{root}/gpui")
# What stands for them in the first build: their manifests, and sources of nothing.
for crate, sources, empty in [(app, ["src"], "src/main.rs"), (stage / "gpui/gpui-whitney", ["src", "build.rs"], "src/lib.rs"),
                              (stage / "gpui/gpui-0.2.2", ["src"], "src/gpui.rs"),
                              (stage / "gpui/gpui-component-0.5.1", ["src"], "src/lib.rs")]:
    for name in sources:
        path = crate / name
        shutil.rmtree(path) if path.is_dir() else path.unlink()
    (crate / "src").mkdir()
    (crate / empty).write_text("fn main() {}\n" if crate == app else "")
whole = output / "crates.tar.gz"
tar(whole, app, f"{root}/mariah", stage / "gpui", f"{root}/gpui", vendored, f"{root}/vendor",
    *crate_licences(archives, stage, "/usr/share/licenses/mariah/crates"))
with whole.open("rb") as archive:
    # A static host takes no larger file.
    for number, data in enumerate(iter(lambda: archive.read(40 * 1024 * 1024), b"")):
        (output / f"crates/crates-{number:02d}.part").write_bytes(data)
whole.unlink()
shutil.rmtree(stage)
for path in outputs:
    keep(path, key)
