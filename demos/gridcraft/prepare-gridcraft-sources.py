#!/usr/bin/env python3
"""Prepare GridCraft's pinned sources for an offline Cargo build (demos/craft), and zenity's, a
member of its workspace by its place there (apps/*); all compilation happens in Dolly."""
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "craft"))
from craft_sources import craft, stage  # noqa: E402

stage("gridcraft", lambda gridcraft: shutil.copytree(craft / "zenity", gridcraft / "apps/zenity"),
      Path(__file__), craft / "zenity")
