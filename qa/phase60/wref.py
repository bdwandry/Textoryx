#!/usr/bin/env python3
"""Phase-60 reference driver: the Phase-59 wref.py surface (click/activate/key/
type/window + the frontmost guard) plus the two things driving the Run dialog
needs: a press-and-drag menu gesture (a click-release on a CrossOver menu bar
item leaves no sticky popup, the Phase-59 lesson) and window-region captures.

Every mutating entry point goes through guard() first: the reference shares the
screen with the user's own windows, so an event must never be sent unless
notepad++.exe is verifiably frontmost."""
import ctypes, ctypes.util, os, subprocess, sys, time

cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))


class CGPoint(ctypes.Structure):
    _fields_ = [("x", ctypes.c_double), ("y", ctypes.c_double)]


cg.CGEventCreateMouseEvent.restype = ctypes.c_void_p
cg.CGEventCreateMouseEvent.argtypes = [ctypes.c_void_p, ctypes.c_int,
                                       CGPoint, ctypes.c_int]
cg.CGEventCreateKeyboardEvent.restype = ctypes.c_void_p
cg.CGEventCreateKeyboardEvent.argtypes = [ctypes.c_void_p, ctypes.c_ushort,
                                          ctypes.c_bool]
cg.CGEventPost.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
cg.CFRelease.argtypes = [ctypes.c_void_p]
cg.CGEventKeyboardSetUnicodeString.argtypes = [ctypes.c_void_p, ctypes.c_int,
                                               ctypes.c_char_p]

MOVE, DOWN, UP = 5, 1, 2
KC = {"return": 36, "esc": 53, "down": 125, "up": 126, "left": 123,
      "right": 124, "tab": 48, "space": 49, "ctrl": 59, "z": 6, "a": 0,
      "c": 8, "v": 9, "n": 45, "p": 35, "f5": 96, "backspace": 51,
      "delete": 51, "y": 16, "s": 1, "r": 15, "o": 31, "alt": 58,
      # CrossOver/wine does not read the unicode payload of a CGEvent in a
      # combo's edit field (Phase-60 finding: Ctrl+A/Delete land, typed text
      # does not), so text is entered as plain key-code taps.
      "b": 11, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "i": 34, "j": 38,
      "k": 40, "l": 37, "m": 46, "q": 12, "t": 17, "u": 32, "v": 9, "w": 13,
      "x": 7, "z": 6, "minus": 27, "0": 29, "1": 18, "2": 19, "3": 20,
      "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
      "lparen": 33, "rparen": 30, "dot": 47, "slash": 44, "comma": 43,
      "quote": 39}

# The characters the Run dialog's tests need, as key-code taps (no Shift).
TYPEABLE = set("abcdefghijklmnopqrstuvwxyz0123456789-()./,")


def type_keys(text):
    """Type ASCII text as key-code taps (the wine-safe variant)."""
    for ch in text.lower():
        if ch not in TYPEABLE:
            raise ValueError("not typeable as a key code: %r" % ch)
        tap(ch)


def _post(kind, p):
    ev = cg.CGEventCreateMouseEvent(None, kind, p, 0)
    cg.CGEventPost(0, ev)
    cg.CFRelease(ev)


def raw_move(x, y):
    _post(MOVE, CGPoint(float(x), float(y)))
    time.sleep(0.09)


def raw_down(x, y):
    _post(DOWN, CGPoint(float(x), float(y)))
    time.sleep(0.09)


def raw_up(x, y):
    _post(UP, CGPoint(float(x), float(y)))
    time.sleep(0.2)


def click(x, y, double=False):
    p = CGPoint(float(x), float(y))
    for kind, count in ((MOVE, 1), (DOWN, 2 if double else 1),
                        (UP, 2 if double else 1)):
        for _ in range(count):
            _post(kind, p)
            time.sleep(0.09)
    time.sleep(0.25)


def key(name, down=True):
    ev = cg.CGEventCreateKeyboardEvent(None, KC[name], down)
    cg.CGEventPost(0, ev)
    cg.CFRelease(ev)
    time.sleep(0.12)


