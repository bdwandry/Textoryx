#!/usr/bin/env python3
"""Post real key events (Quartz CGEvent) to the frontmost app — the CrossOver
reference's Win32 menu bar exposes no AX children, so the menu mnemonics are the
only scriptable door (Phase 38/39/40 lesson 4). Option is Wine's Alt."""
import ctypes, ctypes.util, subprocess, sys, time

cg = ctypes.CDLL(ctypes.util.find_library("CoreGraphics"))
HID = 0
OPT, CMD = 0x080000, 0x1000
K = {"alt": 58, "s": 1, "p": 35, "f": 3, "e": 14, "n": 45, "v": 9, "g": 5,
     "w": 13, "r": 15, "c": 8, "h": 4, "t": 17, "i": 34, "l": 37, "d": 2,
     "return": 36, "esc": 53, "tab": 48, "right": 124, "left": 123,
     "down": 125, "up": 126, "space": 49}

cg.CGEventCreateKeyboardEvent.restype = ctypes.c_void_p
cg.CGEventCreateKeyboardEvent.argtypes = [ctypes.c_void_p, ctypes.c_ushort,
                                          ctypes.c_bool]
cg.CGEventPost.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
cg.CFRelease.argtypes = [ctypes.c_void_p]


def post(keycode, down, flags=0):
    ev = cg.CGEventCreateKeyboardEvent(None, keycode, down)
    if flags:
        cg.CGEventSetFlags(ev, flags)
    cg.CGEventPost(HID, ev)
    cg.CFRelease(ev)


def tap(name, flags=0):
    post(K[name], True, flags)
    time.sleep(0.05)
    post(K[name], False, flags)
    time.sleep(0.15)


def activate():
    subprocess.run(["osascript", "-e",
                    'tell application "System Events" to set frontmost of '
                    '(first process whose name is "notepad++.exe") to true'],
                   check=True)
    time.sleep(0.7)


def windows():
    """The reference's windows, as "title @ x,y wxh" — the numeric proof that a
    dialog opened (CrossOver gives every Wine window its own Mac window)."""
    out = subprocess.run(["osascript", "-e", '''
tell application "System Events"
  set p to (first process whose name is "notepad++.exe")
  set acc to ""
  repeat with w in windows of p
    set {x, y} to position of w
    set {a, b} to size of w
    set acc to acc & (title of w) & " @ " & (x as text) & "," & (y as text) & " " & (a as text) & "x" & (b as text) & " || "
  end repeat
  return acc
end tell'''], capture_output=True, text=True).stdout
    return [w.strip() for w in out.split("||") if w.strip()]


if __name__ == "__main__":
    act = sys.argv[1]
    if act == "windows":
        for w in windows():
            print(w)
    elif act == "prefs":
        activate()
        tap("alt")                       # the Win32 menu bar's caret
        tap("s")                         # &Settings
        time.sleep(0.5)
        tap("p")                         # &Preferences...
        time.sleep(1.2)
        for w in windows():
            print(w)
    elif act == "menu":
        activate()
        tap("alt")
        tap("s")
        print("settings menu opened")
    elif act == "close":
        activate()
        tap("esc")
    else:
        activate()
        for k in act.split(","):
            tap(k)
        print("tapped " + act)
