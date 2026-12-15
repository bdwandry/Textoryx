#!/usr/bin/env python3
"""make_textoryx_icon.py — the Textoryx application icon.

Source: Resources/AppIcon.master.png — the owner's art, committed as the
        master (1254x1254 RGB, no alpha: the icon is drawn as a rounded
        square on a black field).
Output: Resources/AppIcon.icns — the bundle icon (project.yml ships it as a
        resource, Sources/App/Info.plist names it through CFBundleIconFile,
        and tools/make_app_icon_catalog.py derives the asset-catalog slots
        from it).

This replaces tools/convert_app_icon.py, which built the icon from the
reference's PowerEditor/src/icons/npp.ico. That bitmap is Notepad++'s logo;
once the port is its own product it cannot also wear the upstream project's
mark, so the converter and the bitmap it produced are gone.

The master is not usable as an .icns as it stands, and two things are done to
it. Neither invents art — both are geometry:

  1. **The black field becomes transparent.** An app icon with black corners
     reads as a black square with a rounded picture pasted on it: the Dock,
     Finder and the Cmd-Tab switcher all show the square. The field is keyed
     out *geometrically*, not by colour: the icon's own rounded square is
     measured (the bounding box of pixels above a near-black threshold, and a
     least-squares circle fit of the top-left and bottom-right corners), and a
     rounded-rect mask of that exact box and radius is applied. A colour key
     would be wrong here — the art's own lower-right corner fades to almost
     black inside the icon, and a threshold would punch a hole in it.

  2. **The icon is re-fit to the macOS icon grid.** The art fills 93% of its
     canvas; the grid the platform uses (and the grid the icon this tool
     replaces was built on — its 128px slot measured 103x102 in 128) is 80%,
     centred. So each output size is composed on a transparent canvas of that
     size with the masked icon at 80%, downscaled with Lanczos.

Sizes: every slot macOS defines — 16, 32, 64, 128, 256, 512, 1024 px, mapped
onto the ten iconset slots. The master is 1254 px, so every slot is a
*downscale*; the icon this replaces topped out at 256 px and had to reuse its
largest bitmap for the 512/1024 slots.

Usage: python3 tools/make_textoryx_icon.py
"""
import math
import os
import subprocess
import tempfile

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MASTER = os.path.join(REPO, "Resources", "AppIcon.master.png")
OUT = os.path.join(REPO, "Resources", "AppIcon.icns")

# The macOS grid: the icon's rounded square occupies this fraction of the
# canvas, centred (see the module docstring).
FILL = 0.80
# Pixels above this luminance are art, not field. 12 of 255: the field is pure
# black (0,0,0 measured at all four corners) and the faintest glow beside the
# icon's edge measures 17.
FIELD_MAX = 12
# Mask supersampling, for an antialiased edge at 16 px as much as at 1024.
SUPERSAMPLE = 4

# (px, iconset slot) — the full macOS grid, in iconutil's naming: the slot name
# is the point size, and @2x doubles it, so the bitmap sizes are 16, 32, 32, 64,
# 128, 256, 256, 512, 512, 1024.
SLOTS = ((16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
         (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
         (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
         (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
         (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png"))


def measure(img):
    """The icon's own rounded square inside the master: (x0, y0, side, radius).

    The box is the bounding box of non-field pixels. The radius is a
    least-squares circle fit of the corner profiles, which is what lets the
    mask hug the art instead of cutting into it: the fitted 275 px on a 1170 px
    square is 0.235 of the side, close to the platform's 0.2237 but not equal,
    and the difference is a visible sliver shaved off the corner.
    """
    g = img.convert("L")
    w, h = g.size
    px = g.load()
    xs = [x for x in range(w) if any(px[x, y] > FIELD_MAX for y in range(0, h, 2))]
    ys = [y for y in range(h) if any(px[x, y] > FIELD_MAX for x in range(0, w, 2))]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    side = min(x1 - x0 + 1, y1 - y0 + 1)

    # Corner profile: the first non-field pixel walking in from each edge, over
    # the corner's arc only (the straight part of the edge carries no radius
    # information). Then fit the circle through those points, with its centre
    # pinned at (x0 + r, y0 + r) — the arc is tangent to the box — which leaves
    # one unknown, r, and a ternary search is enough.
    def first_from_left(y):
        x = x0
        while x <= x1 and px[x, y] <= FIELD_MAX:
            x += 1
        return x

    def first_from_top(x):
        y = y0
        while y <= y1 and px[x, y] <= FIELD_MAX:
            y += 1
        return y

    arc = side // 3
    pts = [(x, first_from_top(x)) for x in range(x0, x0 + arc)]
    pts += [(first_from_left(y), y) for y in range(y0, y0 + arc)]
    pts = [(x, y) for (x, y) in pts if x <= x1 and y <= y1]

    def resid(r):
        cx, cy = x0 + r, y0 + r
        return sum((math.hypot(x - cx, y - cy) - r) ** 2 for x, y in pts) / len(pts)

    lo, hi = float(side) * 0.05, float(side) * 0.49
    for _ in range(200):                      # ternary search, unimodal here
        m1, m2 = lo + (hi - lo) / 3, hi - (hi - lo) / 3
        if resid(m1) < resid(m2):
            hi = m2
        else:
            lo = m1
    r = (lo + hi) / 2
    return x0, y0, side, r


def masked_art(img):
    """The master, cropped to its own rounded square and given an alpha."""
    x0, y0, side, radius = measure(img)
    big = img.crop((x0, y0, x0 + side, y0 + side)).convert("RGBA")
    n = side * SUPERSAMPLE
    mask = Image.new("L", (n, n), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, n - 1, n - 1],
                                           radius=int(round(radius * SUPERSAMPLE)),
                                           fill=255)
    mask = mask.resize((side, side), Image.LANCZOS)
    big.putalpha(mask)
    print("master %dx%d: icon square at (%d,%d) %d px, corner radius %.1f px "
          "(%.4f of the side)" % (img.width, img.height, x0, y0, side, radius,
                                  radius / side))
    return big


def compose(art, px):
    """One slot: the masked icon at FILL of a transparent px x px canvas."""
    canvas = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    side = int(round(px * FILL))
    icon = art.resize((side, side), Image.LANCZOS)
    off = (px - side) // 2
    canvas.alpha_composite(icon, (off, off))
    return canvas


def main():
    if not os.path.exists(MASTER):
        raise SystemExit("missing %s — the master art of record" % MASTER)
    art = masked_art(Image.open(MASTER).convert("RGB"))

    with tempfile.TemporaryDirectory() as td:
        iconset = os.path.join(td, "AppIcon.iconset")
        os.makedirs(iconset)
        for px, name in SLOTS:
            compose(art, px).save(os.path.join(iconset, name), "PNG")
        subprocess.run(["iconutil", "-c", "icns", "-o", OUT, iconset], check=True)

    print("wrote %s (%d bytes, %d slots, %.0f%% fill)"
          % (os.path.relpath(OUT, REPO), os.path.getsize(OUT), len(SLOTS),
             FILL * 100))
    print("next: python3 tools/make_app_icon_catalog.py — the asset-catalog slots "
          "come from the .icns, so it must run after this one.")


if __name__ == "__main__":
    main()
