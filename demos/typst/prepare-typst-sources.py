#!/usr/bin/env python3
"""Stage Typst's source and its locked crates for an offline Cargo build in Dolly; compile nothing."""
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile

project = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(project / "demos/rust"))
from rust_sources import cargo_config, crate_licences, download, inputs_key, keep, kept, lock_sdk_libc, vendor  # noqa: E402

pins = dict(line.split("=", 1) for line in (project / "demos/typst/source-pins.sh").read_text().splitlines()
            if line.startswith("DOLLY_TYPST_"))
version, url, checksum = (pins[f"DOLLY_TYPST_{key}"].strip("'") for key in ("VERSION", "URL", "SHA256"))
ASSETS_MANIFEST = ("https://raw.githubusercontent.com/typst/typst-dev-assets/"
                   "53c12796fc6c62e12af8788ab80ebed686d5eedb/Cargo.toml")
ASSETS_MANIFEST_SHA256 = "134cd78d568031be3df27543c4d8b3c41a8abf0beee7d9a293605943f31cb285"
output = project / "build/typst-sources/typst.tar.gz"
key = inputs_key(Path(__file__), project / "demos/typst/source-pins.sh", project / "demos/typst/typst-features.patch",
                 project / "demos/typst/open-emscripten.patch")
if kept(output, key):
    sys.exit()
stage = project / "build/typst-sources/typst"
shutil.rmtree(stage, ignore_errors=True)
stage.mkdir(parents=True)
with tarfile.open(download(url, checksum)) as archive:
    archive.extractall(stage, filter="data")
source = stage / f"typst-{version}"


def apply(directory, patch):
    subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", str(directory), "-i", str(patch)], check=True)


# The CLI's downloader and file watcher as features, on by default: here neither TLS nor inotify.
apply(source, project / "demos/typst/typst-features.patch")
lock = source / "Cargo.lock"
libc_crate, libc_patch = lock_sdk_libc(lock)
archives = vendor(lock, stage / "vendor", stage / "archives")
apply(stage / "vendor" / libc_crate, project / "demos/rust" / libc_patch)
for crate, patch in [("zlib-rs-0.5.1", "demos/rust/config/patches/zlib-rs.patch"),
                     ("rustix-0.38.44", "demos/rust/config/patches/rustix.patch"),
                     # The CLI's --open: Dolly is a Unix of Emscripten's target, without a viewer to open.
                     ("open-5.3.2", "demos/typst/open-emscripten.patch")]:
    apply(stage / "vendor" / crate, project / patch)
# typst-dev-assets, a git dependency of the tests alone: Cargo resolves it but builds none of it,
# so its manifest stands in for its 38 MB of test files.
assets = stage / "vendor/typst-dev-assets-0.15.1"
(assets / "src").mkdir(parents=True)
shutil.copyfile(download(ASSETS_MANIFEST, ASSETS_MANIFEST_SHA256), assets / "Cargo.toml")
(assets / "src/lib.rs").write_text("")
(assets / ".cargo-checksum.json").write_text('{"files":{},"package":null}\n')
cargo_config(source, "/tmp/typst/vendor", """
[source."git+https://github.com/typst/typst-dev-assets?tag=v0.15.1"]
git = "https://github.com/typst/typst-dev-assets"
tag = "v0.15.1"
replace-with = "vendored-sources"
""")
subprocess.run(["node", str(project / "scripts/build-source-tar.mjs"), str(output),
                str(source), "/tmp/typst/source", str(stage / "vendor"), "/tmp/typst/vendor",
                *map(str, crate_licences(archives, stage, "/usr/share/licenses/typst/crates"))], check=True)
keep(output, key)
print(output)
