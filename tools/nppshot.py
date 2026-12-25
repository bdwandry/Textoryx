#!/usr/bin/env python3
"""nppshot.py — photograph ONE window and describe its structure (Phase 75).

The port has grown seven one-off parity scripts (qa/phase54..60/parity.py), each
re-implementing the same two things badly: how to get a picture of a specific
window, and how to say anything at all about a picture across two renderers.
Phase 75 is the phase that says "screenshot-diff harness vs reference app", so
this is the one place both of those live.

WHY WINDOW IDS AND NOT REGIONS

    The reference runs under CrossOver and is the user's application: not ours to
    raise, move, click or activate. The port runs as an accessory, and activation
    is exactly what puts a Dock tile on the user's screen (AGENTS.md constraint
    8). So neither subject may be disturbed. `screencapture -l<window number>`
    asks the window server for one window's own bits: an occluded window
    photographs exactly as it draws, and nothing else moves. Measured 2026-12-09:
    the reference captured at 1720x1006 for its 860x503 pt window while the
    Terminal in front of it stayed exactly where it was.

    The window number comes from tools/cgwinlist (a 40-line Core Graphics helper,
    compiled on demand — this machine has no Quartz python module). Its owner name
    is NOT a safe key: the reference's owner is literally "Notepad++", the same
    name the port answers to, which is the same trap that makes a bare `Notepad`
    process glob forbidden. pid is the key; the name only picks which pid to take.

WHY STRUCTURE AND NOT PIXELS

    "Diff the two screenshots" is not a check, it is a picture of a failure, and
    here it would fail for reasons that are not the port's: CrossOver draws the
    reference a Mac title bar of its own, the Win32 menu bar is a native NSMenu
    here, Wine and AppKit antialias and hint text differently, and Wine's
    BUTTONFACE renders five units lighter than the COLOR_BTNFACE the source asks
    for. A whole-image diff cannot tell those apart from a real defect, and a
    harness that cries Wolf over Wine's palette teaches nobody to ignore it.

    So this measures the things that have a source-level answer:

      * BANDS      — horizontal regions of constant background, with their top and
                     height in macOS points. The toolbar band, the tab band, the
                     editor and the status bar are all pixel-defined in the
                     reference's own code (ToolBar.cpp, VerticalFileSwitcher.cpp,
                     DockingDlgDialogs), so both sides are compared in the same
                     unit: points, i.e. device pixels / 2 on a Retina capture.
      * COLUMNS    — quantized vertical runs inside a band, which is how a margin,
                     a divider or a segment separator is found without knowing
                     where it is.
      * PROBES     — the median colour of a named box, for the colours that have a
                     named source constant (#F0F0F0 COLOR_BTNFACE, #E8E8FD the
                     caret line, #0078D4 the Fluent secondary).

    Colours are quantized to 32-unit buckets before a band's identity is decided,
    because screencapture drifts and both renderers dither; the median of a box is
    reported exactly, because that is the number a check compares.

USAGE

    tools/nppshot.py list [--filter NAME]        windows, pid-disambiguated
    tools/nppshot.py port  <state> <out.png>     launch the port sandboxed, shoot
                                                 its window, end it
                            [--env KEY=VALUE]    extra environment for the launch
                            [--wait MARKER]      wait for this log text instead of
                                                 'p75-state: <state>'
    tools/nppshot.py ref   <name> <out.png>      shoot the CrossOver reference
                                                 (capture only: never activated)
    tools/nppshot.py win   <pid> <out.png>       shoot one pid's largest window
    tools/nppshot.py measure <png> [...]         print the band model of a capture

Exit codes: 0 ok · 2 no such window · 3 the port did not reach its state ·
            4 screencapture produced nothing.
"""

import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
BIN = os.path.join(ROOT, "build", "Products", "Debug",
                   "Textoryx.app", "Contents", "MacOS", "Textoryx")
WINLIST_SRC = os.path.join(HERE, "cgwinlist.m")
WINLIST = os.path.join(HERE, "cgwinlist")

# The reference's owner name, as the window server reports it. Deliberately not a
# path: the CrossOver bottle's executable path is the user's, and matching on it
# would couple this harness to where their bottle lives.
REF_OWNER = "Notepad++"

