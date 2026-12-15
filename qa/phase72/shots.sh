#!/bin/zsh
# Phase-72 port-side screenshots. Two shots, one per popup this phase draws:
#
#   port-edit-popup.png   the edit zone's popup, put up by the phase's own
#                         road: SCI_USEPOPUP has been SC_POPUP_NEVER since the
#                         boot seam (Notepad_plus.cpp:719-727), so the view's
#                         rightMouseDown: posts the notification and the
#                         dispatcher's WM_CONTEXTMENU port (NppBigSwitch.cpp:
#                         2174-2215) builds the shipped file's menu. The click
#                         is a posted CGEvent, so nothing inside the app is
#                         asked to cooperate — and the picture is the proof
#                         that it is Notepad++'s 23-row menu that answers, not
#                         Scintilla's own five-row one. The caret sits on a
#                         URL with nothing selected, so the Copy row reads
#                         "Copy link" (ContextMenu.cpp:117-129).
#   port-tab-popup.png    the tab popup, after the create → changeLang →
#                         swatch → enable/check restructure (NppNotification.cpp:
#                         1112-1245): the 17 rows, the five folders, and the
#                         colour swatches the swatch pass paints by command id.
#
# Both popups are the port's own Windows-style renderer (Phase 18's
# NppMenuPopupController), which is what makes the pictures comparable with the
# reference's TrackPopupMenu shots at all.
#
# The window is parked at the RIGHT edge of the screen and the crop is the
# popup's own rectangle plus a small margin: the user works on this machine,
# and a centred window means the shot crops whatever happens to be centred.
#
# Every process is addressed by its unix id, never by name — the user's own
# Windows Notepad++ runs under CrossOver on this machine and is named "Notepad++"
# to the accessibility API. Since the Phase-97 rename the port has a name of its
# own, so `tell process "Notepad++"` here does not risk the user's app, it selects
# it unambiguously: the failure is total rather than a coin flip. Where a probe
# cannot use a unix id it uses the port's bundle identifier.
#
# Everything runs against a throwaway -settingsDir and NPP_QA_INSTANCE_DIR, and
# every instance is SIGKILLed (no session save, no prompt). Nothing here prints
# to the user's screen, opens a file of the user's, or prints anything.
#
# Usage:  ./shots.sh          (needs the shell trusted for Accessibility)
# Env:    KEEP=1              leave /tmp/p72-shots in place

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
SRC_APP="$PORT/build/Products/Debug/Textoryx.app"
OUT="$PORT/qa/phase72"
HERE="$PORT/qa/phase72"
WORK=/tmp/p72-shots
CFG=$WORK/cfg
INSTDIR=$WORK/inst
BIN=$SRC_APP/Contents/MacOS/Textoryx
CLICKER=${TMPDIR:-/tmp}/p72-shots-clicker   # outside $WORK — launch() rebuilds $WORK
PID=

say() { print -u2 -- "    $*"; }
bad() { print -u2 -- "FAIL: $*"; }

# as_pid <applescript-body> — the body runs against `p`, the instance's process.
as_pid() {
	osascript -e "tell application \"System Events\"
		set p to first process whose unix id is $PID
		$1
	end tell" 2>/dev/null
}

# A SIGKILLed app never tells the Dock it finished, and the Dock keeps a dead
# tile for it — so the instances here are asked to quit (SIGTERM: the port's own
# clean exit, no prompt, nothing written that the throwaway -settingsDir does not
# swallow) and only what ignores it is killed.
cleanup() {
	# SIGTERM only for a process that proves it runs on a throwaway settings dir
	# (see the guard in run.sh: a clean exit without -settingsDir writes the
	# user's session.xml). The Dock is the reason for the courtesy; the guard is
	# the reason it is safe.
	if [[ -n $PID ]] && ps -o command= -p "$PID" 2>/dev/null | grep -q -- "-settingsDir="; then
		kill -TERM "$PID" 2>/dev/null
		sleep 2
	fi
	[[ -n $PID ]] && kill -9 "$PID" 2>/dev/null
	pkill -9 -f '^[^ ]*/Contents/MacOS/Textoryx' 2>/dev/null
	return 0
}
trap cleanup EXIT INT TERM HUP

