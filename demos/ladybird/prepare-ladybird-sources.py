#!/usr/bin/env python3
"""Stage Ladybird's pinned tree, its locked crates and the dependencies Dolly has no package of, for
an offline build in Dolly. Where upstream's build runs Perl (OpenSSL's Configure) or a shell script
(libedit's makelist), the host runs it here; all compilation happens in Dolly."""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tarfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "rust"))
from rust_sources import cargo_config, inputs_key, keep, kept, lock_sdk_libc, project, vendor  # noqa: E402

demo = project / "demos/ladybird"
parts = project / "build/ladybird-source-parts"
key = inputs_key(Path(__file__), demo / "source-pins.sh", demo / "ladybird-dolly.patch", demo / "CMakeLists.txt",
                 demo / "deps.mk", demo / "libedit-config.h", demo / "openssl-dolly.conf")
if kept(parts, key):
    sys.exit()
stage = project / "build/ladybird-sources"
shutil.rmtree(stage, ignore_errors=True)
shutil.rmtree(parts, ignore_errors=True)
parts.mkdir(parents=True)


def unpack(pin, destination):
    archive = subprocess.run(["bash", "scripts/fetch-pinned-archive.sh", pin], cwd=project, check=True,
                             capture_output=True, text=True).stdout.strip()
    temporary = stage / "unpack"
    temporary.mkdir(parents=True)
    with tarfile.open(archive) as source:
        source.extractall(temporary, filter="data")
    root, = temporary.iterdir()
    destination.parent.mkdir(parents=True, exist_ok=True)
    root.rename(destination)
    temporary.rmdir()
    return destination


def run(*command, cwd):
    subprocess.run(command, cwd=cwd, check=True, stdin=subprocess.DEVNULL)


def pack(name, root, *options):
    run("node", "scripts/build-source-tar.mjs", str(parts / name), *options, str(root), "/" + str(root.relative_to(stage)),
        cwd=project)


# Ladybird: the tree without its tests, documentation and CI; Dolly's patch; Dolly's top level.
source = unpack("ladybird", stage / "tmp/ladybird/source")
for unused in ["Tests", "Documentation", ".github", ".devcontainer"]:
    shutil.rmtree(source / unused)
run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(demo / "ladybird-dolly.patch"), cwd=source)
shutil.copyfile(demo / "CMakeLists.txt", source / "CMakeLists.txt")
crate, libc_patch = lock_sdk_libc(source / "Cargo.lock")
vendored = stage / "tmp/ladybird/vendor"
vendor(source / "Cargo.lock", vendored, stage / "crates")
run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(project / "demos/rust" / libc_patch), cwd=vendored / crate)
cargo_config(source, "/tmp/ladybird/vendor")
pack("source.tar.gz", source)
# The crates' test snapshots, which nothing builds, have names longer than a tar header holds.
pack("vendor.tar.gz", vendored, "--exclude-suffix=.snap")

# The dependencies, built by deps.mk in Dolly.
deps = stage / "tmp/ladybird/deps"
icu = unpack("ladybird_icu", stage / "icu")
for part in ["common", "i18n", "stubdata"]:
    shutil.copytree(icu / "source" / part, deps / "icu/source" / part)
(deps / "icu/source/data/in").mkdir(parents=True)
shutil.copyfile(icu / "source/data/in/icudt78l.dat", deps / "icu/source/data/in/icudt78l.dat")
shutil.copyfile(icu / "LICENSE", deps / "icu/LICENSE")
# ICU's bundled double-conversion lists processors with IEEE doubles, wasm32 but not wasm64 (as
# demos/zero-ad's ICU 68.2).
utils = deps / "icu/source/i18n/double-conversion-utils.h"
listed = "defined(__EMSCRIPTEN__) || defined(__wasm32__)\n"
assert utils.read_text().count(listed) == 1
utils.write_text(utils.read_text().replace(listed, "defined(__EMSCRIPTEN__) || defined(__wasm32__) || defined(__wasm64__)\n"))
openssl = unpack("openssl", stage / "openssl")
run("perl", "Configure", f"--config={demo / 'openssl-dolly.conf'}", "dolly-wasm64", "no-asm", "no-shared", "no-dso",
    "no-module", "no-engine", "no-tests", "no-docs", "no-threads", "no-afalgeng", "no-secure-memory", "no-apps",
    "no-ui-console", cwd=openssl)
run("make", "build_generated", cwd=openssl)
shutil.copytree(openssl / "include", deps / "openssl/include")
shutil.copyfile(openssl / "LICENSE.txt", deps / "openssl/LICENSE.txt")
for pin, name in [("simdutf", "simdutf"), ("simdjson", "simdjson"), ("fast_float", "fast_float"),
                  ("mimalloc", "mimalloc"), ("libtommath", "ltm"), ("libedit", "libedit")]:
    unpack(pin, deps / name)
for unused in ["simdjson/jsonexamples", "simdjson/benchmark", "simdjson/tests", "simdjson/dependencies",
               "simdjson/singleheader/singleheader.zip", "simdutf/tests", "simdutf/benchmarks"]:
    path = deps / unused
    shutil.rmtree(path) if path.is_dir() else path.unlink()
tables = deps / "libedit/src"
for table in ["vi", "emacs", "common"]:
    (tables / f"{table}.h").write_bytes(subprocess.run(["sh", "makelist", "-h", f"{table}.c"], cwd=tables,
                                                       check=True, capture_output=True).stdout)
for flag, table in [("-fh", "fcns"), ("-fc", "func")]:
    (tables / f"{table}.h").write_bytes(subprocess.run(["sh", "makelist", flag, "vi.h", "emacs.h", "common.h"],
                                                       cwd=tables, check=True, capture_output=True).stdout)
(tables / "help.h").write_bytes(subprocess.run(["sh", "makelist", "-bh", "vi.c", "emacs.c", "common.c"],
                                               cwd=tables, check=True, capture_output=True).stdout)
shutil.copyfile(demo / "libedit-config.h", deps / "libedit/config.h")
shutil.copyfile(demo / "deps.mk", deps / "deps.mk")
# Every licence and notice of what js links, at the paths the package ships them: the
# dependencies' and each vendored crate's own.
licences = deps / "licenses"
notice = re.compile(r"(?i:licen[cs]e|copying|copyright|notice|unlicense).*")
for directory in [*(deps / name for name in ["icu", "openssl", "simdutf", "simdjson", "fast_float", "mimalloc", "ltm",
                                             "libedit"]), *sorted(vendored.iterdir())]:
    owner = "crates/" + directory.name if directory.parent == vendored else directory.name
    for path in sorted(directory.iterdir()):
        if path.is_file() and notice.fullmatch(path.name):
            (licences / owner).mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, licences / owner / path.name)
pack("deps.tar.gz", deps)
shutil.rmtree(stage)
keep(parts, key)
