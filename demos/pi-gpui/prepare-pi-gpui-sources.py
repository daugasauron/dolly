#!/usr/bin/env python3
"""Pi GPUI staged for two offline Cargo builds in Dolly. The first (crates-NN.part, pi-gpui-crates)
has every crate its lock names, with an empty program and an empty gpui in their places; the second
(app.tar.gz, pi-gpui) has those two: the app, and gpui 0.2.2 with its platform on whitney
(demos/gpui). An edit of ours compiles them alone."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "rust"))
from rust_sources import cargo_config, crate_licences, download, inputs_key, keep, kept, lock_sdk_libc, project, vendor  # noqa: E402

demo = project / "demos/pi-gpui"
gpui = project / "demos/gpui"
root = "/opt/pi-gpui"

output = project / "build/pi-gpui"
outputs = [output / "crates", output / "app"]
key = inputs_key(Path(__file__), demo / "config", gpui)
if all([kept(path, key) for path in outputs]):
    sys.exit()
stage = project / "build/pi-gpui/sources"
shutil.rmtree(stage, ignore_errors=True)
stage.mkdir(parents=True)


def apply(directory, patch):
    subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", str(directory), "-i", str(patch)], check=True)


pin = json.loads((demo / "config/sources.json").read_text())["pi-gpui"]
with tarfile.open(download(pin["url"], pin["sha256"])) as archive:
    archive.extractall(stage, filter="data")
unpacked, = stage.iterdir()
app = unpacked.rename(stage / "pi-gpui")
for unbuilt in ["docs", "site", ".github", "examples", "packages", "script", "rust-toolchain.toml"]:
    path = app / unbuilt
    shutil.rmtree(path) if path.is_dir() else path.unlink()
apply(app, demo / "config/pi-gpui.patch")

libc = lock_sdk_libc(app / "Cargo.lock")
vendored = stage / "vendor"
archives = vendor(app / "Cargo.lock", vendored, stage / "archives")
# gpui is a path, since it depends on demos/gpui's crate, which no registry has.
shutil.copytree(gpui / "gpui-whitney", stage / "gpui/gpui-whitney", ignore=shutil.ignore_patterns("Cargo.lock", ".gitignore"))
(vendored / "gpui-0.2.2").rename(stage / "gpui/gpui-0.2.2")
apply(stage / "gpui/gpui-0.2.2", gpui / "gpui-0.2.2/gpui.patch")
shutil.copyfile(gpui / "gpui-0.2.2/whitney.rs", stage / "gpui/gpui-0.2.2/src/platform/whitney.rs")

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
''')


def tar(archive, *mappings):
    subprocess.run(["node", str(project / "scripts/build-source-tar.mjs"), str(archive), "--exclude-suffix=.snap",
                    *map(str, mappings)], check=True)


for path in outputs:
    shutil.rmtree(path, ignore_errors=True)
    path.mkdir()
tar(output / "app/app.tar.gz", app, f"{root}/pi-gpui", stage / "gpui", f"{root}/gpui")
# What stands for the two in the first build: their manifests, and sources of nothing.
for crate, sources, empty in [(app, ["src"], "src/main.rs"), (stage / "gpui/gpui-whitney", ["src", "build.rs"], "src/lib.rs"),
                              (stage / "gpui/gpui-0.2.2", ["src"], "src/gpui.rs")]:
    for name in sources:
        path = crate / name
        shutil.rmtree(path) if path.is_dir() else path.unlink()
    (crate / "src").mkdir()
    (crate / empty).write_text("fn main() {}\n" if crate == app else "")
for unneeded in ["assets", "resources", "extensions"]:
    shutil.rmtree(app / unneeded, ignore_errors=True)
whole = output / "crates.tar.gz"
tar(whole, app, f"{root}/pi-gpui", stage / "gpui", f"{root}/gpui", vendored, f"{root}/vendor",
    *crate_licences(archives, stage, "/usr/share/licenses/pi-gpui/crates"))
with whole.open("rb") as archive:
    # A static host takes no larger file.
    for number, data in enumerate(iter(lambda: archive.read(40 * 1024 * 1024), b"")):
        (output / f"crates/crates-{number:02d}.part").write_bytes(data)
whole.unlink()
shutil.rmtree(stage)
for path in outputs:
    keep(path, key)
