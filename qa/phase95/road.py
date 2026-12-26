#!/usr/bin/env python3
"""qa/phase95 — walk the owner's submenu road with a REAL pointer and report what
the screen says while it happens.

    ./road.py road  <log>     Language ▸ C ▸ C, ending in a real click on the row
    ./road.py close <log>     the same submenu, then the moves that must close it
    ./road.py deact <log>     the popup leaves with the application (owner 2026-12-25)

The launch is the harness's (qa/phase95/run.sh): it owns the sandbox, the log and
the instance. This process only posts pointer events and reads the window server,
because the report is about where the pointer is:

    "in the Language tab, I will hover over C language, and then select sub-menu
     language. It will pop-up normally when the mouse is stationary and hovering
     over the language text. but as soon as I move the mouse to select a sub
     language (you know the option with C, C#, ... CMAKE, etc). The window keeps
     disapeering and therefore I cannot select it."

Nothing inside the app can say where the pointer is while its popup's tracking loop
is running modally, and nothing inside the app can move it either — so the events
come from outside, through the same HID tap a hand uses (qa/phase54's wclick). That
needs the shell running this harness to be trusted for Accessibility; without it the
menu never opens and the step says so rather than reporting a pass it did not reach.

The row geometry comes from the port itself: with NPP_QA_POPUP_DUMP=1 the popup
controller logs every row it built, in the coordinate space a pointer is posted in.
That is deliberate. Its layout is kPadV + kRowH over the live menu's items with
kSepH bands where the menu has separators, the Language menu mixes separators in
early, and a harness that assumed "row n is at 2 + 17n" would be clicking a picture
of the menu instead of the menu — which is how the first version of this harness
managed to hover a row that was not the one it had opened the submenu from.

Prints the claim rows on stdout; the harness compares them with expected.txt.
"""
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "phase54"))

import popup_windows                      # noqa: E402  (this directory)
from wclick import click, move, park      # noqa: E402  (qa/phase54)

SUB_DELAY = 0.400          # kSubShowDelay, SM_SUBMENUSHOWDELAY


def lines(log):
    """Every seam and popup-controller line, as (tag, rest), in the order the log
    holds them. tag is "" for the seam's own lines, "lvl" for a level's frame and
    "row" for one of its rows — the tag is what tells a level's line from the seam's,
    because both carry cg-x."""
    out = []
    try:
        with open(log, encoding="utf-8", errors="replace") as fh:
            for line in fh:
                m = re.search(r"p95(?::|(?P<tag>lvl|row):) (?P<rest>.*)", line)
                if m:
                    out.append((m.group("tag") or "", m.group("rest").rstrip()))
    except OSError:
        pass
    return out


def kv(rest, title_rest=False):
    """A claim line as a dict. A ROW's title is the last field and may contain
    spaces, so it takes the remainder (title_rest=True, and only there: the seam's
    own begin line has a title in the MIDDLE of it, and taking the remainder there
    once threw away every field after it)."""
    out = {}
    toks = rest.split()
    for i, t in enumerate(toks):
        k, sep, v = t.partition("=")
        if not sep:
            continue
        if k == "title" and title_rest:
            out["title"] = " ".join([v] + toks[i + 1:])
            break
        out[k] = v
    return out


def wait_line(log, tag, pattern, secs):
    """Wait for a line with this tag whose rest matches `pattern`."""
    rx = re.compile(pattern)
    deadline = time.time() + secs
    while time.time() < deadline:
        for t, rest in lines(log):
            if t == tag and rx.search(rest):
                return rest
        time.sleep(0.05)
    return None


def wait_levels(log, n, secs):
    """Wait for `n` level dumps. Counting them is the only way to wait for a CHILD
    level: the root's dump is already in the log, so a wait for "a level line exists"
    is answered before the pointer has even reached the row."""
    deadline = time.time() + secs
    while time.time() < deadline:
        lv = levels(log)
        if len(lv) >= n:
            return lv
        time.sleep(0.05)
    return levels(log)


def wait_shown(n, secs):
    deadline = time.time() + secs
    while time.time() < deadline:
        s = popup_windows.shown()
        if len(s) >= n:
            return s
        time.sleep(0.05)
    return popup_windows.shown()


def levels(log):
    """The level dumps in order, each with the rows dumped under it under "items".
    The rows go under that name, not under "rows": a level dump carries its own
    `rows=<count>` field, and reusing the name puts a string where the list goes.
    Every submenu open adds a level, so the last entry is the deepest one."""
    out = []
    for tag, rest in lines(log):
        if tag == "lvl":
            out.append(kv(rest))
        elif tag == "row" and out:
            out[-1].setdefault("items", []).append(kv(rest, title_rest=True))
    return out


