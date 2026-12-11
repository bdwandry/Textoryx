#!/usr/bin/env python3
"""convert_app_icon.py — the original application icon (Tier: pixel-verbatim).

Source (reference repo, read-only):  PowerEditor/src/icons/npp.ico
Output: Resources/AppIcon.icns (registered via project.yml CFBundleIconFile).

The ICO carries 16/32/48/64/128/256 entries (32bpp PNG/DIB). Each entry is
extracted with Pillow and written into an .iconset with the macOS naming
convention (@1x = pt, @2x = 2x px); iconutil then packages the .icns. The
bitmaps are copied verbatim — no re-drawing, no resampling (macOS sizes it
down from 512/1024 slots by taking the largest available: 256 → @2x 128pt).

Usage: python3 tools/convert_app_icon.py [path-to-reference-repo]
"""
import os
import struct
import subprocess
import sys
import tempfile

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
REF = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(REPO), "notepad-plus-plus")
SRC = os.path.join(REF, "PowerEditor", "src", "icons", "npp.ico")
OUT = os.path.join(REPO, "Resources", "AppIcon.icns")


def dib_to_rgba(d, off):
    """32bpp bottom-up DIB (height doubled for the 1bpp AND mask, as stored
    in ICO entries) -> (w, h, PIL.Image). Same decoder as
    tools/convert_tab_icons.py (bit 1 of the AND mask = transparent)."""
    size, w, h2, _planes, bpp, _imgsize = struct.unpack_from("<IiiHHI", d, off)
    h = abs(h2) // 2
    assert bpp == 32, off
    px = off + size
    img = Image.new("RGBA", (w, h))
    out = img.load()
    for y in range(h):                      # bottom-up colour rows
        for x in range(w):
            b, g, r, a = struct.unpack_from("<4B", d, px + (h - 1 - y) * w * 4 + x * 4)
            out[x, y] = (r, g, b, a)
    mask_off = px + h * w * 4
    stride = ((w + 31) // 32) * 4
    if mask_off + h * stride <= len(d):
        for y in range(h):
            mrow = d[mask_off + y * stride: mask_off + y * stride + stride]
            for x in range(w):
                if (mrow[x // 8] >> (7 - x % 8)) & 1:
                    r, g, b, _ = out[x, y]
                    out[x, y] = (r, g, b, 0)
    return w, h, img


def extract_entries(path):
    """Multi-entry ICO -> {px_size: PIL.Image}. Entries are either
    PNG-compressed (decoded verbatim) or 32bpp DIB (decoded above)."""
    d = open(path, "rb").read()
    assert struct.unpack_from("<HHH", d, 0)[1] == 1, path   # type == icon
    count = struct.unpack_from("<H", d, 4)[0]
    out = {}
    # Walk LAST -> FIRST: npp.ico stores legacy 8bpp indexed entries first
    # and the 32bpp-alpha/PNG ones after; prefer the richest per size.
    for i in reversed(range(count)):
        w, h = struct.unpack_from("<BB", d, 6 + i * 16)
        px = w or 256
        off = struct.unpack_from("<I", d, 6 + i * 16 + 12)[0]
        if px in out:
            continue
        if d[off:off + 4] == b"\x89PNG":
            import io
            out[px] = Image.open(io.BytesIO(d[off:off + struct.unpack_from('<I', d, 6 + i * 16 + 8)[0]])).convert("RGBA")
        else:
            _, _, img = dib_to_rgba(d, off)
            out[px] = img
    return out


def main():
    entries = extract_entries(SRC)
    print(f"{SRC}: sizes {sorted(entries)}")

    # Slot list: (px size, iconset file). A 32px bitmap serves both the
    # 16pt@2x and the 32pt@1x slots; 64px serves 32pt@2x — standard grid.
    slot = [(16, "icon_16x16.png"),
            (32, "icon_16x16@2x.png"), (32, "icon_32x32.png"),
            (64, "icon_32x32@2x.png"),
            (128, "icon_128x128.png"), (256, "icon_128x128@2x.png")]

    with tempfile.TemporaryDirectory() as td:
        iconset = os.path.join(td, "AppIcon.iconset")
        os.makedirs(iconset)
        for px, name in slot:
            img = entries.get(px)
            if img is None:
                continue
            img.save(os.path.join(iconset, name), "PNG")
        # The ICO tops out at 256px; duplicate it into the 512/1024 slots so
        # iconutil accepts the set (documented adaptation — no upsampling
        # math invented, the same bitmap is reused).
        import shutil
        b256 = os.path.join(iconset, "icon_128x128@2x.png")
        shutil.copy(b256, os.path.join(iconset, "icon_256x256.png"))
        shutil.copy(b256, os.path.join(iconset, "icon_256x256@2x.png"))

        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        subprocess.run(["iconutil", "-c", "icns", "-o", OUT, iconset], check=True)
    print(f"wrote {OUT} ({os.path.getsize(OUT)} bytes)")


if __name__ == "__main__":
    main()