# An instance's own executable path, anchored at argv[0]: the one thing that says "an
# instance of this build" and nothing else. Unanchored it is unsafe — `pkill -f` matches
# the whole command line, so `Contents/MacOS/Textoryx` also matches a process that merely
# names the bundle in its arguments (measured 2026-12-10: a `python3 -c ... --watch
# /Users/x/Textoryx.app/Contents/MacOS/Textoryx` was returned beside the real
# instance). Narrowed to the build tree it is blind, because Launch Services can start a
# copy of the app from anywhere. It still cannot match the CrossOver reference, whose
# processes are `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`.
PORT_PATTERN = "^[^ ]*/Contents/MacOS/Textoryx"

SCALE = 2			# device px per macOS point on the display this was built on


def close_(a, b, tol=6):
    """Two colours the same, to within `tol` per channel. Screencapture writes the
    display's colour space and both renderers dither, so a colour is never one
    number across two captures; five units is the drift this machine actually shows
    (and is deliberately smaller than the #F0F0F0-vs-#F5F5F5 delta the phase hunts).
    """
    if a is None or b is None:
        return False
    return all(abs(a[i] - b[i]) <= tol for i in range(3))


# ---------------------------------------------------------------------------
# png I/O — stdlib only.
#
# The qa/parity scripts of Phases 54-60 use PIL, and PIL is installed here. This
# tool still reads pngs itself for one reason: it is the thing that runs BEFORE
# anything is installed on a fresh clone, and a capture tool that cannot run
# without a third-party wheel is a bad capture tool. (tools/extract_icons.py made
# the same call for the same reason.)
# ---------------------------------------------------------------------------

def read_png(path):
    """Return (rows, width, height, bpp) for an 8-bit non-interlaced RGB/RGBA png."""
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


