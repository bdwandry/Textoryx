#!/bin/zsh
# Phase-71 port-side screenshots. Three shots, one per UI this phase touches:
#
#   port-help-menu-9.png    the shipped default — no helper in the bundle, so
#                           _doesExistUpdater is false and the Help menu lost
#                           'Update Textoryx', 'Set Updater Proxy...' and
#                           their separator (the reference's three DeleteMenu
#                           calls). The menu is the reference's nine rows.
#   port-help-menu-12.png   the same bundle with a helper at
#                           Resources/updater/gup — the twelve-row Windows
#                           shape, the two updater rows between the four web
#                           rows and the Debug Info row.
#   port-recovery-box.png   a real crash's exception box, the reference's text
#                           (the crash road's first of three boxes).
#
# The menu bar is the port's own in-window NppMenuBarView (the Windows strip,
# the Help title is the reference's '?'), so nothing in the accessibility tree
# names it: the shot is taken the way a hand takes it — a real CGEventPost
# click on the title, then the popup's OWN rectangle read back from the window
# server. The click point is measured, not guessed: the strip is laid out from
# the window's left edge, so the '?' centre sits at the window origin plus
# (626, 34) in screencapture's top-left space — and the shot is only taken once
# the popup window is actually there, so a wrong offset fails the run instead
# of producing a picture of nothing.
#
# Every process is addressed by its unix id, never by name: the user's own
# Windows Notepad++ runs under CrossOver on this machine and is named "Notepad++"
# to the accessibility API. The Phase-97 rename gave the port its own name, so a
# `tell process "Notepad++"` here no longer has a 50/50 chance of reaching the
# copy — it reaches the user's app, every time, and reports success while doing
# it. Where a probe cannot use a unix id it uses the port's bundle identifier.
#
# Everything runs from a copy under /tmp/p71-shots with its own -settingsDir
# and NPP_QA_INSTANCE_DIR, so the user's config and instance lock are never
# touched; every instance is SIGKILLed (no session save, no prompt). Nothing
# here prints and nothing here downloads — the helper is a stub that only
# records that it was there, and the crop deliberately covers the menu bar and
# the popup only, never the middle of the screen where the user's own windows
# sit.
#
# Usage:  ./shots.sh          (needs the shell trusted for Accessibility)
# Env:    KEEP=1              leave /tmp/p71-shots in place

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
SRC_APP="$PORT/build/Products/Debug/Textoryx.app"
OUT="$PORT/qa/phase71"
HERE="$PORT/qa/phase71"
WORK=/tmp/p71-shots
APP=$WORK/NppP71Shots.app
BIN=$APP/Contents/MacOS/Textoryx
RES=$APP/Contents/Resources
CFG=$WORK/cfg
INSTDIR=$WORK/inst
CLICKER=${TMPDIR:-/tmp}/p71-shots-clicker   # outside $WORK — launch() rebuilds $WORK
PID=

# the '?' title's centre, measured from the window's top-left corner (see above)
HELP_DX=626
HELP_DY=34

say() { print -u2 -- "    $*"; }
bad() { print -u2 -- "FAIL: $*"; }

# as_pid <applescript-body> — the body runs against `p`, the copy's process.
as_pid() {
	osascript -e "tell application \"System Events\"
		set p to first process whose unix id is $PID
		$1
	end tell" 2>/dev/null
}

cleanup() {
	[[ -n $PID ]] && kill -9 "$PID" 2>/dev/null
	pkill -9 -f 'p71-shots' 2>/dev/null
	return 0
}
trap cleanup EXIT INT TERM HUP

# launch <with-helper:0|1> <qa-mode>
launch() {
	local with_helper=$1 qa=$2
	cleanup
	rm -rf "$WORK"; mkdir -p "$CFG" "$INSTDIR"
	ditto "$SRC_APP" "$APP"
	if [[ $with_helper == 1 ]]; then
		mkdir -p "$RES/updater"
		print -r -- '#!/bin/sh' 'exit 0' > "$RES/updater/gup"
		chmod +x "$RES/updater/gup"
	fi
	# hard constraint: never a second port instance
	local n
	n=$(pgrep -f '^[^ ]*/Contents/MacOS/Textoryx' 2>/dev/null | wc -l | tr -d ' ')
	if [[ $n != 0 ]]; then
		say "$n built instance(s) alive — killing them"
		pkill -9 -f '^[^ ]*/Contents/MacOS/Textoryx' 2>/dev/null
		sleep 1
	fi
	env NPP_QA_INSTANCE_DIR="$INSTDIR" NPP_QA_SKIP_SELFTEST=1 NPP_QA_PHASE71="$qa" \
		"$BIN" -settingsDir="$CFG" -nosession > "$WORK/log" 2>&1 &
	PID=$!
}

# screen_size — the desktop's bounds, to park the copy's window at the right
# edge. The parking is not decoration: the user works on this machine, and a
# centred window means the shots crop whatever happens to be centred (measured
# once — a system dialog of the user's own app sat exactly where the port's
# centred modal box appears, and covered it).
screen_size() { osascript -e 'tell application "Finder" to get bounds of window of desktop' 2>/dev/null \
	| tr -d ' ' | cut -d, -f3,4 | tr ',' ' '; }

# wait_ready — the copy's window is up, parked right, and frontmost.
wait_ready() {
	local i sw sh f
	read -r sw sh <<< "$(screen_size)"
	for i in $(seq 1 60); do
		[[ $(as_pid "return (count of windows of p) as text") == 1 ]] && {
			f=$(window_frame)
			[[ $f == *","* ]] || return 1
			local ww=${$(echo "$f" | cut -d, -f3)}
			as_pid "set position of window 1 of p to {$((sw - ww - 30)), 90}
				set frontmost of p to true"
			sleep 0.6
			return 0
		}
		sleep 0.5
	done
	return 1
}

