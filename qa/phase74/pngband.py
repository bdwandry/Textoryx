#!/usr/bin/env python3
"""pngband.py — what a captured toolbar band is actually drawn with (Phase 74).

The phase's claim is that a dark band draws the dark theme's own glyphs and a light band
the light theme's (ToolBar.cpp:502-528 swaps the image lists, icons/dark/toolbar/* is
what the reference wires to the dark one). A screenshot is the only place that claim can
be checked from OUTSIDE the process — but a screenshot is a poor place to compare exact
colours: screencapture writes the display's colour space, so #0078D4 lands as something
near it and a literal comparison fails for reasons that have nothing to do with the port.

So this says the thing that survives a colour-space conversion: the band has a
background, and glyphs are pixels that differ from it. In the light theme the background
is light and the glyphs are the darker thing on it; in the dark theme it is the other way
round. That is exactly the difference between the port drawing the theme's own art and
drawing the other theme's art onto the wrong band.

Usage:
    pngband.py <png> <frameX,frameY,frameW,frameH> <bandX,bandY,bandW,bandH> --expect dark-glyphs|light-glyphs

The two rectangles are the app's own, in screencapture's top-left point space: the
window's (p74-qa-frame:) and the toolbar's (p74-qa-band:). The png is the crop of the
first, so the band's position inside the png is the difference of the two, scaled by the
png's pixel width over the frame's point width (Retina makes that 2, and this reads it
rather than assuming it).

Exit 0 with one line of measurement when the expectation holds, exit 1 with the same
line when it does not.
"""

import struct
import sys
import zlib

# A pixel counts as a glyph when it is this far from the band's background in luminance.
# 60 is comfortably above the band's own dithering and comfortably below the contrast of
# a glyph edge: the light band measures ~246 against ~30 for its glyphs, the dark one the
# other way round.
GLYPH_DELTA = 60


def read_png(path):
    """Return (rows, width, height) of an 8-bit RGB/RGBA PNG, rows as bytes per scanline.

    A stdlib-only reader (zlib + the five PNG filters), because this runs in the QA
    harness on any machine — the same reason tools/extract_icons.py carries its own
    codec instead of importing PIL.
    """
    data = open(path, "rb").read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError(f"{path}: not a PNG")
    pos, idat = 8, bytearray()
    w = h = depth = colour = interlace = 0
    while pos + 8 <= len(data):
        (ln,) = struct.unpack(">I", data[pos:pos + 4])
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + ln]
        if kind == b"IHDR":
            w, h, depth, colour, _, _, interlace = struct.unpack(">IIBBBBB", chunk[:13])
        elif kind == b"IDAT":
            idat += chunk
        elif kind == b"IEND":
            break
        pos += 12 + ln
    if depth != 8 or interlace != 0 or colour not in (2, 6):
        raise ValueError(f"{path}: want 8-bit non-interlaced RGB/RGBA, got depth={depth} "
                         f"colour={colour} interlace={interlace}")
    bpp = 4 if colour == 6 else 3
    raw = zlib.decompress(bytes(idat))
    stride = w * bpp
    rows, prev = [], bytearray(stride)
    for y in range(h):
        start = y * (stride + 1)
        ft = raw[start]
        row = bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            a = row[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if ft == 1:
                row[i] = (row[i] + a) & 0xFF
            elif ft == 2:
                row[i] = (row[i] + b) & 0xFF
            elif ft == 3:
                row[i] = (row[i] + ((a + b) >> 1)) & 0xFF
            elif ft == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pred = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                row[i] = (row[i] + pred) & 0xFF
            elif ft != 0:
                raise ValueError(f"{path}: unknown filter {ft} on row {y}")
        rows.append(bytes(row))
        prev = row
    return rows, w, h, bpp


def parse_rect(text):
    parts = [int(v) for v in text.split(",")]
    if len(parts) != 4:
        raise ValueError(f"want x,y,w,h, got '{text}'")
    return parts


def main(argv):
    if len(argv) < 5:
        print(__doc__.strip().splitlines()[-3])
        return 2
    png, frame, band = argv[1], parse_rect(argv[2]), parse_rect(argv[3])
    expect = "dark-glyphs"
    if "--expect" in argv:
        expect = argv[argv.index("--expect") + 1]

    rows, w, h, bpp = read_png(png)
    scale = w / float(frame[2])
    x0 = int((band[0] - frame[0]) * scale)
    y0 = int((band[1] - frame[1]) * scale)
    x1 = int((band[0] - frame[0] + band[2]) * scale)
    y1 = int((band[1] - frame[1] + band[3]) * scale)
    # The band is inside the window, so this is a sanity bound, not a clamp: a band that
    # falls outside its own window means the two logged rects disagree, which is a bug in
    # the reporter, not a condition to paper over.
    if x0 < 0 or y0 < 0 or x1 > w or y1 > h or x1 <= x0 or y1 <= y0:
        print(f"FAIL band {x0},{y0},{x1},{y1} is not inside the {w}x{h} png — the "
              f"window and band rects disagree")
        return 1

    def lum(px):
        # Rec. 709 luma, the weights a display uses; exactness is irrelevant here because
        # only the SIGN of the difference is compared.
        return 0.2126 * px[0] + 0.7152 * px[1] + 0.0722 * px[2]

    # The background is the band's own first and last rows: the reference's band is a
    # flat fill, and the glyphs sit inside it, so its edges are the fill.
    edge = []
    for y in (y0, y0 + 1, y1 - 2, y1 - 1):
        for x in range(x0, x1):
            o = x * bpp
            edge.append(lum(rows[y][o:o + 3]))
    edge.sort()
    bg = edge[len(edge) // 2]

    darker = lighter = 0
    for y in range(y0, y1):
        row = rows[y]
        for x in range(x0, x1):
            o = x * bpp
            d = lum(row[o:o + 3]) - bg
            if d <= -GLYPH_DELTA:
                darker += 1
            elif d >= GLYPH_DELTA:
                lighter += 1

    want_dark = expect == "dark-glyphs"
    # The glyphs are the darker thing on a light band and the lighter thing on a dark
    # one, so which of the two counts has to win is the expectation, not a constant.
    near = darker if want_dark else lighter
    far = lighter if want_dark else darker
    ok = (bg > 128) == want_dark and near > far and near > 200
    print(f"band {x1 - x0}x{y1 - y0}px bg-luma={bg:.0f} darker-than-bg={darker} "
          f"lighter-than-bg={lighter} expect={expect} -> "
          f"{'a light band with dark glyphs' if want_dark else 'a dark band with light glyphs'}")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
