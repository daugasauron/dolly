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
    # Dolly takes the browser build of the telemetry (no Sentry, no pings, no update check) and of
    # the assistant's crate (no HTTP transport): every cfg that names wasm32 there names Dolly too.
    for crate in ["newera-telemetry", "newera-agent"]:
        for path in [newera / "crates" / crate / "Cargo.toml", *sorted((newera / "crates" / crate / "src").rglob("*.rs"))]:
            path.write_text(path.read_text().replace(
                'target_arch = "wasm32"', 'any(target_arch = "wasm32", target_os = "emscripten")'))
    apply(newera, config / "newera.patch")


# A model to import: Wayfair's Damask chair from the glTF sample assets (CC BY 4.0).
stage("newera", adapt, Path(__file__), files=["chair"])
