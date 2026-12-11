#!/usr/bin/env python3
"""Phase-59 reference driver: the Phase-58 wclick58.py surface (click/activate/
key/undo/window) plus the two things the Print-to-file capture needs: arbitrary
text typing (CGEventKeyboardSetUnicodeString — key codes would fight the layout)
and Ctrl+<key> combinations (NPP's accelerators)."""
import ctypes, ctypes.util, subprocess, sys, time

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
      "c": 8, "v": 9, "n": 45, "p": 35}


def click(x, y, double=False):
    p = CGPoint(float(x), float(y))
    for kind, count in ((MOVE, 1), (DOWN, 2 if double else 1), (UP, 2 if double else 1)):
        for _ in range(count):
            ev = cg.CGEventCreateMouseEvent(None, kind, p, 0)
            cg.CGEventPost(0, ev)
            cg.CFRelease(ev)
            time.sleep(0.09)
    time.sleep(0.2)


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
    the frontmost app. Without this, a focus steal by another app (a browser
    window landing on top) sends the events into someone else's UI - the
    Phase-59 lesson. Returns True when it is safe to send events."""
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
            return w.split("@")[1].strip().replace("x", ",")
    return ""


if __name__ == "__main__":
    a = sys.argv[1:]
    if not a:
        print("\n".join(window()))
    elif a[0] == "click":
        click(a[1], a[2], double=len(a) > 3 and a[3] == "double")
        print("clicked %s,%s" % (a[1], a[2]))
    elif a[0] == "activate":
        activate()
        print(" ".join(window()))
    elif a[0] == "key":
        tap(a[1])
        print("tapped " + a[1])
    elif a[0] == "ctrl":
        ctrlkey(a[1])
        print("ctrl+" + a[1])
    elif a[0] == "type":
        type_text(a[1])
        print("typed %d chars" % len(a[1]))
    elif a[0] == "undo":
        if not guard():
            print("ABORT: reference is not frontmost"); sys.exit(2)
        for _ in range(10):
            key("ctrl", True); key("z", True); key("z", False); key("ctrl", False)
        print(" ".join(window()))
    else:
        print(" ".join(window()))
