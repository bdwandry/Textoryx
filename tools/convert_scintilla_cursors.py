#!/usr/bin/env python3
"""convert_scintilla_cursors.py — the two Scintilla cursors (Tier: pixel-verbatim).

Sources (vendored Scintilla, read-only):  Vendor/scintilla/cocoa/res/
                                              mac_cursor_busy.png     32x32px
                                              mac_cursor_busy@2x.png  64x64px
                                              mac_cursor_flipped.png  32x32px
                                              mac_cursor_flipped@2x.png 64x64px
Output: Resources/mac_cursor_busy.tiff, Resources/mac_cursor_flipped.tiff
        (registered in project.yml, so they land in Contents/Resources).

Why these files exist at all: +[ScintillaView initialize]
(Vendor/scintilla/cocoa/ScintillaView.mm:1250-1271) reads them out of the
bundle —

    NSString *path = [bundle pathForResource:@"mac_cursor_busy" ofType:@"tiff"
                                 inDirectory:nil];

— and when the lookup fails it logs `Wait cursor is invalid.` /
`Reverse arrow cursor is invalid.` and falls back to `[NSCursor arrowCursor]`.
The bundle never shipped them, so every launch logged both lines and
SCI_SETCURSOR's wait and reverse-arrow shapes (ScintillaView.mm:55-66, the
CursorShape::Wait / ::ReverseArrow entries) drew the arrow instead. The art
arrived at Phase 71 as PNGs in the vendored tree and was never bundled, and
the code asks for a TIFF, so a PNG of the right name would not have been found
either. `Vendor/scintilla` is never edited, so the fix is to ship what the
code asks for.

Why the @2x art, written at 144 dpi: the code loads an explicit path, so the
`@2x` filename convention never applies and NSImage sizes the file from its
own dpi. The vendor's 32px/72dpi PNG therefore loads as a 32pt image, and the
hot spots the code passes — NSMakePoint(2, 2) and NSMakePoint(15, 2) — are
written against that 32pt geometry (the flipped arrow's content is the
16x24-point region of a 32-point canvas, its tip at x=16). The 64px @2x art
written at 144 dpi loads as 32pt as well — same size, same hot-spot geometry,
same pixels — and is 1:1 on a Retina display instead of upscaled. No
resampling, no re-drawing: each output frame is the vendor's bitmap with a dpi
tag.

Usage: python3 tools/convert_scintilla_cursors.py
"""
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
SRC = os.path.join(REPO, "Vendor", "scintilla", "cocoa", "res")
OUT = os.path.join(REPO, "Resources")

# ScintillaView.mm:1254 and :1263 ask for these two names, extension included.
CURSORS = ("mac_cursor_busy", "mac_cursor_flipped")


def convert(name):
    """The vendor @2x bitmap, tagged 144 dpi so it loads at the 32pt the
    hot spots assume. Written as a single-frame RGBA TIFF (LZW, lossless —
    the alpha channel is the cursor's shape)."""
    src = os.path.join(SRC, name + "@2x.png")
    dst = os.path.join(OUT, name + ".tiff")
    with Image.open(src) as im:
        assert im.size == (64, 64), (src, im.size)
        rgba = im.convert("RGBA")
        rgba.save(dst, format="TIFF", dpi=(144, 144), compression="tiff_lzw")
    print("%s -> %s (%dx%d px @144dpi = 32pt, %d bytes)"
          % (os.path.relpath(src, REPO), os.path.relpath(dst, REPO),
             rgba.width, rgba.height, os.path.getsize(dst)))


def main():
    for name in CURSORS:
        convert(name)


if __name__ == "__main__":
    main()
