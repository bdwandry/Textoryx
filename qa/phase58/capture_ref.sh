#!/bin/zsh
# Phase-58 reference capture — the CrossOver side of the parity sweep.
#
# Revived 2026-12-25, and the one thing in this script is the one thing the
# old shootref.sh could not be: this one never touches the reference beyond
# the owner's delegation. It photographs the Preferences dialog BY WINDOW ID —
# the window server's own bits, an occluded window exactly as it draws — and
# activates nothing, sends no keystroke of its own, and relaunches nothing
# (AGENTS.md constraint 3: the container is for reference screenshots; the
# photograph-only rule: the agent never raises, moves or clicks the user's
# running application — navigating it is the owner's, or the agent's under the
# owner's explicit delegation for a named session).
#
# The navigation is the owner's by default: the owner opens Settings ▸
# Preferences, puts a page on screen, and says which one; this script takes
# that page's shot. Five pages: 1 searching · 2 multiinst · 3 perf · 4 cloud
# · 5 misc — the names parity.py's PAGES table expects.
#
# The capture verifies itself (the lesson phase 107 measured on the port's
# side, and on 2026-12-25 found on the reference's too): macOS 27.3.1 returns
# a HYBRID surface for a child dialog's window id — the dialog's width over
# the parent's height, the parent's chrome composited above the dialog
# (1740x1006 for an 870x410 dialog over an 864x503 main window, measured).
# A clean capture needs no help; a hybrid is cropped back to the dialog's
# rect at the geometry the live window list gives — (0, dialog_y - main_y) in
# device px — and a full parent surface likewise. Anything else fails loud:
# the tool never guesses pixels.
set -u
PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
OUT="$PORT/qa/phase58/captures/ref"

idx="$1"; name="$2"
mkdir -p "$OUT"

python3 - "$OUT/$idx-$name.png" <<'PY'
import subprocess
import sys

PORT = "/Users/bwandrych/Desktop/notepad-plus-plus-macos"
out = sys.argv[1]

from PIL import Image


def cgwins():
    r = subprocess.run([PORT + "/tools/cgwinlist"],
                       capture_output=True, text=True)
    return [l.split("\t") for l in r.stdout.splitlines() if l.count("\t") == 5]


def bounds(w):
    x, y, ww, hh = (float(v) for v in w[4].split())
    return x, y, ww, hh


refs = [w for w in cgwins() if w[2] == "Notepad++"]
dlg = next((w for w in refs if "Preferences" in w[3]), None)
main = next((w for w in refs if "Preferences" not in w[3]), None)
if not dlg or not main:
    sys.exit("FAIL: the reference's Preferences dialog is not on screen — open "
             "Settings ▸ Preferences on the CrossOver reference first")

dx, dy, dw, dh = bounds(dlg)
mx, my, mw, mh = bounds(main)

subprocess.run(["screencapture", "-x", "-o", "-l" + dlg[0], out], check=True)
cw, ch = Image.open(out).size


def crop(x0, y0, wpx, hpx, why):
    if x0 < 0 or y0 < 0:
        sys.exit("FAIL: the %s crop would start outside the surface (%d,%d)"
                 % (why, x0, y0))
    Image.open(out).crop((x0, y0, x0 + wpx, y0 + hpx)).save(out)
    print("cropped %s: %dx%d -> %dx%d at (%d,%d)" % (why, cw, ch, wpx, hpx,
                                                       x0, y0))


# One scale for both axes means the capture is that window's own surface.
if dw > 0 and dh > 0:
    sx, sy = cw / dw, ch / dh
    if abs(sx - sy) < 0.01:
        print("clean dialog capture: %dx%d px" % (cw, ch))
        sys.exit(0)                      # the dialog's own bits — done

# The hybrid: the dialog's width over the parent's height, the dialog
# composited at (dialog_x - surface_x, dialog_y - main_y), the surface
# starting at the dialog's own left edge (measured 2026-12-25).
s = cw / dw
if abs(s - sy) > 0.01 and abs(ch - mh * s) < 2:
    crop(0, round((dy - my) * s), round(dw * s), round(dh * s), "hybrid")
    sys.exit(0)

# A full parent surface (the port's shape on 27.3.1 — phase 107): crop the
# dialog's rect at its offset inside the parent.
s2 = cw / mw
if abs(ch - mh * s2) < 2 and abs(s2 - ch / mh) < 0.01:
    crop(round((dx - mx) * s2), round((dy - my) * s2),
         round(dw * s2), round(dh * s2), "parent surface")
    sys.exit(0)

sys.exit("FAIL: the capture (%dx%d px) is neither the dialog's own surface nor "
         "a croppable parent surface — refusing to guess pixels" % (cw, ch))
PY