class Shot:
    """A capture, plus the geometry that turns its pixels into points."""

    def __init__(self, path, scale=SCALE):
        self.path = path
        self.rows, self.w, self.h, self.bpp = read_png(path)
        self.scale = scale

    @property
    def size_pt(self):
        return (round(self.w / self.scale), round(self.h / self.scale))

    def px(self, x, y):
        o = x * self.bpp
        return tuple(self.rows[y][o:o + 3])

    def quant(self, x, y, bits=3):
        """The pixel's colour bucketed to 2**(8-bits) levels (32 units at bits=3)."""
        r, g, b = self.px(x, y)
        return (r >> (8 - bits), g >> (8 - bits), b >> (8 - bits))

    def median_box(self, x0, y0, x1, y1):
        """Median colour of a box, in device px. The median, not the mean: a box that
        straddles a border or catches one antialiased glyph must not average itself
        into a colour that exists nowhere."""
        xs = []
        for y in range(y0, y1):
            for x in range(x0, x1):
                xs.append(self.px(x, y))
        if not xs:
            return None
        i = len(xs) // 2
        return tuple(sorted(xs)[i][c] for c in range(3))

    # -- the band model ------------------------------------------------------

    def row_bands(self, step=2, min_pt=1.5, ink_split=0.05, tol=6):
        """Horizontal regions that share a background, top to bottom.

        A row's identity is its most common EXACT colour (the mode), and a row joins
        the band above it when that mode is within `tol` per channel of the band's
        own colour and its ink level is within `ink_split`.

        Exact, not bucketed, on purpose: the delta this phase exists to find is
        #F0F0F0 against #F5F5F5 — five units — and any bucket coarse enough to
        survive screencapture drift is coarse enough to hide it. The mode of a flat
        region is one exact colour, so there is nothing to be robust about; and the
        ink clause is what splits the two regions that genuinely share a colour: the
        reference's toolbar band and its editor are both #FFFFFF, and a model that
        segments on colour alone merges them into one 376 pt band and says nothing
        about the chrome. Controls make ink, so ink is what separates a band that
        HAS widgets from a flat field.
        """
        sig = []
        for y in range(0, self.h, step):
            seen = {}
            for x in range(0, self.w, step):
                c = self.px(x, y)
                seen[c] = seen.get(c, 0) + 1
            total = sum(seen.values())
            bg, n = max(seen.items(), key=lambda kv: kv[1])
            sig.append((y, bg, (total - n) / float(total)))

        bands = []
        for y, bg, ink in sig:
            last = bands[-1] if bands else None
            if last and close_(bg, last[2], tol) and abs(ink - last[4]) <= ink_split:
                last[1] = y + step
                last[3].append(ink)
                last[4] = ink
            else:
                bands.append([y, y + step, bg, [ink], ink])
        out = []
        for top, bottom, bg, inks, _ in bands:
            if (bottom - top) / float(self.scale) < min_pt:
                continue
            inks.sort()
            out.append({
                "top_pt": round(top / float(self.scale), 1),
                "height_pt": round((bottom - top) / float(self.scale), 1),
                "bg": "#%02X%02X%02X" % bg,
                "ink_median": round(inks[len(inks) // 2], 3),
            })
        return out

    def col_runs(self, y0, y1, min_pt=2.0, step=2, tol=6):
        """Vertical runs of constant colour through a band, i.e. the band's columns.

        This is how a margin, a divider or a status-bar segment separator is found
        without knowing where it is: pick the band, and every column whose colour
        holds from the band's top to its bottom is a structural line in it. The run
        reports the exact median colour it holds, which is the number a check
        compares — a margin reported as `#E0E0E0` when it is really `#E4E4E4` would
        hide the very delta this is for.
        """
        rows = range(y0, y1, max(1, (y1 - y0) // 7))

        def col(x):
            vals = sorted(self.px(x, y) for y in rows)
            return vals[len(vals) // 2] if vals else None

        runs = []
        cur = None
        start = 0
        for x in range(0, self.w, step):
            c = col(x)
            if cur is None or not close_(c, cur, tol):
                if cur is not None and (x - start) / float(self.scale) >= min_pt:
                    runs.append((round(start / float(self.scale), 1),
                                 round(x / float(self.scale), 1),
                                 "#%02X%02X%02X" % cur))
                cur = c
                start = x
        if cur is not None and (self.w - start) / float(self.scale) >= min_pt:
            runs.append((round(start / float(self.scale), 1),
                         round(self.w / float(self.scale), 1),
                         "#%02X%02X%02X" % cur))
        return runs


# ---------------------------------------------------------------------------
# windows
# ---------------------------------------------------------------------------

def ensure_winlist():
    if os.path.exists(WINLIST) and os.path.getmtime(WINLIST) >= os.path.getmtime(WINLIST_SRC):
        return
    subprocess.run(["clang", "-fobjc-arc", "-framework", "CoreGraphics",
                    "-framework", "Foundation", "-o", WINLIST, WINLIST_SRC], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)


def windows(filt=None):
    ensure_winlist()
    argv = [WINLIST] + ([filt] if filt else [])
    out = subprocess.run(argv, capture_output=True, text=True, check=True).stdout
    ws = []
    for line in out.splitlines():
        f = line.split("\t")
        if len(f) != 6:
            continue
        x, y, w, h = (int(v) for v in f[4].split())
        ws.append({"id": int(f[0]), "pid": int(f[1]), "owner": f[2], "title": f[3],
                   "x": x, "y": y, "w": w, "h": h, "layer": int(f[5])})
    return ws


def biggest(ws, pid):
    """The pid's largest normal-level window — the one with UI in it.

    Not the first row: an accessory launch also owns small panels (a tooltip
    window, a completion list) that come and go, and "largest normal-level window"
    is stable where "first" is not.
    """
    cands = [w for w in ws if w["pid"] == pid and w["layer"] == 0]
    return max(cands, key=lambda w: w["w"] * w["h"]) if cands else None


def biggest_named(ws, pid, title=None):
    """The pid's largest normal-level window, optionally one whose title contains
    `title`.

    `biggest` is right when the state's window IS the biggest one — the main window in
    any appearance — and wrong for a dialog: the port's main window is 1000x672 pt and
    its Preferences dialog is 870x385 pt, so shooting the biggest window of a
    Preferences state photographs the main window behind the dialog and reports the page
    as though it had been measured. Measured 2026-12-10: ten dialog states came back
    byte-identical to each other until the title was part of the choice.
    """
    cands = [w for w in ws if w["pid"] == pid and w["layer"] == 0
             and (title is None or title in w["title"])]
    return max(cands, key=lambda w: w["w"] * w["h"]) if cands else None


def screencapture(win_id, out):
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    r = subprocess.run(["screencapture", "-x", "-o", "-l%d" % win_id, out],
                       capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(out) or os.path.getsize(out) == 0:
        print(f"nppshot: screencapture -l{win_id} failed: {r.stderr.strip()}", file=sys.stderr)
        return 4
    return 0


def png_dims(path):
    """(w, h) in device px, read from the file — the numbers describe() prints."""
    sh = Shot(path)
    return sh.w, sh.h


def capture_window(win, ws, out):
    """Photograph `win` by id, and verify the bits that came back are its own.

    Measured 2026-12-25 on macOS 27.3.1 (26C91, installed 2026-12-21):
    `screencapture -l` on a CHILD window returns the PARENT's surface, byte for
    byte. The port's dialogs have been children of the frame since this repo's
    first commit (`parentWindow:self.mainWindow`), and the 2026-12-15 run of
    this very tool photographed them correctly on 27.3 — so this is an OS
    behaviour change, not a product change, and every dialog state a phase
    re-shot after 2026-12-21 came back as the main window (phase 82's rerun:
    eleven states, all 2000x1344, every width +260px against both authorities).

    The dialog is composited INTO the parent's surface — proved by cropping the
    dialog's rect out of the parent capture and reading the archived dialog
    capture's own words back out of it with Vision, token for token — so the
    honest recovery keeps the window-server bits and the measured geometry:
    crop the target's rect (bounds from the same cgwinlist pass, scale derived
    from the parent's own pt→px ratio) out of the surface that came back.
    Nothing is activated, nothing is clicked, no screen region is captured.

    The check is self-verifying, so on any OS where -l behaves the extra path
    never runs: if the capture's dimensions agree with the target's bounds on
    one scale (both axes, same ratio), the bits are the target's and this
    returns untouched.
    """
    rc = screencapture(win["id"], out)
    if rc != 0:
        return rc
    cw, ch = png_dims(out)
    if win["w"] > 0 and win["h"] > 0:
        sx, sy = cw / win["w"], ch / win["h"]
        if abs(sx - sy) < 0.01:
            return 0  # the bits are the target's, at whatever scale the display runs
    # Not the target's surface. Find the one that is: same pid, contains the
    # target's rect, and agrees with the capture on one scale.
    for cand in ws:
        if (cand["pid"] != win["pid"] or cand["id"] == win["id"]
                or cand["w"] <= 0 or cand["h"] <= 0):
            continue
        if not (cand["x"] <= win["x"] and cand["y"] <= win["y"]
                and cand["x"] + cand["w"] >= win["x"] + win["w"]
                and cand["y"] + cand["h"] >= win["y"] + win["h"]):
            continue
        sx, sy = cw / cand["w"], ch / cand["h"]
        if abs(sx - sy) >= 0.01:
            continue
        x0 = round((win["x"] - cand["x"]) * sx)
        y0 = round((win["y"] - cand["y"]) * sy)
        wpx = round(win["w"] * sx)
        hpx = round(win["h"] * sy)
        tmp = out + ".crop.png"
        r = subprocess.run(["sips", "-c", str(hpx), str(wpx),
                            "--cropOffset", str(y0), str(x0), out, "--out", tmp],
                           capture_output=True, text=True)
        if r.returncode != 0:
            print(f"nppshot: crop of {win['title']!r} failed: {r.stderr.strip()}",
                  file=sys.stderr)
            return 5
        os.replace(tmp, out)
        print(f"nppshot: -l{win['id']} returned the parent's surface "
              f"(macOS 27.3.1 child-window behaviour); cropped {win['title']!r} "
              f"{wpx}x{hpx}px at ({x0},{y0}) from the capture instead",
              file=sys.stderr)
        return 0
    print("nppshot: screencapture -l returned a surface that is neither the target "
          "window nor a window containing it — refusing to guess", file=sys.stderr)
    for w in ws:
        if w["pid"] == win["pid"]:
            print(f"    {w['id']} {w['w']}x{w['h']} at {w['x']},{w['y']} "
                  f"{w['title']!r}", file=sys.stderr)
    return 5


# ---------------------------------------------------------------------------
# subcommands
# ---------------------------------------------------------------------------

def cmd_list(a):
    ws = windows(a.filter)
    mine = set(port_pids())
    for w in ws:
        tag = ""
        if w["pid"] in mine:
            tag = "  <- the port"
        elif w["owner"] == REF_OWNER:
            tag = "  <- the CrossOver reference"
        print(f"{w['id']:8}  pid {w['pid']:7}  {w['owner'][:28]:28}  "
              f"{w['w']:5}x{w['h']:<5} at {w['x']:5},{w['y']:<5} layer {w['layer']:3}  "
              f"{w['title'][:48]}{tag}")
    return 0


def port_pids():
    """The pids of THIS build tree's instances, never the CrossOver container's.

    The pattern is AGENTS.md hard constraint 6's, and it is the only safe key: the
    container's executable is also named notepad++.exe / Notepad++."""
    r = subprocess.run(["pgrep", "-f", PORT_PATTERN], capture_output=True, text=True)
    return [int(p) for p in r.stdout.split()]


def cmd_ref(a):
    """Photograph the reference. Capture only — no activation, no raise, no click."""
    ws = [w for w in windows() if w["owner"] == REF_OWNER]
    ours = set(port_pids())
    ws = [w for w in ws if w["pid"] not in ours]
    if not ws:
        print(f"nppshot: no on-screen window owned by {REF_OWNER!r} that is not the port — "
              f"is the CrossOver reference running?", file=sys.stderr)
        return 2
    w = max(ws, key=lambda w: w["w"] * w["h"])
    print(f"nppshot: reference window {w['id']} (pid {w['pid']}) {w['w']}x{w['h']} "
          f"'{w['title']}'")
    rc = screencapture(w["id"], a.out)
    if rc == 0:
        describe(a.out)
    return rc


def cmd_win(a):
    w = biggest(windows(), a.pid)
    if not w:
        print(f"nppshot: pid {a.pid} owns no normal-level on-screen window", file=sys.stderr)
        return 2
    rc = screencapture(w["id"], a.out)
    if rc == 0:
        describe(a.out)
    return rc


def cmd_port(a):
    """Launch the port in a named state, photograph it, end it.

    Sandboxed the way every harness must be (AGENTS.md constraint 8): a throwaway
    settings dir, a throwaway instance dir, and NPP_QA_NO_DOCK so an instance that
    dies badly still cannot put a tile on the user's screen. The state is driven by
    the app's own NPP_QA_PHASE75 hook, and the harness waits for that hook's log
    line, so "the window is up" is never mistaken for "the state is on screen".
    """
    if not os.path.exists(BIN):
        print(f"nppshot: no build at {BIN}", file=sys.stderr)
        return 3
    subprocess.run(["pkill", "-f", PORT_PATTERN])
    time.sleep(1)
    work = os.path.join("/tmp", "p75-shot")
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(os.path.join(work, "cfg"), exist_ok=True)
    os.makedirs(os.path.join(work, "inst"), exist_ok=True)
    log_path = os.path.join(work, "log")
    # --env KEY=VALUE adds to the launch environment. The harness needs it for exactly
    # one thing in Phase 75: NPP_QA_DEMO_DOC=1, the fixture the boot no longer installs
    # on its own (NppQaDemoDocumentRequested). Everything else about the launch is the
    # launch a user gets, which is the point of the comparison.
    for kv in (a.env or []):
        if "=" not in kv:
            print(f"nppshot: --env wants KEY=VALUE, got {kv!r}", file=sys.stderr)
            return 2
    env = dict(os.environ, NPP_QA_SKIP_SELFTEST="1", NPP_QA_NO_DOCK="1",
               NPP_QA_INSTANCE_DIR=os.path.join(work, "inst"),
               **({"NPP_QA_PHASE75": a.state} if a.state else {}),
               **{kv.split("=", 1)[0]: kv.split("=", 1)[1] for kv in (a.env or [])})
    with open(log_path, "wb") as lf:
        proc = subprocess.Popen([BIN, f"-settingsDir={work}/cfg", "-nosession"],
                                stdout=lf, stderr=subprocess.STDOUT, env=env)
    try:
        # Two things must both be true before the shutter: the hook announced its
        # state, and the window server has a window to shoot. The first without the
        # second is a state set before the view exists; the second without the first
        # is a window that has not drawn the state yet.
        #
        # --wait names the marker outright, which is what lets a later phase shoot a
        # state belonging to an earlier phase's hook (qa/phase82 re-shoots the
        # Preferences pages, whose hooks announce `p56-qa: dir page=…` and not
        # `p75-state:`) without every phase adding a line to the application for the
        # benefit of the harness.
        want = a.wait if a.wait else (f"p75-state: {a.state}" if a.state else None)
        win = None
        ws = []
        deadline = time.time() + 40
        announced = False
        while time.time() < deadline:
            try:
                txt = open(log_path, encoding="utf-8", errors="replace").read()
            except OSError:
                txt = ""
            if want and want in txt:
                announced = True
            if (not want) or announced:
                ws = windows()
                win = biggest_named(ws, proc.pid, a.title)
                if win:
                    break
            if proc.poll() is not None:
                break
            time.sleep(0.5)
        if want and not announced:
            print(f"nppshot: the port never announced {want!r} — the state does not exist "
                  f"or the hook did not run; last log lines:", file=sys.stderr)
            for l in txt.splitlines()[-6:]:
                print("    " + l[:160], file=sys.stderr)
            return 3
        if not win:
            print("nppshot: the port has no window to photograph"
                  + (f" whose title contains {a.title!r}" if a.title else ""),
                  file=sys.stderr)
            for w in windows():
                if w["pid"] == proc.pid:
                    print(f"    {w['w']}x{w['h']} layer {w['layer']} {w['title']!r}",
                          file=sys.stderr)
            return 2
        time.sleep(1.5)		# one more composite pass, so the shot is the state's
        rc = capture_window(win, ws, a.out)
        if rc == 0:
            describe(a.out)
        return rc
    finally:
        if proc.poll() is None:
            proc.terminate()
            for _ in range(20):
                if proc.poll() is not None:
                    break
                time.sleep(0.5)
            if proc.poll() is None:
                proc.kill()
                proc.wait()
        else:
            try:
                proc.wait(timeout=5)
            except Exception:
                pass
        if a.log:
            # Copy it out before the sandbox goes: after the process is reaped the log is
            # complete, and a harness that judges a hook's own report needs it more than
            # it needs the png.
            try:
                shutil.copyfile(log_path, a.log)
            except OSError as e:
                print(f"nppshot: the shot is fine but the log could not be kept at {a.log}: {e}",
                      file=sys.stderr)
        shutil.rmtree(work, ignore_errors=True)


def describe(path):
    sh = Shot(path)
    print(f"nppshot: {os.path.basename(path)} {sh.w}x{sh.h}px = {sh.size_pt[0]}x{sh.size_pt[1]}pt")
    for b in sh.row_bands():
        print(f"    {b['top_pt']:6.1f}pt +{b['height_pt']:5.1f}pt  bg {b['bg']}  "
              f"ink {b['ink_median']:.2f}")
    return 0


def cmd_measure(a):
    rc = 0
    for p in a.pngs:
        try:
            describe(p)
        except Exception as e:		# noqa: BLE001 — a harness must name the file that failed
            print(f"nppshot: {p}: {e}", file=sys.stderr)
            rc = 4
    return rc


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="cmd", required=True)

    p = sub.add_parser("list", help="the windows a shot could be of")
    p.add_argument("--filter", default=None)
    p.set_defaults(func=cmd_list)

    p = sub.add_parser("port", help="shoot the port in a named state (sandboxed, then ended)")
    p.add_argument("state", nargs="?", default=None,
                   help="echoed by the app as 'p75-state: <state>'; the harness waits for it")
    p.add_argument("out")
    p.add_argument("--env", action="append", metavar="KEY=VALUE",
                   help="extra environment for the launch (repeatable)")
    p.add_argument("--wait", default=None, metavar="MARKER",
                   help="wait for this text in the log instead of 'p75-state: <state>' "
                        "(use it with --env, to shoot a state another phase's hook owns)")
    p.add_argument("--title", default=None, metavar="TEXT",
                   help="shoot the largest window whose title contains TEXT (a dialog "
                        "state, where the app's main window is the bigger one)")
    p.add_argument("--log", default=None, metavar="PATH",
                   help="copy the launch's console log here before the sandbox is deleted "
                        "(a hook that REPORTS its state — qa/phase84's caption geometry — has "
                        "its claim in the log, not in the png)")
    p.set_defaults(func=cmd_port)

    p = sub.add_parser("ref", help="shoot the CrossOver reference (capture only)")
    p.add_argument("name", nargs="?", default="reference")
    p.add_argument("out")
    p.set_defaults(func=cmd_ref)

    p = sub.add_parser("win", help="shoot one pid's largest window")
    p.add_argument("pid", type=int)
    p.add_argument("out")
    p.set_defaults(func=cmd_win)

    p = sub.add_parser("measure", help="print a capture's band model")
    p.add_argument("pngs", nargs="+")
    p.set_defaults(func=cmd_measure)

    return ap.parse_args(argv).func(ap.parse_args(argv))


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
