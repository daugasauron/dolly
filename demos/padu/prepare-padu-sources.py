#!/usr/bin/env python3
"""Prepare Padu's pinned sources for an offline Cargo build; all compilation happens in Dolly. Two
archives: the crates it depends on, with its own as stubs (padu-deps), and its own (padu), so that a
change of Padu's compiles Padu's crates alone."""
import gzip
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile
import tomllib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "rust"))
from rust_sources import cargo_config, crate_licences, download, inputs_key, keep, kept, lock_sdk_libc, project, vendor  # noqa: E402

config = project / "demos/padu/config"
craft_patches = project / "demos/craft/config/patches"
rust = {crate: project / f"demos/rust/config/patches/{crate}.patch" for crate in ["ring", "rustix"]}
root = "/opt/padu"
parts, application = Path("build/padu-source-parts"), Path("build/padu.tar.gz")
key = inputs_key(Path(__file__), config, craft_patches, project / "demos/padu/platform", project / "demos/gpui")
if kept(parts, key) and application.exists():
    sys.exit()
stage = Path("build/padu-sources")
shutil.rmtree(stage, ignore_errors=True)
stage.mkdir(parents=True)
pins = json.loads((config / "sources.json").read_text())


def apply(directory, patch):
    subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", str(directory),
                    "-i", str(patch.resolve())], check=True)


for name, pin in pins.items():
    with tarfile.open(download(pin["url"], pin["sha256"])) as archive:
        archive.extractall(stage / "unpack", filter="data")
    unpacked, = (stage / "unpack").iterdir()
    unpacked.rename(stage / name)
padu = stage / "padu"
apply(padu, config / "padu.patch")
# macOS's `block`, which the workspace patches from Git, by its path: Cargo fetches nothing.
manifest = padu / "Cargo.toml"
manifest.write_text(re.sub(r'^block = \{ git = .*$', 'block = { path = "../block" }',
                           manifest.read_text(), flags=re.M))
# GPUI's platform is Dolly's: whitney (demos/gpui), by the adapter to this GPUI's version (platform/), which
# takes upstream's text system from the crate whose other half is wgpu.
shutil.copytree(project / "demos/padu/platform", stage / "platform")
shutil.copytree(project / "demos/gpui/gpui-whitney", stage / "gpui-whitney", ignore=shutil.ignore_patterns("target"))
manifest.write_text(manifest.read_text() + 'bezel-gpui-platform = { path = "../platform" }\n')
lock = padu / "Cargo.lock"
lock.write_text(re.sub(r'\nsource = "git\+[^"\n]+"', "", lock.read_text()))

libc = lock_sdk_libc(lock)
archives = vendor(lock, stage / "vendor", stage / "archives")
apply(stage / "vendor" / libc[0], project / "demos/rust" / libc[1])
text_system, = (stage / "vendor").glob("bezel-gpui-wgpu-*/src/cosmic_text_system.rs")
# The font-kit crate would choose a face there; Padu asks for that feature for macOS's sake.
(stage / "platform/src/cosmic_text_system.rs").write_text(
    text_system.read_text().replace('feature = "font-kit"', "any()"))
# Dolly's target in crates that do not know it: Padu's own patches, else the Craft apps', else the Rust demo's.
for directory in sorted((stage / "vendor").iterdir()):
    crate, version = re.fullmatch(r"(.+?)-(\d+\.\d+\.\d+.*)", directory.name).groups()
    for patch in [config / f"patches/{crate}-{version}.patch", config / f"patches/{crate}.patch",
                  craft_patches / f"{crate}-{version}.patch", craft_patches / f"{crate}.patch",
                  rust.get(crate)]:
        if patch is not None and patch.exists():
            apply(directory, patch)
            break
# Crates that take every WebAssembly target for a web page, without threads or a system: the page's is
# target_os "unknown", and Dolly's has both.
for crate in ["async-channel", "async-lock", "event-listener", "event-listener-strategy", "bezel-browser",
              "bezel-gpui", "bezel-theme", "bezel-ui", "bezel-zed-http-client", "bezel-zed-scheduler",
              "bezel-zed-ztracing"]:
    directory, = (stage / "vendor").glob(f"{crate}-[0-9]*")
    for path in [directory / "Cargo.toml", *sorted((directory / "src").rglob("*.rs"))]:
        path.write_text(re.sub(r'(target_os = "linux",\s+)?target_family = "wasm"',
                               lambda match: match[0] if match[1] else 'target_os = "unknown"', path.read_text()))
