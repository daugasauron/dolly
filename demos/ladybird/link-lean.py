#!/usr/bin/env python3
"""Usage: link-lean.py BUILD TARGET [NINJA-OPTION...]

Builds TARGET of the ninja build in BUILD with less memory at its link: first everything its link
step takes in, then the object files archives already hold and cargo's intermediates are deleted,
then the link runs. Dolly's filesystem is in the memory the build has, beside the linker's copy of
its inputs."""
import subprocess
import sys
from pathlib import Path

build, target, options = Path(sys.argv[1]), sys.argv[2], sys.argv[3:]


def ninja(*arguments):
    return subprocess.run(["ninja", "-C", str(build), *arguments], check=True, capture_output=True, text=True).stdout


query = ninja("-t", "query", target).split("  input:", 1)[1].split("  outputs:", 1)[0].splitlines()[1:]
inputs = [name for line in query if (name := line.strip().removeprefix("||").removeprefix("|").strip())]
subprocess.run(["ninja", "-C", str(build), *options, *inputs], check=True)

kept = {(build / name).resolve() for name in inputs}
freed = 0
for path in build.rglob("*"):
    in_cargo = "cargo" in path.relative_to(build).parts
    if path.is_file() and path.resolve() not in kept and (path.suffix == ".o" or in_cargo and path.suffix != ".a"):
        freed += path.stat().st_size
        path.unlink()
print(f"link-lean: deleted {freed >> 20} MiB of objects and cargo's intermediates", flush=True)

link = ninja("-t", "commands", target).splitlines()[-1]
sys.exit(subprocess.run(["slop", "-c", link], cwd=build).returncode)
