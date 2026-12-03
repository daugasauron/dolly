"""ArtCraft's apps staged for an offline Cargo build: the app's archive, the git dependencies its
lock names, every crate vendored with Dolly's target patched into those that lack it, and Dolly's
platforms in winit and wgpu. All compilation happens in Dolly."""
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

craft = project / "demos/craft"


def apply(directory, patch):
    subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", str(directory),
                    "-i", str(Path(patch).resolve())], check=True)


def unpack(pin, destination):
    temporary = destination.parent / "unpack"
    temporary.mkdir()
    with tarfile.open(download(pin["url"], pin["sha256"])) as archive:
        archive.extractall(temporary, filter="data")
    root, = temporary.iterdir()
    root.rename(destination)
    temporary.rmdir()


def stage(name, adapt, *inputs, files=()):
    """Stage demos/NAME's app, pinned by its config/sources.json, as build/NAME-source-parts:
    its archive in 40 MiB parts, unpacked by the recipe at /tmp/NAME-sources, and beside them
    the files the pins FILES name there ({"name", "url", "sha256"}). ADAPT(app) makes the
    app's own changes before the archive is made. An unchanged run stages nothing again."""
    config = project / "demos" / name / "config"
    parts = Path(f"build/{name}-source-parts")
    key = inputs_key(Path(__file__), craft / "platform", craft / "config", config, *inputs)
    if kept(parts, key):
        return
    staging = Path(f"build/{name}-sources")
    shutil.rmtree(staging, ignore_errors=True)
    staging.mkdir(parents=True)
    pins = json.loads((config / "sources.json").read_text())
    root = f"/tmp/{name}-sources"

    app = staging / name
    unpack(pins[name], app)
    lock_path = app / "Cargo.lock"
    revisions = {p.get("source", "").partition("#")[2] for p in tomllib.loads(lock_path.read_text())["package"]}
    git = staging / "git"
    git.mkdir()
    for pin in pins["git"]:
        assert pin["revision"] in revisions
        unpack(pin, git / pin["revision"])
    winit, = (git / pin["revision"] for pin in pins["git"] if "/storytold/winit/" in pin["url"])

    # Cargo fetches a git dependency even when a patch stands in for it. Each reference to a pinned
    # revision, in any manifest and whatever keys sit beside it, becomes its package's path in that
    # checkout, and the lock names the packages as paths. Other revisions are of crates outside the
    # lock's graph.
    def checkout(match):
        entry = match["entry"]
        package = re.search(r'package = "([\w-]+)"', entry)
        package = package[1] if package else match["name"]
        revision = re.search(r'rev = "([0-9a-f]{40})"', entry)[1]
        if not (git / revision).is_dir():
            return match[0]
        manifest, = (path for path in (git / revision).rglob("Cargo.toml")
                     if tomllib.loads(path.read_text()).get("package", {}).get("name") == package)
        directory = f"{root}/git/" + manifest.parent.relative_to(git).as_posix()
        entry = re.sub(r'git = "[^"\n]+"', f'path = "{directory}"', entry)
        entry = re.sub(r',? ?rev = "[0-9a-f]{40}"', "", entry)
        return f'{match["name"]} = {entry}'

    references = re.compile(r'^(?P<name>[\w-]+) = (?P<entry>\{[^}\n]*git = "[^"\n]+"[^}\n]*\})$', re.M)
    for manifest in [*sorted(app.rglob("Cargo.toml")), *sorted(git.rglob("Cargo.toml"))]:
        manifest.write_text(references.sub(checkout, manifest.read_text()))
    assert 'git = "' not in (app / "Cargo.toml").read_text()
    lock_path.write_text(re.sub(r'\nsource = "git\+[^"\n]+"| \(git\+[^)"\n]+\)', "", lock_path.read_text()))

    libc = lock_sdk_libc(lock_path)
    archives = vendor(lock_path, staging / "vendor", staging / "archives")
    apply(staging / "vendor" / libc[0], project / "demos/rust" / libc[1])
    # Dolly's target in crates that do not know it yet, as Codex's are patched
    # (demos/rust/config/patches): CRATE-VERSION.patch for that version, else CRATE.patch for any;
    # ring's and rustix's are the Rust demo's.
    patches = craft / "config/patches"
    rust = {crate: project / f"demos/rust/config/patches/{crate}.patch" for crate in ["ring", "rustix"]}
    for directory in sorted((staging / "vendor").iterdir()):
        crate, version = re.fullmatch(r"(.+)-(\d+\.\d+\.\d+.*)", directory.name).groups()
        for patch in [patches / f"{crate}-{version}.patch", patches / f"{crate}.patch", rust.get(crate)]:
            if patch is not None and patch.exists():
                apply(directory, patch)
                break
    # Dolly's platforms in winit and wgpu, as Godot's is in Godot: display@0 and input@0 for a
    # window, gpu@0 for the browser's WebGPU, and the window handle that names one to the other.
    platform = craft / "platform"
    shutil.copytree(platform / "winit", winit / "src/platform_impl/dolly", ignore=shutil.ignore_patterns("*.patch"))
    apply(winit, platform / "winit/winit.patch")
    wgpu, = (staging / "vendor").glob("wgpu-[0-9]*")
    shutil.copytree(platform / "wgpu", wgpu / "src/backend/dolly")
    adapt(app)
    # Locked on every platform and compiled on none of Dolly's: Windows bindings keep their
    # manifest and an empty library.
    for directory in (staging / "vendor").iterdir():
        if re.match(r"(winapi|windows)[-_]", directory.name):
            for path in directory.iterdir():
                if path.name not in {"Cargo.toml", ".cargo-checksum.json"}:
                    shutil.rmtree(path) if path.is_dir() else path.unlink()
            (directory / "src").mkdir()
            (directory / "src/lib.rs").touch()
    # cc 1.6 runs the compiler in an environment of its own, and a program whose PATH changed
    # Rust's std starts only by its path: searching PATH would take a fork, which Dolly does not
    # have. The image's compiler and archiver, named by their paths in place of the image's names.
    cargo_config(app, f"{root}/vendor", '[env]\nCC = { value = "/bin/cc", force = true }\n'
                 'AR = { value = "/bin/ar", force = true }\n')

    mappings = [(app, f"{root}/{name}"), (git, f"{root}/git"), (staging / "vendor", f"{root}/vendor"),
                tuple(crate_licences(archives, staging, f"/usr/share/licenses/{name}/crates"))]
    for directory, _ in mappings:
        for path in directory.rglob("*") if directory.is_dir() else []:
            if path.is_symlink():
                target = path.resolve()
                if not target.is_relative_to(staging.resolve()) or not target.is_file():
                    raise ValueError(f"unsupported source link: {path}")
                data = target.read_bytes()
                path.unlink()
                path.write_bytes(data)
    archive = Path(f"build/{name}-sources.tar")
    # The crates' test snapshots, which nothing builds, have names longer than a tar header holds.
    subprocess.run(["node", "scripts/build-source-tar.mjs", str(archive), "--exclude-suffix=.snap",
                    *[str(value) for mapping in mappings for value in mapping]], check=True)
    compressed = archive.with_suffix(".tar.gz")
    with archive.open("rb") as source, compressed.open("wb") as file:
        with gzip.GzipFile(filename="", mode="wb", fileobj=file, mtime=0) as output:
            shutil.copyfileobj(source, output)
    shutil.rmtree(parts, ignore_errors=True)
    parts.mkdir()
    with compressed.open("rb") as source:
        number = 0
        while data := source.read(40 * 1024 * 1024):
            (parts / f"sources-{number:02d}.part").write_bytes(data)
            number += 1
    print(f"{name} sources: {number} parts, {compressed.stat().st_size} bytes")
    archive.unlink()
    compressed.unlink()
    for pin in map(pins.get, files):
        shutil.copyfile(download(pin["url"], pin["sha256"]), parts / pin["name"])
    keep(parts, key)