def current_lang(log):
    lang = None
    for tag, rest in lines(log):
        if tag == "" and rest.startswith("lang="):
            lang = rest.split("=", 1)[1]
    return lang


def open_menu(log):
    """Wait for the seam, click the menu-bar title with a real click, and return
    the state the road needs: the CG-space screen height, the root level and its
    rows. None when the road cannot be walked at all."""
    rest = wait_line(log, "", r"begin ready=", 60)
    if rest is None:
        return None
    seam = kv(rest)
    if seam.get("ready") != "1":
        return None
    click((float(seam["cg-x"]) + float(seam["cg-right"])) / 2.0,
          (float(seam["cg-y"]) + float(seam["cg-bottom"])) / 2.0)
    if not wait_levels(log, 1, 8) or not wait_shown(1, 4):
        return None
    lv = levels(log)
    # The flip, checked rather than trusted. The seam and the popup controller print
    # in Cocoa's space (origin bottom-left of the display the menu bar is on) and the
    # pointer is posted in the window server's (top-left of the same display), so the
    # numbers only line up if the height used for the flip is right for this display
    # at this resolution right now. The check is two independent processes answering
    # about one window: the popup's own dumped frame against the frame the window
    # server is drawing. This is not paranoia — the same Mac answered 982 for that
    # height in one run and 1117 in the next, and a wrong flip puts every click on
    # the desktop instead of on a row.
    up = popup_windows.shown()
    dx = dy = -1.0
    matches = 0
    root_num = None
    if up and lv:
        dx = abs(float(lv[0]["cg-x"]) - up[0]["x"])
        dy = abs(float(lv[0]["cg-y"]) - up[0]["y"])
        matches = int(dx <= 1.5 and dy <= 1.5)
        # The one popup that is up right now is the root, and its window number is
        # what the child must NOT be. Recording it here is the only way to name the
        # child later: the list is front-to-back, so "the first one" is whichever one
        # the window server has marked on screen — which, for a few milliseconds
        # after makeKeyAndOrderFront:, is still only the root. A harness that reads
        # "the first one" as the child at that moment gets the root's number and then
        # reports same-child=0 for a submenu that never moved. Measured on
        # 2026-12-14: that is exactly what this harness did, on a Debug build with
        # the fix in it.
        root_num = up[0]["number"] if len(up) == 1 else None
    return {"height": float(seam["screen-height"]), "seam": seam,
            "root": lv[0], "lang0": current_lang(log),
            "matches": matches, "dx": dx, "dy": dy, "root_num": root_num}


def row_mid(r):
    """The middle of a dumped row — the port's own rect, not a guess about layout."""
    return ((float(r["cg-x"]) + float(r["cg-right"])) / 2.0,
            (float(r["cg-y"]) + float(r["cg-bottom"])) / 2.0)


def note(text):
    """A line for the human reading the run, on stderr: the harness compares stdout,
    so anything that is a diagnosis rather than a claim belongs here. The pixel
    deltas and the step counts are exactly that — pinning them would make the gate
    red over a font change, and leaving them out entirely would make a red gate
    unreadable."""
    print(text, file=sys.stderr)


def hover(r):
    p = row_mid(r)
    move(p[0], p[1])
    return p


def stayed(up, num0, label):
    """`<label> shown=N same-child=0|1`.

    Two windows on screen is not yet the same submenu: a build that closed the child
    and opened another one in the same instant would also show two, and one that
    opened the submenu of the row the pointer drifted to would show two as well. The
    window's own number is what says whether this is the child the pointer set out
    for — which is the difference between "a submenu is up" and "MY submenu is up".

    Returns the flag so the caller can stop a road that has already lost the child,
    and prints both numbers: a red gate that says only `same-child=0` cannot be told
    apart from a submenu that really did change."""
    now = up[0]["number"] if up else None
    same = int(bool(up and num0 is not None and now == num0))
    print("%s shown=%d same-child=%d" % (label, len(up), same))
    note("%s: child=%s on screen now=%s" % (label, _num(num0), _num(now)))
    return same


def _num(n):
    return "?" if n is None else "%d" % n