# window_frame — the copy's main window, in screencapture's space.
window_frame() {
	as_pid "set f to position of window 1 of p
		set s to size of window 1 of p
		return ((item 1 of f) as text) & \",\" & ((item 2 of f) as text) & \",\" & ((item 1 of s) as text) & \",\" & ((item 2 of s) as text)"
}

# popup_rect — the copy's nameless window, i.e. the tracked menu; empty when
# no menu is open. This is the proof the click landed.
popup_rect() {
	as_pid "repeat with w in windows of p
		if (name of w as text) is \"\" then
			set f to position of w
			set s to size of w
			return ((item 1 of f) as text) & \",\" & ((item 2 of f) as text) & \",\" & ((item 1 of s) as text) & \",\" & ((item 2 of s) as text)
		end if
	end repeat
	return \"\""
}

# shoot_help_menu <png> <expected rows> — click the '?', read the popup back,
# crop from the title to the popup's bottom-right, take the shot, Escape.
shoot_help_menu() {
	local png=$1 want_rows=$2 frame rect
	frame=$(window_frame)
	[[ $frame == *","* ]] || { bad "$png: no window to shoot"; return; }
	local wx=${frame%%,*} rest=${frame#*,}
	local wy=${rest%%,*}
	"$CLICKER" $((wx + HELP_DX)) $((wy + HELP_DY)) left
	sleep 1
	rect=$(popup_rect)
	if [[ $rect != *","* ]]; then
		bad "$png: the '?' click produced no menu window — the offset is wrong"
		return
	fi
	# the crop: from the title's row down to the popup's bottom, and from a
	# little left of the popup to its right edge — the screen's middle stays
	# out of the frame
	local px=${rect%%,*} rest2=${rect#*,}
	local py=${rest2%%,*} rest3=${rest2#*,}
	local pw=${rest3%%,*} ph=${rest3##*,}
	screencapture -x -o -R"$((px - 12)),$((py - 27)),$((pw + 24)),$((ph + 39))" "$OUT/$png"
	[[ -s "$OUT/$png" ]] || { bad "$png is empty"; return; }
	say "popup=$rect rows-in-log=$(grep -o "help-menu count=[0-9]*" "$WORK/log" | tail -1 | cut -d= -f2) (want $want_rows) shot=$png"
	"$CLICKER" escape
	sleep 0.6
}

# ---------------------------------------------------------------------------

[[ -x $CLICKER && $CLICKER -nt $HERE/../phase70/tray_clicker.m ]] || \
	cc -Wall -Wextra -framework AppKit -framework Foundation -o "$CLICKER" \
	   "$HERE/../phase70/tray_clicker.m" || { bad "the clicker would not build"; exit 1; }

rm -rf "$WORK"

say "the Help menu without the helper (the shipped default)"
launch 0 menu
wait_ready || bad "the nine-row instance never showed a window"
shoot_help_menu port-help-menu-9.png 9
cleanup; sleep 1

say "the Help menu with the helper present (the Windows shape)"
launch 1 menu
wait_ready || bad "the twelve-row instance never showed a window"
shoot_help_menu port-help-menu-12.png 12
cleanup; sleep 1

say "the exception box of a real crash"
launch 0 crash
box=""
for i in $(seq 1 60); do
	# the exception box is the copy's window that has buttons; the crash's
	# abort ends the process right after the third box is dismissed
	box=$(as_pid "repeat with w in windows of p
		if (name of w as text) is \"\" and (count of buttons of w) > 0 then
			set f to position of w
			set s to size of w
			return ((item 1 of f) as text) & \",\" & ((item 2 of f) as text) & \",\" & ((item 1 of s) as text) & \",\" & ((item 2 of s) as text)
		end if
	end repeat
	return \"\"")
	[[ $box == *","* ]] && break
	sleep 0.3
done
if [[ $box == *","* ]]; then
	# the box is the copy's own window and it is centred — park it right, for
	# the same reason as the main window (see screen_size)
	read -r sw sh <<< "$(screen_size)"
	local bw=${box##*,}
	as_pid "repeat with w in windows of p
		if (name of w as text) is \"\" and (count of buttons of w) > 0 then set position of w to {$((sw - bw - 90)), 200}
	end repeat"
	sleep 0.5
	box=$(as_pid "repeat with w in windows of p
		if (name of w as text) is \"\" and (count of buttons of w) > 0 then
			set f to position of w
			set s to size of w
			return ((item 1 of f) as text) & \",\" & ((item 2 of f) as text) & \",\" & ((item 1 of s) as text) & \",\" & ((item 2 of s) as text)
		end if
	end repeat
	return \"\"")
	screencapture -x -o -R"$box" "$OUT/port-recovery-box.png"
	[[ -s "$OUT/port-recovery-box.png" ]] && say "box=$box shot=port-recovery-box.png" || bad "port-recovery-box.png is empty"
else
	bad "no exception box to shoot"
fi
# the OK clicks the mode would have made, so no box is left on the desktop
for i in 1 2 3; do
	osascript "$HERE/dismiss.applescript" > /dev/null 2>&1
	sleep 0.5
done
cleanup
sleep 1

say "instances after: $(pgrep -f '^[^ ]*/Contents/MacOS/Textoryx' 2>/dev/null | wc -l | tr -d ' ') built, $(pgrep -f 'p71-shots' 2>/dev/null | wc -l | tr -d ' ') from the copy"
[[ ${KEEP:-0} == 1 ]] || rm -rf "$WORK"
print -u2 -- "Phase 71 shots: $(ls -1 "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ') png under qa/phase71"
