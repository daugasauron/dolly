#!/usr/bin/env python3
"""Stage Ladybird's pinned tree, its locked crates and the dependencies Dolly has no package of, for
an offline build in Dolly. Where upstream's build runs Perl (OpenSSL's Configure) or a shell script
(libedit's makelist), the host runs it here; all compilation happens in Dolly."""
import os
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
# Each archive the staging unpacks, keyed by its pin's checksum wherever in Dolly the pin is set:
# one another demo sets (libwebp, the tools demo's) changes the staging as Ladybird's own do.
pins = ["ladybird", "ladybird_icu", "openssl", "simdutf", "simdjson", "fast_float", "mimalloc", "libtommath",
        "libedit", "skia", "libpsl", "woff2", "libwebp", "libavif", "dav1d", "libjxl", "highway", "lcms2", "sdl3",
        "ladybird_wuffs", "ladybird_libpng", "libpng_apng", "angle", "hsts_preload"]
checksums = subprocess.run(["bash", "-c", 'source config/source-pins.sh; for pin; do key="DOLLY_${pin^^}_SHA256"; '
                            'echo "${!key:?$pin has no checksum}"; done', "pins", *pins],
                           cwd=project, check=True, capture_output=True, text=True).stdout.split()
key = inputs_key(*checksums, Path(__file__), demo / "source-pins.sh", demo / "ladybird-dolly.patch", demo / "ladybird-fixes.patch",
                 demo / "dolly-thread-local.py", demo / "CMakeLists.txt", demo / "gles-entry-points.py", demo / "link-lean.py",
                 demo / "deps.mk", demo / "libedit-config.h", demo / "openssl-dolly.conf", demo / "skia-dolly.patch",
                 demo / "browser-deps.slop", demo / "highway-dolly.patch",
                 demo / "libjxl-dolly.patch")
if kept(parts, key):
    sys.exit()
stage = project / "build/ladybird-sources"
shutil.rmtree(stage, ignore_errors=True)
shutil.rmtree(parts, ignore_errors=True)
parts.mkdir(parents=True)


def archive(pin):
    assert pin in pins, f"{pin} is not among the pins the staging's key holds"
    return subprocess.run(["bash", "scripts/fetch-pinned-archive.sh", pin], cwd=project, check=True,
                          capture_output=True, text=True).stdout.strip()


def unpack(pin, destination):
    temporary = stage / "unpack"
    temporary.mkdir(parents=True)
    with tarfile.open(archive(pin)) as source:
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
# The crash fixes the desktop agent finds (ladybird-fixes.patch, over Dolly's), then each helper's
# static storage made its own (dolly-thread-local.py).
if (demo / "ladybird-fixes.patch").stat().st_size:
    run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(demo / "ladybird-fixes.patch"), cwd=source)
run(sys.executable, "-I", str(demo / "dolly-thread-local.py"), str(source), cwd=source)
shutil.copyfile(demo / "CMakeLists.txt", source / "CMakeLists.txt")
shutil.copyfile(demo / "gles-entry-points.py", source / "gles-entry-points.py")
shutil.copyfile(demo / "link-lean.py", source / "link-lean.py")
crate, libc_patch = lock_sdk_libc(source / "Cargo.lock")
vendored = stage / "tmp/ladybird/vendor"
vendor(source / "Cargo.lock", vendored, stage / "crates")
run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(project / "demos/rust" / libc_patch), cwd=vendored / crate)
# rustix casts dev_t to Emscripten's 32 bits; Dolly's libc has musl's 64 (as for fd and cargo).
for rustix in sorted(vendored.glob("rustix-1.*")):
    run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(project / "demos/rust/config/patches/rustix.patch"), cwd=rustix)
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
# Perl's hash order is random per run, and Configure writes its Makefile's lists in it.
os.environ["PERL_HASH_SEED"] = "0"
# The configuration beside the sources, named relatively: Configure writes the path it is given into the
# Makefile, and so the tarball, which then names this checkout.
shutil.copy(demo / "openssl-dolly.conf", openssl / "openssl-dolly.conf")
run("perl", "Configure", "--config=openssl-dolly.conf", "dolly-wasm64", "--prefix=/usr", "--openssldir=/etc/ssl", "no-asm", "no-shared", "no-dso",
    "no-module", "no-engine", "no-tests", "no-docs", "no-afalgeng", "no-secure-memory", "no-apps",
    "no-ui-console", cwd=openssl)
