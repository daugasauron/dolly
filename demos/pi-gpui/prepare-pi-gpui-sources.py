#!/usr/bin/env python3
"""Pi GPUI staged for an offline Cargo build in Dolly: its archive, the crates its lock names, and
gpui 0.2.2 with its platform on whitney (demos/gpui)."""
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
root = "/tmp/pi-gpui-sources"

parts = project / "build/pi-gpui/parts"
key = inputs_key(Path(__file__), demo / "config", gpui)
if kept(parts, key):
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
output = project / "build/pi-gpui/sources.tar.gz"
subprocess.run(["node", str(project / "scripts/build-source-tar.mjs"), str(output), "--exclude-suffix=.snap",
                str(app), f"{root}/pi-gpui", str(stage / "gpui"), f"{root}/gpui", str(vendored), f"{root}/vendor",
                *map(str, crate_licences(archives, stage, "/usr/share/licenses/pi-gpui/crates"))], check=True)
shutil.rmtree(parts, ignore_errors=True)
parts.mkdir()
with output.open("rb") as archive:
    # A static host takes no larger file.
    for number, data in enumerate(iter(lambda: archive.read(40 * 1024 * 1024), b"")):
        (parts / f"sources-{number:02d}.part").write_bytes(data)
output.unlink()
shutil.rmtree(stage)
keep(parts, key)