# launch <qa-mode> — one instance against a fresh settings dir.
launch() {
	local qa=$1
	pkill -9 -f '^[^ ]*/Contents/MacOS/Textoryx' 2>/dev/null
	sleep 1
	rm -rf "$WORK"
	mkdir -p "$CFG" "$INSTDIR"
	# NPP_QA_NO_DOCK=1 — an accessory app: no Dock tile, so a shots run cannot
	# litter the user's Dock even when the instance is killed on the way out (see
	# AGENTS.md hard constraint 8). The window still raises, still takes the
	# synthetic right-click, and still draws its popup — both shots below are
	# produced with this flag on.
	NPP_QA_INSTANCE_DIR="$INSTDIR" NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_PHASE72="$qa" "$BIN" -settingsDir="$CFG" -nosession < /dev/null > "$WORK/log" 2>&1 &
	PID=$!
}

# screen_size — the desktop's bounds, to park the window at the right edge.
screen_size() { osascript -e 'tell application "Finder" to get bounds of window of desktop' 2>/dev/null \
	| tr -d ' ' | cut -d, -f3,4 | tr ',' ' '; }

# window_frame — the instance's main window, in screencapture's space.
window_frame() {
	as_pid "set f to position of window 1 of p
		set s to size of window 1 of p
		return ((item 1 of f) as text) & \",\" & ((item 2 of f) as text) & \",\" & ((item 1 of s) as text) & \",\" & ((item 2 of s) as text)"
}

# wait_ready — the window is up, parked right, and frontmost.
wait_ready() {
	local i sw sh f ww
	read -r sw sh <<< "$(screen_size)"
	for i in $(seq 1 60); do
		[[ $(as_pid "return (count of windows of p) as text") == 1 ]] && {
			f=$(window_frame)
			[[ $f == *","* ]] || return 1
			ww=${$(echo "$f" | cut -d, -f3)}
			as_pid "set position of window 1 of p to {$((sw - ww - 30)), 90}
				set frontmost of p to true"
			sleep 0.6
			return 0
		}
		sleep 0.5
	done
	return 1
}

# popup_rect — the instance's nameless window, i.e. the tracked menu; empty
# when no menu is open. This is the proof the click landed.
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

