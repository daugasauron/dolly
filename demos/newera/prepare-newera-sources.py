#!/usr/bin/env python3
"""Prepare 3D New Era AI's pinned sources for an offline Cargo build, staged as ArtCraft's apps
are (demos/craft), with Dolly's platforms in winit and wgpu; all compilation happens in Dolly."""
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "craft"))
from craft_sources import apply, project, stage  # noqa: E402

config = project / "demos/newera/config"


def adapt(newera):
    # The archive's one link to a directory (the desktop plugin's skills) as a copy of it.
    skills = newera / "plugin-desktop/skills"
    target = skills.resolve()
    skills.unlink()
    shutil.copytree(target, skills)
    if (config / "newera.patch").exists():
        apply(newera, config / "newera.patch")


stage("newera", adapt, Path(__file__))
