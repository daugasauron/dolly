#!/usr/bin/env python3
"""Prepare DeckCraft's pinned sources for an offline Cargo build (demos/craft); all compilation
happens in Dolly."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "craft"))
from craft_sources import apply, craft, says_what_is_lost, stage  # noqa: E402

config = Path(__file__).resolve().parent / "config"

# Dolly's winit chooses the display itself and Dolly gives programs no browser: deckcraft.patch
# leaves out DeckCraft's choice between X11 and Wayland there, and eframe's links.


def adapt(deckcraft):
    says_what_is_lost(deckcraft)
    apply(deckcraft, config / "deckcraft.patch")


stage("deckcraft", adapt, Path(__file__), craft / "kept.rs")