def wait_child(root_num, secs):
    """The window number of the submenu, waiting for it to be ON SCREEN.

    The port logs its own dump the moment it calls makeKeyAndOrderFront:, and the
    window server marks the window on screen a frame later. Reading the list in that
    gap returns one popup, and "the first popup" is then the root — so the number
    this returns has to be waited for, not assumed. `root_num` is the root's own
    number, so the child is named positively (the popup that is up and is not the
    root) rather than by position in a front-to-back list that is still settling.
    """
    end = time.time() + secs
    while time.time() < end:
        up = popup_windows.shown()
        others = [p for p in up if p["number"] != root_num]
        if len(up) >= 2 and others:
            return others[0]["number"]
        time.sleep(0.05)
    return None


def pick(rows_, **want):
    """The first dumped row matching every key/value in `want` (title compared with
    spaces restored)."""
    for r in rows_:
        if all(r.get(k) == v.replace("_", " ") for k, v in want.items()):
            return r
    return None


def road(log):
    st = open_menu(log)
    if st is None:
        print("begin ready=0")
        return 1
    print("begin ready=1 title=%s" % st["seam"]["title"])
    print("frame dumped-vs-server=%d" % st["matches"])
    note("frame delta: dx=%.1f dy=%.1f  (the popup's own dump vs the window server)"
         % (st["dx"], st["dy"]))
    target = pick(st["root"].get("items", []), title="C", sub="1", visible="1")
    if target is None:
        print("menu root-rows=%d target=C found=0" % len(st["root"].get("items", [])))
        return 1
    print("menu root-rows=%d row-index=%s sub=%s"
          % (len(st["root"].get("items", [])), target["index"], target["sub"]))

    hover(target)
    if len(wait_levels(log, 2, SUB_DELAY + 4.0)) < 2:
        print("submenu opened=0")
        return 1
    child = levels(log)[-1]
    # The child's window number, waited for: see wait_child. Naming the submenu is the
    # only way the two rows below can say MY submenu rather than a submenu.
    num0 = wait_child(st["root_num"], 4.0)
    print("submenu opened=1 child-rows=%d first-title=%s"
          % (len(child.get("items", [])), child["items"][0]["title"].replace(" ", "_")))
    if num0 is None or st["root_num"] is None:
        note("the submenu never appeared in the window server's on-screen list, or the"
             " root's own number was never captured — the two rows that compare it are"
             " not measurable, so the road stops here rather than reporting same-child=0"
             " for a submenu that may be perfectly well on screen")
        return 1

    # The owner's own control, in their own words: "It will pop-up normally when the
    # mouse is stationary and hovering over the language text."
    time.sleep(1.2)
    stayed(popup_windows.shown(), num0, "stationary")

    # Then the move that used to lose it: from the row's text, right, into the
    # submenu, in 8 px steps — the speed a hand crosses that gap at. Every step asks
    # the window server, because the popup's own answer is what the defect was: the
    # port believed it had shown a submenu while the screen showed none.
    tx, ty = row_mid(target)
    cx = (float(child["cg-x"]) + float(child["cg-right"])) / 2.0
    x, steps, lost = tx, 0, 0
    while x < cx:
        x = min(cx, x + 8.0)
        move(x, ty)
        steps += 1
        time.sleep(0.03)
        up = popup_windows.shown()
        # Not two windows, or two windows that are not the root and the child it
        # opened: either way the submenu the pointer set out for is gone. A count
        # alone would let a close-and-re-open pass as a win.
        lost = int(len(up) < 2 or all(p["number"] != num0 for p in up))
        if lost:
            note("the submenu left the screen at x=%.0f, step %d of %d (on screen: %s,"
                 " looking for %s)" % (x, steps, int((cx - tx) / 8.0) + 1,
                                       ",".join(_num(p["number"]) for p in up),
                                       _num(num0)))
            break
    print("cross shown=%d lost=%d" % (len(popup_windows.shown()), lost))
    stayed(popup_windows.shown(), num0, "cross-stayed")
    note("crossed the gap in %d step(s)" % steps)
    park(st["height"])
    if lost:
        return 1

    # And the thing the owner was trying to do: SELECT a language. The claim is the
    # model's own — the active buffer's language, as the language table spells it —
    # because "the submenu stayed up" is worth nothing if the row still cannot be
    # reached. The C submenu's first row is "C", whose language entry is "c".
    click(*row_mid(child["items"][0]))
    lang = None
    for _ in range(120):
        now = current_lang(log)
        if now and now != st["lang0"]:
            lang = now
            break
        time.sleep(0.05)
    print("select language=%s from=%s popups=%d"
          % (lang or "unchanged", st["lang0"], len(popup_windows.shown())))
    park(st["height"])
    return 0


