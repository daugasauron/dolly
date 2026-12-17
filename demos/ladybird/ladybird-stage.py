#!/usr/bin/env python3
"""Usage: ladybird-stage.py libs BUILD TARGET FRONTEND [NINJA-OPTION...]
       ladybird-stage.py link BUILD TARGET FRONTEND

Ladybird in two stages, so that an edit of its frontend costs the frontend's compile and the link.
libs: everything TARGET's link takes in but the objects of FRONTEND (a directory of the build, as
UI/Dolly), then, as link-lean.py, the objects the archives already hold and cargo's intermediates
deleted: the build tree stays, the stage's product.
link: every source of FRONTEND's directory compiled as its first object's command compiles that
one, and TARGET linked by its own command with them in place of FRONTEND's objects (each command the
last of ninja's for its output): a file added to the frontend needs no new libraries' stage, and
ninja itself does not run, whose times a snapshot's files need not keep."""
import subprocess
import sys
from pathlib import Path

stage, build, target, frontend, options = sys.argv[1], Path(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5:]


def ninja(*arguments):
    return subprocess.run(["ninja", "-C", str(build), *arguments], check=True, capture_output=True, text=True).stdout


def command(output):
    """Its own command."""
    return ninja("-t", "commands", output).splitlines()[-1]


def run(line):
    subprocess.run(["slop", "-c", line], cwd=build, check=True)


query = ninja("-t", "query", target).split("  input:", 1)[1].split("  outputs:", 1)[0].splitlines()[1:]
inputs = [name for line in query if (name := line.strip().removeprefix("||").removeprefix("|").strip())]
own = [name for name in inputs if name.startswith(f"{frontend}/") and name.endswith(".o")]
if stage == "libs":
    subprocess.run(["ninja", "-C", str(build), *options, *[name for name in inputs if name not in own]], check=True)
    kept = {(build / name).resolve() for name in inputs}
    freed = 0
    for path in build.rglob("*"):
        in_cargo = "cargo" in path.relative_to(build).parts
        if path.is_file() and path.resolve() not in kept and (path.suffix == ".o" or in_cargo and path.suffix != ".a"):
            freed += path.stat().st_size
            path.unlink()
    print(f"ladybird-stage: {len(inputs) - len(own)} inputs built, {freed >> 20} MiB of objects deleted", flush=True)
else:
    template, first = command(own[0]), Path(own[0]).name.removesuffix(".o")
    source = build / template.split(" -c ", 1)[1].split()[0]
    objects = []
    for path in sorted(source.parent.glob("*.cpp")):
        run(template.replace(f"/{first}", f"/{path.name}"))
        objects.append(own[0].replace(f"/{first}", f"/{path.name}"))
    link = command(target)
    for name in own:
        link = link.replace(f" {name}", "")
    run(link.replace(f" -o ", f" {' '.join(objects)} -o ", 1))
