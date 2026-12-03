#!/usr/bin/env python3
"""Prepare PhotoCraft's pinned sources for an offline Cargo build (demos/craft); all compilation
happens in Dolly."""
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "craft"))
from craft_sources import apply, project, stage  # noqa: E402

platform = project / "demos/photocraft/platform"


# PhotoCraft's files from and to the browser page: upload@0 opens, download@0 offers saves; the
# C calls are a crate of their own, as the workspace's one other is.
def adapt(photocraft):
    shutil.copytree(platform / "dolly-page", photocraft / "crates/dolly-page")
    shutil.copy(platform / "dolly_page.rs", photocraft / "apps/photocraft/src")
    apply(photocraft, platform / "photocraft.patch")


# The picture the demo opens, Hokusai's Great Wave, in the public domain.
stage("photocraft", adapt, Path(__file__), platform, files=["sample"])
