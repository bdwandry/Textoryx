#!/usr/bin/env python3
"""convert_dock_icons.py — docked-caption close button art.

Converts the two Win32 bitmaps the Windows DockingCont::drawCaptionItem blits
(PowerEditor/src/WinControls/DockingWnd/CloseUp.bmp / CloseDown.bmp, 12x12
classic 3D buttons with a dark ✕ glyph) into 1x/2x PNGs under
Resources/docking/ for the macOS NppDockingContainerView caption.

The BMPs are plain 24bpp RGB (no mask); they are copied pixel-verbatim at 1x
and nearest-neighbour doubled at 2x (same policy as
convert_toolbar_icons.py / convert_tab_icons.py — Tier-1 asset conversion).

Usage: python3 tools/convert_dock_icons.py [reference_root]
"""
import os
import sys

from PIL import Image

REF = sys.argv[1] if len(sys.argv) > 1 else \
    os.path.join(os.path.dirname(__file__), "..", "..", "notepad-plus-plus")
SRC = os.path.join(REF, "PowerEditor", "src", "WinControls", "DockingWnd")
OUT = os.path.join(os.path.dirname(__file__), "..", "Resources", "docking")

MAP = {
    "CloseUp.bmp": "dock-close-up",
    "CloseDown.bmp": "dock-close-down",
}


def convert(src_dir: str, out_dir: str) -> None:
    os.makedirs(out_dir, exist_ok=True)
    for src_name, stem in MAP.items():
        im = Image.open(os.path.join(src_dir, src_name)).convert("RGB")
        im.save(os.path.join(out_dir, stem + ".png"))
        up = im.resize((im.width * 2, im.height * 2), Image.NEAREST)
        up.save(os.path.join(out_dir, stem + "@2x.png"))
        print(f"{src_name} {im.size} -> {stem}.png + {stem}@2x.png")


if __name__ == "__main__":
    convert(SRC, OUT)
