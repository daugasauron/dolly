#!/usr/bin/env python3
"""Stage gorge and its locked crates for an offline Cargo build in Dolly, wgpu with Dolly's platform (demos/craft)."""
import gzip
from pathlib import Path
import re
import shutil
import subprocess
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "craft"))
from craft_sources import apply, craft  # noqa: E402
from rust_sources import cargo_config, crate_licences, inputs_key, keep, kept, lock_sdk_libc, project, vendor  # noqa: E402

gorge = Path(__file__).resolve().parent
archive = Path("build/gorge-sources.tar.gz")
key = inputs_key(Path(__file__), gorge / "src", gorge / "Cargo.toml", gorge / "Cargo.lock", craft / "platform/wgpu", craft / "config/patches")
if not kept(archive, key):
    staging = Path("build/gorge-sources")
    shutil.rmtree(staging, ignore_errors=True)
    app = staging / "gorge"
    shutil.copytree(gorge / "src", app / "src")
    for name in ["Cargo.toml", "Cargo.lock"]:
        shutil.copy(gorge / name, app)
    libc = lock_sdk_libc(app / "Cargo.lock")
    archives = vendor(app / "Cargo.lock", staging / "vendor", staging / "archives")
    apply(staging / "vendor" / libc[0], project / "demos/rust" / libc[1])
    for directory in sorted((staging / "vendor").iterdir()):
        crate = re.fullmatch(r"(.+)-(\d+\.\d+\.\d+.*)", directory.name)[1]
        for patch in [craft / f"config/patches/{crate}.patch", project / f"demos/rust/config/patches/{crate}.patch"]:
            if patch.exists():
                apply(directory, patch)
                break
        # Locked for other systems and compiled for none here: a manifest and an empty library.
        if re.match(r"windows[-_]", directory.name):
            shutil.rmtree(directory / "src")
            (directory / "src").mkdir()
            (directory / "src/lib.rs").touch()
    wgpu, = (staging / "vendor").glob("wgpu-[0-9]*")
    shutil.copytree(craft / "platform/wgpu", wgpu / "src/backend/dolly")
    # No X11: gorge draws on the page alone and answers for the one call the platform keeps.
    platform = wgpu / "src/backend/dolly/mod.rs"
    platform.write_text(re.sub(r"    #\[link\(name = .*?\)\]\n", "", platform.read_text()))
    cargo_config(app, "/tmp/gorge-sources/vendor")
    mappings = [(app, "/tmp/gorge-sources/gorge"), (staging / "vendor", "/tmp/gorge-sources/vendor"),
                tuple(crate_licences(archives, staging, "/usr/share/licenses/gorge/crates"))]
    tar = archive.with_suffix("")
    subprocess.run(["node", "scripts/build-source-tar.mjs", str(tar), *[str(v) for m in mappings for v in m]], check=True)
    with tar.open("rb") as source, archive.open("wb") as file:
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as output:
            shutil.copyfileobj(source, output)
    tar.unlink()
    keep(archive, key)