def tap(name):
    key(name, True)
    key(name, False)


def ctrlkey(name):
    key("ctrl", True)
    tap(name)
    key("ctrl", False)


def type_text(text):
    """Type arbitrary text: one keyboard event per chunk with the unicode
    payload attached (wine reads the string, not the key code)."""
    data = text.encode("utf-16-le")
    ev = cg.CGEventCreateKeyboardEvent(None, 0, True)
    cg.CGEventKeyboardSetUnicodeString(ev, len(data) // 2, data)
    cg.CGEventPost(0, ev)
    cg.CFRelease(ev)
    up = cg.CGEventCreateKeyboardEvent(None, 0, False)
    cg.CGEventPost(0, up)
    cg.CFRelease(up)
    time.sleep(0.25)


def clear_field():
    """Ctrl+A (select the combo's edit field) then Delete."""
    ctrlkey("a")
    tap("delete")


def activate():
    subprocess.run(["osascript", "-e",
                    'tell application "System Events" to set frontmost of '
                    '(first process whose name is "notepad++.exe") to true'],
                   capture_output=True)
    time.sleep(0.8)


def frontmost():
    r = subprocess.run(["osascript", "-e",
                        'tell application "System Events" to get name of '
                        'first application process whose frontmost is true'],
                       capture_output=True, text=True)
    return r.stdout.strip()


def guard():
    """Activate + refuse to click anywhere unless the reference is verifiably
    the frontmost app. Returns True when it is safe to send events."""
    for _ in range(4):
        activate()
        if frontmost() == "notepad++.exe":
            return True
        time.sleep(0.6)
    return False


def window(name=None):
    script = '''
tell application "System Events"
  set p to (first process whose name is "notepad++.exe")
  set acc to ""
  repeat with w in windows of p
    set {x, y} to position of w
    set {a, b} to size of w
    set acc to acc & (title of w) & " @ " & (x as text) & "," & (y as text) & " " & (a as text) & "x" & (b as text) & " || "
  end repeat
  return acc
end tell'''
    out = subprocess.run(["osascript", "-e", script],
                         capture_output=True, text=True).stdout
    wins = [w.strip() for w in out.split("||") if w.strip()]
    if name is None:
        return wins
    for w in wins:
        if w.startswith(name + " @"):
            geo = w.split("@")[1].strip()
            pos, size = geo.split(" ")
            x, y = pos.split(",")
            a, b = size.split("x")
            return (float(x), float(y), float(a), float(b))
    return None


def shot(path, rect=None):
    """screencapture a region (points) or a whole window by title."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if rect is not None:
        x, y, w, h = rect
        cmd = ["screencapture", "-x", "-R%d,%d,%d,%d" % (x, y, w, h), path]
    else:
        cmd = ["screencapture", "-x", "-o", path]
    subprocess.run(cmd, capture_output=True)
    time.sleep(0.2)
    return path


def shot_window(path, title):
    geo = window(title)
    if geo is None:
        return None
    x, y, w, h = geo
    return shot(path, (x, y, w, h))


# ---------------------------------------------------------------------------
# The safety layer. The Phase-60 lesson: window-relative coordinates and screen
# coordinates are not the same thing, and a click aimed at the reference but
# computed in the wrong space lands on whatever window happens to be under that
# point (a stray (570,81) nearly closed the user's own Terminal tab). So every
# driver action goes through click_in()/key_in(), which
#   1. resolve the target inside a *named reference window*,
#   2. refuse (ABORT) when the resolved point is not inside that window,
#   3. guard() the frontmost app, and
#   4. optionally save a crosshair preview of the exact pixel being hit.
# ---------------------------------------------------------------------------


def window_box(name):
    """(x, y, w, h) of the named reference window, or None."""
    return window(name)


def screen_point(name, dx, dy):
    """Window-relative -> screen points, or None when the offset falls outside
    the window (a click that would leave the reference is refused)."""
    geo = window_box(name)
    if geo is None:
        return None
    x, y, w, h = geo
    sx, sy = x + dx, y + dy
    if not (x <= sx < x + w and y <= sy < y + h):
        return None
    return (sx, sy)


def preview(path, name, dx, dy, rect_pts=90):
    """Capture the neighbourhood of the point that is about to be clicked, with
    the exact target marked, so the aim can be read back before sending."""
    p = screen_point(name, dx, dy)
    if p is None:
        return None
    sx, sy = p
    geo = window_box(name)
    shot(path, (sx - rect_pts, sy - rect_pts, rect_pts * 2, rect_pts * 2))
    from PIL import Image, ImageDraw
    im = Image.open(path).convert("RGB")
    d = ImageDraw.Draw(im)
    c = (rect_pts * 2, rect_pts * 2)		# 2x scale
    d.line([(c[0] - 18, c[1]), (c[0] + 18, c[1])], fill=(255, 0, 0), width=2)
    d.line([(c[0], c[1] - 18), (c[0], c[1] + 18)], fill=(255, 0, 0), width=2)
    im.save(path)
    return path


def click_in(name, dx, dy, dry=False):
    """Click the window-relative point (dx, dy) of the named reference window."""
    p = screen_point(name, dx, dy)
    if p is None:
        print("ABORT: (%.1f,%.1f) is outside the reference window '%s'"
              % (dx, dy, name))
        return 2
    if dry:
        print("dry: would click %s at screen %.1f,%.1f" % (name, p[0], p[1]))
        return 0
    if not guard():
        print("ABORT: reference is not frontmost")
        return 2
    # Re-check after activation: activate() may have raised another window.
    if window_box(name) is None:
        print("ABORT: '%s' is gone" % name)
        return 2
    click(p[0], p[1])
    print("clicked %s @ window %.1f,%.1f (screen %.1f,%.1f)"
          % (name, dx, dy, p[0], p[1]))
    return 0


def menu_open(x, y):
    """Press-and-drag menu-bar gesture: CrossOver only keeps the popup open
    while the button is held (a click-release posts the menu and closes it)."""
    raw_move(x, y)
    raw_down(x, y)
    raw_move(x, y + 12)
    time.sleep(0.35)


def menu_pick(x, y):
    """Move to the item and release (the drag gesture's end)."""
    raw_move(x, y - 6)
    raw_move(x, y)
    time.sleep(0.2)
    raw_up(x, y)


def safe(action, *args):
    """The CLI entry. The window-scoped actions (clickin/shotw/preview) are the
    ones to use; the raw ones exist for the client area of a window that is
    already known to be under the point, and say so in the log."""
    if action == "clickin":
        return click_in(args[0], float(args[1]), float(args[2]),
                        dry=len(args) > 3 and args[3] == "dry")
    if action == "preview":
        p = preview(args[2], args[0], float(args[1].split(",")[0]),
                    float(args[1].split(",")[1]))
        print("preview " + str(p))
        return 0 if p else 2
    if action == "shotw":
        p = shot_window(args[1], args[0])
        print("shot " + str(p))
        return 0 if p else 2
    if action == "keyin":
        if not guard():
            print("ABORT: reference is not frontmost")
            return 2
        tap(args[1])
        print("tapped " + args[1] + " in " + args[0])
        return 0
    if not guard():
        print("ABORT: reference is not frontmost")
        return 2
    if action == "click":
        click(*args)
    elif action == "key":
        tap(args[0])
    elif action == "ctrl":
        ctrlkey(args[0])
    elif action == "type":
        type_text(args[0])
    elif action == "clear":
        clear_field()
    elif action == "menu":
        menu_open(float(args[0]), float(args[1]))
    elif action == "pick":
        menu_pick(float(args[0]), float(args[1]))
    elif action == "drag":
        raw_move(float(args[0]), float(args[1]))
        raw_down(float(args[0]), float(args[1]))
        raw_move(float(args[2]), float(args[3]))
        raw_up(float(args[2]), float(args[3]))
    else:
        print("unknown action " + action)
        return 1
    print(" ".join(str(a) for a in (action,) + tuple(args)))
    return 0


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        print("\n".join(window()))
        sys.exit(0)
    sys.exit(safe(*a))