# shoot <png> — the popup's own rectangle, a small margin, and the shot.
shoot() {
	local png=$1 rect=$2
	local px=${rect%%,*} rest=${rect#*,}
	local py=${rest%%,*} rest2=${rest#*,}
	local pw=${rest2%%,*} ph=${rest2##*,}
	screencapture -x -o -R"$((px - 8)),$((py - 8)),$((pw + 16)),$((ph + 16))" "$OUT/$png"
	[[ -s "$OUT/$png" ]] || { bad "$png is empty"; return 1; }
	say "$png = $rect"
	return 0
}

# ---------------------------------------------------------------------------

[[ -x $CLICKER && $CLICKER -nt $HERE/../phase70/tray_clicker.m ]] || \
	cc -Wall -Wextra -framework AppKit -framework Foundation -o "$CLICKER" \
	   "$HERE/../phase70/tray_clicker.m" || { bad "the clicker would not build"; exit 1; }

# 1. the edit zone's popup, through a real right-click
say "the edit zone's popup (a real right-click, the shipped contextMenu.xml)"
launch rightclick
wait_ready || { bad "the right-click instance never showed a window"; exit 1; }
grep -q "p72-qa: rightclick ready usepopup=0 custom=1" "$WORK/log" \
	|| bad "the boot seam did not turn Scintilla's own popup off (usepopup=0 custom=1)"
# The caret's offset from the window's top-left corner, printed by the mode a
# beat after the boot seam (the layout has to be final by then). An offset and
# not a screen point, so parking the window first is fine.
for i in $(seq 1 40); do
	grep -q "p72-qa: caret offset=" "$WORK/log" && break
	sleep 0.5
done
off=$(grep -o "caret offset=[0-9]*,[0-9]*" "$WORK/log" | tail -1 | cut -d= -f2)
if [[ $off != *","* ]]; then
	bad "the mode never printed the caret's offset"
	cleanup; exit 1
fi
# URL_INDIC is bit 8 (NppEditorView.h:56). Without the indicator under the
# caret the popup reads "Copy", and the shot would prove nothing about the
# rewrite — so the mask is checked before the click, not after the picture.
mask=$(grep -o "urlmask=[0-9]*" "$WORK/log" | tail -1 | cut -d= -f2)
(( mask & (1 << 8) )) || bad "URL_INDIC is not set under the caret (mask=$mask) — the Copy-link row would not appear"

f=$(window_frame)
wx=${f%%,*}; rest=${f#*,}; wy=${rest%%,*}; rest2=${rest#*,}; ww=${rest2%%,*}
dx=${off%%,*}; dy=${off##*,}

# The window has to be the key window before a right-click reaches a view:
# AppKit gives the activating click to the window and drops the one that
# activates it (measured — the first posted right-click after `set frontmost`
# produced nothing at all, while the second one produced the popup). A left
# click on the title bar is the cheapest way to make it key without touching
# the document.
"$CLICKER" $((wx + ww / 2)) $((wy + 10)) left
sleep 0.8
as_pid "set frontmost of p to true" >/dev/null
sleep 0.5

# The click itself: on the caret, which sits inside a URL. The reference's
# WM_RBUTTONDOWN collapses any selection to the click point before
# WM_CONTEXTMENU arrives, and the port's rightMouseDown: does the same, so the
# popup the click answers with is the copyLink one (ContextMenu.cpp:115-129).
"$CLICKER" $((wx + dx)) $((wy + dy)) right
sleep 1
rect=$(popup_rect)

if [[ $rect == *","* ]]; then
	shoot port-edit-popup.png "$rect" || true
	"$CLICKER" escape
	sleep 0.6
else
	bad "the right click produced no menu window — the WM_CONTEXTMENU port did not answer"
fi
cleanup; sleep 1

# 2. the tab popup, through a real right-click on the tab — the road the picture
#    is supposed to prove: WM_RBUTTONDOWN (TabBar.cpp:1230-1240, select the tab
#    under the cursor) + NM_RCLICK (NppNotification.cpp:1037, the menu at the
#    cursor) → NppTabBarView -rightMouseDown: → the popup. The mode prints the
#    tab's offset from the window's top-left corner and nothing else; the click
#    is posted here, exactly as the edit zone's above. (The mode used to track
#    the menu itself, and that stopped working the day the harness learned to run
#    as an accessory app: NPP_QA_NO_DOCK=1 keeps the user's Dock free of tiles,
#    and an accessory app's own tracked popup never shows — a real click both
#    activates it and is the more faithful road.)
say "the tab popup (a real right-click on the tab — the 17 rows, the folders, the swatches)"
launch tabpopup
wait_ready || { bad "the tab-popup instance never showed a window"; exit 1; }
for i in $(seq 1 40); do
	grep -q "p72-qa: tab offset=" "$WORK/log" && break
	sleep 0.5
done
off=$(grep -o "tab offset=[0-9]*,[0-9]*" "$WORK/log" | tail -1 | cut -d= -f2)
if [[ $off != *","* ]]; then
	bad "the mode never printed the tab's offset"
	cleanup; exit 1
fi
say "    the tab menu has $(grep -o 'rows=[0-9]*' "$WORK/log" | tail -1 | cut -d= -f2) rows"

f=$(window_frame)
wx=${f%%,*}; rest=${f#*,}; wy=${rest%%,*}; rest2=${rest#*,}; ww=${rest2%%,*}
dx=${off%%,*}; dy=${off##*,}
# the same two-step the edit zone needed: make the window key first (the click
# that activates a window is not the click the view sees), then the right-click
# on the tab itself
"$CLICKER" $((wx + ww / 2)) $((wy + 10)) left
sleep 0.8
as_pid "set frontmost of p to true" >/dev/null
sleep 0.5
"$CLICKER" $((wx + dx)) $((wy + dy)) right
sleep 1
rect=$(popup_rect)
if [[ $rect == *","* ]]; then
	shoot port-tab-popup.png "$rect" || true
	"$CLICKER" escape
	sleep 0.6
else
	bad "the right click on the tab produced no menu window — the NM_RCLICK port did not answer"
fi
cleanup; sleep 1

[[ ${KEEP:-0} != 1 ]] && rm -rf "$WORK"
pkill -9 -f '^[^ ]*/Contents/MacOS/Textoryx' 2>/dev/null
say "instances after: $(pgrep -f '^[^ ]*/Contents/MacOS/Textoryx' | wc -l | tr -d ' ')"
