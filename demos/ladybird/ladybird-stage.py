#!/usr/bin/env python3
"""Usage: ladybird-stage.py libs BUILD TARGET FRONTEND [NINJA-OPTION...]
       ladybird-stage.py link BUILD TARGET FRONTEND

Ladybird in two stages, so that an edit of its frontend costs the frontend's compile and the link.
libs: everything TARGET's link takes in but the objects of FRONTEND (a directory of the build, as
UI/Dolly), then, as link-lean.py, the objects the archives already hold and cargo's intermediates
deleted: the build tree stays, the stage's product.
link: FRONTEND's objects compiled and TARGET linked, each by its own command (the last of ninja's
commands for it); ninja itself does not run, whose times a snapshot's files need not keep."""
import subprocess
import sys
from pathlib import Path

stage, build, target, frontend, options = sys.argv[1], Path(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5:]


def ninja(*arguments):
    return subprocess.run(["ninja", "-C", str(build), *arguments], check=True, capture_output=True, text=True).stdout


def command(output):
    """Its own command, run in the build."""
    line = ninja("-t", "commands", output).splitlines()[-1]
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
    for name in own:
        command(name)
    command(target)