# QuickJS (Padu draws an answer's mathematics with it): its bindings for Dolly's target, by the name the
# Rust demo's specification gives it, are x86_64 musl's: the same sizes, which bindgen's assertions check.
bindings = stage / "vendor/rquickjs-sys-0.13.0/src/bindings"
shutil.copyfile(bindings / "x86_64-unknown-linux-musl.rs", bindings / "wasm64-emscripten-probe.rs")
# Locked for other systems and compiled for none of Dolly's: each keeps its manifest and an empty library.
elsewhere = re.compile(r"(winapi|windows|webview2|objc2?|core-(foundation|graphics|text|video)|cocoa|metal"
                       r"|wayland|x11|xkb|aws-lc|openssl-src|web-sys|js-sys|jni|ndk|zbus|ashpd|glutin)([-_].*)?")
for directory in (stage / "vendor").iterdir():
    if elsewhere.fullmatch(re.sub(r"-\d+\.\d+\.\d+.*", "", directory.name)):
        for path in directory.iterdir():
            if path.name not in {"Cargo.toml", ".cargo-checksum.json"}:
                shutil.rmtree(path) if path.is_dir() else path.unlink()
        (directory / "src").mkdir()
        (directory / "src/lib.rs").touch()
cargo_config(padu, f"{root}/vendor", (config / "cargo.toml").read_text())
# Upstream's web client, its screenshots and its site: no part of the desktop app.
for name in ["packages", "public-docs", "docs", "resources/screenshots"]:
    shutil.rmtree(padu / name, ignore_errors=True)

# The dependencies' build sees Padu's crates and the platform's by their manifests alone.
stubs = stage / "stubs"
for manifest in [padu / "Cargo.toml", *sorted(padu.glob("apps/*/Cargo.toml")), *sorted(padu.glob("crates/*/Cargo.toml")),
                 stage / "platform/Cargo.toml", stage / "gpui-whitney/Cargo.toml"]:
    stub = stubs / manifest.relative_to(stage)
    stub.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(manifest, stub)
    if "package" not in (description := tomllib.loads(manifest.read_text())):
        continue
    # A build script stands for the crates build scripts use; gpui-whitney's says how to link.
    programs = [item["path"] for item in description.get("bin", []) if "path" in item] + \
        [name for name in ["src/main.rs", "build.rs"] if (manifest.parent / name).exists()] + \
        [str(path.relative_to(manifest.parent)) for path in manifest.parent.glob("src/bin/*.rs")]
    for name in {"src/lib.rs", *programs}:
        (stub.parent / name).parent.mkdir(parents=True, exist_ok=True)
        (stub.parent / name).write_text("" if name == "src/lib.rs" else "fn main() {}\n")
shutil.copyfile(lock, stubs / "padu/Cargo.lock")
shutil.copytree(padu / ".cargo", stubs / "padu/.cargo")


def archive(output, *mappings):
    for directory, _ in mappings:
        for path in directory.rglob("*"):
            if path.is_symlink():
                target = path.resolve()
                if not target.is_relative_to(stage.resolve()) or not target.is_file():
                    raise ValueError(f"unsupported source link: {path}")
                data = target.read_bytes()
                path.unlink()
                path.write_bytes(data)
    tar = output.with_suffix("")
    subprocess.run(["node", "scripts/build-source-tar.mjs", str(tar), "--exclude-suffix=.snap",
                    *[str(value) for mapping in mappings for value in mapping]], check=True)
    with tar.open("rb") as source, output.open("wb") as file:
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as compressed:
            shutil.copyfileobj(source, compressed)
    tar.unlink()


archive(application, (padu, f"{root}/padu"), (stage / "platform", f"{root}/platform"),
        (stage / "gpui-whitney", f"{root}/gpui-whitney"))
dependencies = Path("build/padu-deps.tar.gz")
archive(dependencies, (stubs, root), (stage / "block", f"{root}/block"), (stage / "vendor", f"{root}/vendor"),
        tuple(crate_licences(archives, stage, "/usr/share/licenses/padu/crates")))
shutil.rmtree(parts, ignore_errors=True)
parts.mkdir()
with dependencies.open("rb") as source:
    number = 0
    while data := source.read(40 * 1024 * 1024):
        (parts / f"deps-{number:02d}.part").write_bytes(data)
        number += 1
print(f"Padu: {number} parts of dependencies, {dependencies.stat().st_size} bytes; its own {application.stat().st_size} bytes")
dependencies.unlink()
keep(parts, key)
