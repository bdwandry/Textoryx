#!/bin/zsh
# Phase-56 reference capture: the CrossOver reference's Preferences dialog, one
# shot per page. The dialog is already open (Settings > Preferences); this clicks
# a category row, screenshots the dialog window, and reports the window list so
# the click's landing is verifiable without reading the image.
set -u
OUT="/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p56/ref"
mkdir -p "$OUT"
PY="/Users/bwandrych/Desktop/notepad-plus-plus-macos/qa/phase56/wclick56.py"
idx="$1"; name="$2"; rowy="$3"

python3 "$PY" click 1151 "$rowy"
sleep 0.9
osascript -e 'tell application "System Events"
  set p to (first process whose name is "notepad++.exe")
  repeat with w in windows of p
    if (title of w) is "Preferences" then
      set {x, y} to position of w
      set {a, b} to size of w
      return (x as text) & "," & (y as text) & "," & (a as text) & "," & (b as text)
    end if
  end repeat
end tell' > /tmp/p56_bounds.txt
bounds=$(cat /tmp/p56_bounds.txt)
echo "row=$rowy bounds=$bounds"
screencapture -x -R"$bounds" "$OUT/$idx-$name.png"
echo "captured $OUT/$idx-$name.png"