def close(log):
    st = open_menu(log)
    if st is None:
        print("begin ready=0")
        return 1
    print("begin ready=1 title=%s" % st["seam"]["title"])
    print("frame dumped-vs-server=%d" % st["matches"])
    note("frame delta: dx=%.1f dy=%.1f  (the popup's own dump vs the window server)"
         % (st["dx"], st["dy"]))
    rows_ = st["root"].get("items", [])
    target = pick(rows_, title="C", sub="1", visible="1")
    if target is None:
        print("menu root-rows=%d target=C found=0" % len(rows_))
        return 1
    hover(target)
    if len(wait_levels(log, 2, SUB_DELAY + 4.0)) < 2:
        print("hover opened=0")
        return 1
    num0 = wait_child(st["root_num"], 4.0)
    up = popup_windows.shown()
    print("hover shown=%d" % len(up))
    if num0 is None or st["root_num"] is None:
        note("the child's window number could not be captured, so the two rows that"
             " compare it are not measurable — the road stops instead of guessing")
        return 1

    # The row after it. Windows switches the child when that row has a submenu and
    # tears it down when it does not; the fix must keep both, or it has only replaced
    # a submenu that would not stay with one that would not go. The child's window
    # number is the switch: -openChildOfLevel:row: builds a fresh level window, so a
    # new number means the pointer really moved the submenu, not just the highlight.
    # Both sides of the comparison name the CHILD by identity (the popup that is up
    # and is not the root) rather than by position in a front-to-back list: after a
    # close, "the first one" is the root, and comparing a root against a child reports
    # a switch that did not happen.
    idx = int(target["index"])
    nxt = next((r for r in rows_ if int(r["index"]) == idx + 1 and r.get("visible") == "1"),
               None)
    if nxt is None:
        print("next-row found=0")
        return 1
    hover(nxt)
    time.sleep(0.9)
    after = popup_windows.shown()
    num1 = next((p["number"] for p in after if p["number"] != st["root_num"]), None)
    print("next-row sub=%s shown=%d child-changed=%d"
          % (nxt["sub"], len(after),
             int(bool(num1 is not None and num1 != num0))))
    note("the child was %s, now %s" % (_num(num0), _num(num1)))

    # And the negative half: a row with no submenu closes the child. The nearest one
    # below, so the pointer's path does not cross the whole menu on its way there.
    away = next((r for r in rows_ if r.get("sub") == "0" and r.get("enabled") == "1"
                 and r.get("visible") == "1" and int(r["index"]) > idx + 1), None)
    if away is None:
        print("away-row found=0")
        return 1
    hover(away)
    time.sleep(0.9)
    print("away-row row-title=%s shown=%d"
          % (away["title"].replace(" ", "_"), len(popup_windows.shown())))
    park(st["height"])
    return 0


def deact(log):
    """The owner's report of 2026-12-25: an owner-drawn popup stayed on screen at
    layer 101, on top of every other application's window — "the app-bar item stays
    open over terminal". The tracking loop's NSApp.isActive check never fired,
    because AppKit's activation bookkeeping is starved while the modal loop runs
    (measured with a temporary probe: isActive stayed YES and the DidResignActive
    notification never posted while Finder was frontmost). The claim now: when
    another application takes the front, the popup leaves with the application —
    the way Windows' track menu is cancelled by the system on focus loss — and the
    menu can still be opened afterwards, so the fix closed the popup, not the road.
    """
    st = open_menu(log)
    if st is None:
        print("begin ready=0")
        return 1
    print("begin ready=1 title=%s" % st["seam"]["title"])
    print("open shown=%d" % len(popup_windows.shown()))

    subprocess.run(["osascript", "-e", 'tell application "Finder" to activate'],
                   capture_output=True, text=True)
    end = time.time() + 3.0
    while time.time() < end and popup_windows.shown():
        time.sleep(0.05)
    print("deact shown=%d" % len(popup_windows.shown()))

    # And the negative control: the application back in front, the menu opens again.
    # The re-activation is a real click on the editor — the menu strip's title would
    # open the menu instead, and an Apple Event is the slower, flakier road.
    seam = st["seam"]
    click(float(seam["cg-x"]) + 400.0, float(seam["cg-bottom"]) + 60.0)
    time.sleep(0.6)
    st = open_menu(log)
    print("reopen shown=%d" % (len(popup_windows.shown()) if st else 0))
    park(st["height"])
    return 0 if st else 1


if __name__ == "__main__":
    mode, log = sys.argv[1], sys.argv[2]
    sys.exit({"road": road, "close": close, "deact": deact}[mode](log))
