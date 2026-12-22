#!/usr/bin/env python3
"""Prepare WordCraft's pinned sources for an offline Cargo build (demos/craft); all compilation
happens in Dolly."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "craft"))
from craft_sources import apply, craft, says_what_is_lost, stage  # noqa: E402

config = Path(__file__).resolve().parent / "config"

# Dolly's clipboard is the page's and its winit chooses the display itself: WordCraft leaves out
# its Wayland and X11 clipboard readers there already, and wordcraft.patch leaves out the crates
# they read with and the display server's choice too.


def adapt(wordcraft):
    says_what_is_lost(wordcraft)
    apply(wordcraft, config / "wordcraft.patch")


stage("wordcraft", adapt, Path(__file__), craft / "kept.rs")
