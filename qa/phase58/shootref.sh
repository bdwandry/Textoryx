#!/bin/zsh
# Phase-58 reference capture: the CrossOver reference's Preferences dialog, one
# shot per page. The dialog is already open (Settings > Preferences); this clicks
# a category row, screenshots the dialog window, and reports the window list so
# the click's landing is verifiable without reading the image.
#
# Row geometry (measured from the captures): row n's centre sits at screen
# y = 173.25 + 13n with the dialog at 858,121,870x410; the category list is at
# x = 950. (The Phase-57 log's "199.25 + 13n" was written off by two rows — the
# p57 shootref calls themselves passed the right y values. Opening the dialog
# needs a press-and-drag through the in-window menu bar: DOWN on "Settings"
# (1141,72), MOVE to "Preferences..." (1181,92), UP there — a click-release
# leaves no sticky menu under CrossOver.)
set -u
OUT="/private/var/folders/65/xyhbx3_n6nd_hs7j3p9nfwv80000gn/T/opencode/p58/ref"
mkdir -p "$OUT"
PY="/Users/bwandrych/Desktop/notepad-plus-plus-macos/qa/phase58/wclick58.py"
idx="$1"; name="$2"; rowy="$3"

python3 "$PY" click 950 "$rowy"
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
end tell' > /tmp/p58_bounds.txt
bounds=$(cat /tmp/p58_bounds.txt)
echo "row=$rowy bounds=$bounds"
screencapture -x -R"$bounds" "$OUT/$idx-$name.png"
echo "captured $OUT/$idx-$name.png"