# Every source its Makefile generates with Perl (its build information with the time a reproducible
# build gives it), so that Dolly's make only compiles.
makefile = (openssl / "Makefile").read_text().replace("\\\n", " ")
generated = [name for listed in re.findall(r"^GENERATED(?:_MANDATORY)?=(.*)$", makefile, re.M) for name in listed.split()
             if name.endswith((".h", ".c", ".inc"))]
subprocess.run(["make", *generated], cwd=openssl, check=True, stdin=subprocess.DEVNULL,
               env={**os.environ, "SOURCE_DATE_EPOCH": "0"})
# The configured tree, its Makefile and generated files with it: Dolly's make builds the libraries.
shutil.copytree(openssl, deps / "openssl", ignore=shutil.ignore_patterns("test", "doc", "fuzz", "demos", "apps", "external",
                                                                        "*.pod", "*.md"))
# configdata.pm names the directory Configure ran in, which would name this checkout: it names the
# one the sources have in Dolly.
configdata = deps / "openssl/configdata.pm"
configdata.write_text(configdata.read_text().replace(str(openssl.resolve()), "/tmp/ladybird/deps/openssl"))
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

# The browser's: Skia (patched, without its tests, documentation and CI), ANGLE's headers, the
# libraries its vcpkg.json names, each built by its own build in Dolly (browser-deps.slop).
skia = unpack("skia", stage / "tmp/skia")
for unused in ["resources", "site", "infra", "platform_tools", "docs", "demos.skia.org", "bazel"]:
    shutil.rmtree(skia / unused)
for path in [*skia.rglob("*")]:
    if path.is_symlink():
        path.unlink()
run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(demo / "skia-dolly.patch"), cwd=skia)
pack("skia.tar.gz", skia, "--exclude-suffix=.png")
browser = stage / "tmp/ladybird/deps2"
for pin in ["libpsl", "woff2", "libwebp", "libavif", "dav1d", "libjxl", "highway", "lcms2", "sdl3"]:
    unpack(pin, browser / pin)
unpack("ladybird_wuffs", browser / "wuffs")
unpack("ladybird_libpng", browser / "libpng")
run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(demo / "highway-dolly.patch"), cwd=browser / "highway")
run("patch", "--batch", "--fuzz=0", "-p1", "-i", str(demo / "libjxl-dolly.patch"), cwd=browser / "libjxl")
apng = archive("libpng_apng")
subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-d", str(browser / "libpng")], check=True,
               input=subprocess.run(["gzip", "-dc", apng], check=True, capture_output=True).stdout)
angle = unpack("angle", stage / "angle")
shutil.copytree(angle / "include", browser / "angle/include")
shutil.copyfile(angle / "LICENSE", browser / "angle/LICENSE")
hsts = archive("hsts_preload")
(browser / "HSTSPreload").mkdir()
shutil.copyfile(hsts, browser / "HSTSPreload/transport_security_state_static.json")
# libjxl adds its tools directory whether it builds them or not.
for unused in ["libjxl/testdata", "sdl3/test", "highway/g3doc", "libavif/tests", "libwebp/examples",
               "libpsl/tests", "libpsl/fuzz", *(f"libavif/third_party/{path.name}" for path in (browser / "libavif/third_party").iterdir()
                                                if path.name != "libyuv")]:
    shutil.rmtree(browser / unused, ignore_errors=True)
for path in [*browser.rglob("*")]:
    if path.is_symlink():
        path.unlink()
shutil.copyfile(demo / "browser-deps.slop", browser / "build.slop")
for directory in [*sorted(path for path in browser.iterdir() if path.is_dir()), skia]:
    for path in sorted(directory.iterdir()):
        if path.is_file() and notice.fullmatch(path.name):
            (browser / "licenses" / directory.name).mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, browser / "licenses" / directory.name / path.name)
pack("browser-deps.tar.gz", browser)
shutil.rmtree(stage)
keep(parts, key)
