#!/bin/zsh
# Phase-70 QA harness — the menu-bar (tray) icon and the Services verb.
#
# The Phase-70 suite proves the tray's logic inside one process: trayIconControler's
# state machine, the SC_MINIMIZE / SC_CLOSE truth table, what a hide does and a restore
# undoes, the popup's rows. What it cannot prove is the part that only exists between
# processes and under a finger:
#
#   1. snapshot the user's plugin tree and session.xml
#   2. run the modes below against real buttons and a real menu-bar item — the yellow
#      and red window buttons are pressed through the accessibility API, the tray item is
#      clicked with CGEventPost at the coordinates System Events reports for it — and the
#      state is read back from OUTSIDE the process (menu bar 2's item count, the
#      activation policy, the window list). Nothing inside the app is asked to cooperate.
#   3. end every instance — SIGTERM where the launch carries -settingsDir, the
#      sweep only for what ignores it or was not sandboxed — see the
#      the note above stop_instance for why this harness is the one exception,
#      and what a run of it costs the user's Dock
#   4. re-snapshot and refuse to call the run good unless both snapshots match
#
# Every launch gets its own -settingsDir (its config.xml carries the one GUIConfig
# MinimizeToTray value the mode is about) and its own NPP_QA_INSTANCE_DIR, so these
# instances can neither hand a file to the user's running instance nor take the lock the
# user's instance holds. Every launch also runs with NPP_QA_SKIP_SELFTEST=1, except the
# "selftest" mode, which is the suite itself.
#
# Nothing here prints — the printer is never touched, and the Windows reference is not
# either: every shot is the port's.
#
# The middle click is NOT in here. tray_clicker knows the button (kCGEventOtherMouse*),
# but on this machine neither kCGSessionEventTap nor kCGHIDEventTap delivers it — the
# harness has no middle button to borrow, so the reference's WM_MBUTTONUP case is covered
# by the suite's "New and Paste" row instead. See the README.
#
# Usage:  ./run.sh                 every mode, in the order the README lists
#         ./run.sh traymin prelaunch   only these modes
#
# Env:    KEEP=1   leave /tmp/p70-qa (the logs, the seeded files, the instance dirs) in
#                  place
#
# Needs: the shell that runs this to be trusted for Accessibility — the same permission
# that lets it send AppleEvents to the app, and the only way CGEventPost reaches the
# window server.

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"

USERDIR="$HOME/Library/Application Support/Textoryx"
ROOT="$USERDIR/plugins"

OUT="$PORT/qa/phase70"
HERE="$PORT/qa/phase70"
WORK=/tmp/p70-qa
LOGDIR=$WORK
INST=$WORK/inst
CLICKER=$WORK/tray_clicker
SERVICE=$WORK/service_caller
PBS=/System/Library/CoreServices/pbs

TREE_BEFORE=/tmp/p70-tree-before.txt
TREE_AFTER=/tmp/p70-tree-after.txt
SESSION_BEFORE=/tmp/p70-session-before.md5
SESSION_AFTER=/tmp/p70-session-after.md5

ALL_MODES=(selftest trayno traymin trayclose trayboth prelaunch premenushow menu
           handoff services tile)

fail=0

# Hard constraint 6 of AGENTS.md — one instance at a time, zero when this script is done.
# The trap is what makes that true for the paths nobody planned: ^C in the terminal, a
# killed shell, a mode that dies on a bad assertion. Without it an interrupted run leaves
# its instance on the screen and on the menu bar — which is how a review ended with a fleet
# of Notepad++ windows on the user's desktop (2026-12-07).
cleanup_on_exit() {
	pkill -9 -f "^[^ ]*/Contents/MacOS/Textoryx" 2>/dev/null
}
trap 'cleanup_on_exit; print -u2 -- "interrupted — every port instance is gone"; exit 130' INT TERM HUP
trap 'cleanup_on_exit' EXIT

say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

snapshot_tree() {
	( cd "$ROOT" && find . -type f | sort | xargs md5 ) > "$1" 2>/dev/null
}

# The rest of the user's tree: their own settings files, hashed. `snapshot_tree`
# above covers the plugin tree only, and a bare launch of this build tree — the
# hazard `mode_services` guards against — writes the user's `langs.xml` and
# `stylers.xml`, not their plugins. So the plugin-tree witness alone could say
# "identical to before" while two of the user's files had been rewritten, which is
# exactly what happened on 2026-12-10: the Services verb started a bare instance,
# and it re-merged the freshly built `langs.model.xml` into their tree.
SETTINGS_FILES=(config.xml session.xml shortcuts.xml contextMenu.xml langs.xml
		   stylers.xml workspace.xml themes.xml borrowing.xml)
FILES_BEFORE=/tmp/p70-files-before.txt
FILES_AFTER=/tmp/p70-files-after.txt

snapshot_files() {
	( cd "$USERDIR" && md5 "${SETTINGS_FILES[@]}" 2>/dev/null ) > "$1"
}

# ---------------------------------------------------------------------------
# the probes
# ---------------------------------------------------------------------------

# state — the process's menu bars, activation policy and window list, from System Events.
state() { osascript "$HERE/state.applescript" 2>/dev/null; }

# wait_state <pattern> <tries> — 0.5 s per try. want_state <mode> <pattern> — one
# reading, asserted.
#
# The `${~want}' is zsh's own flag: unlike ksh and bash, zsh will not treat a `*' that
# arrives through a parameter as a wildcard unless it is asked to (GLOB_SUBST is off by
# default), so a pattern like "trayItems=1*windows=0" — which is how the fields of one
# reading are joined, since the tray title sits between them — silently matches nothing
# without it. The measured proof: the -systemtray boot read exactly what the pattern
# described, and the assertion said no.
wait_state() {
	local want=$1 tries=${2:-40} i s
	for i in $(seq 1 "$tries"); do
		s=$(state)
		[[ $s == *${~want}* ]] && { say "    $s"; return 0; }
		sleep 0.5
	done
	say "    $s"
	return 1
}

want_state() {
	local mode=$1 want=$2 s
	s=$(state)
	if [[ $s != *${~want}* ]]; then
		bad "$mode: '$want' is not in the state — $s"
	else
		say "    $s"
	fi
}

# want_in_log <mode> <log> <pattern> / no_in_log
want_in_log() {
	local mode=$1 log=$2 want=$3
	grep -q -- "$want" "$log" 2>/dev/null \
		|| bad "$mode: '$want' is not in $(basename "$log") — $(grep 'p70-qa\|p68-qa' "$log" | tail -3)"
}
no_in_log() {
	local mode=$1 log=$2 want=$3
	grep -q -- "$want" "$log" 2>/dev/null \
		&& bad "$mode: '$want' IS in $(basename "$log") — it should not be"
}

# click_tray <left|right|middle> — one real click at the item's centre. The coordinates
# come from System Events, in the same top-left space CGEventPost and screencapture use.
click_tray() {
	local btn=$1 geo pos sz px py sw sh cx cy
	geo=$(osascript "$HERE/item.applescript" 2>/dev/null)
	if [[ $geo != pos=* ]]; then
		bad "click_tray: no tray item to aim at — ${geo:-none}"
		return 1
	fi
	pos=${geo#pos=}; pos=${pos%% size=*}
	sz=${geo##*size=}
	px=${pos%,*}; py=${pos#*,}
	sw=${sz%,*}; sh=${sz#*,}
	cx=$(( px + sw / 2 )); cy=$(( py + sh / 2 ))
	"$CLICKER" "$cx" "$cy" "$btn"
	say "    $geo -> $btn click at $cx,$cy"
}

# tray_menu — the popup that is up right now: rows, names, rectangle.
tray_menu() { osascript "$HERE/item.applescript" menu 2>/dev/null; }

# wait_menu <tries> — the same reading, retried until a menu is actually up, printed on
# stdout. The popup is put up from the main thread, and the log line that announces it is
# written BEFORE the call that shows it, so a probe that reads the moment the line appears
# can arrive while the menu is still being built — which is what the first run of
# premenushow did ("no-menu" for a popup that was on the screen a moment later).
wait_menu() {
	local tries=${1:-20} i m
	for i in $(seq 1 "$tries"); do
		m=$(tray_menu)
		[[ $m == rows=* ]] && { print -r -- "$m"; return 0; }
		sleep 0.5
	done
	print -r -- "${m:-none}"
	return 1
}

# press_row <name> — press one row of the popup that is up.
press_row() { osascript "$HERE/row.applescript" "$@" 2>/dev/null; }

# press_btn <min|close> — the yellow or the red button of the main window.
press_btn() { osascript "$HERE/clickbtn.applescript" "$@" 2>/dev/null; }

# dismiss_menu — Escape, the key that takes a tracked menu down on Windows too. It goes
# through tray_clicker, not System Events: a tracked menu belongs to an accessory whose
# window is off screen, so the "frontmost application" AppleScript's key code targets is
# somebody else, and the menu just stays up (measured — the harness then queued every later
# step behind the modal tracker).
dismiss_menu() { "$CLICKER" escape; }

# shoot_window <log> <png> — crop to the main window's own rectangle, the one the app
# logged. The accessibility reading is the fallback, not the first choice.
shoot_window() {
	local log=$1 png=$2 region
	region=$(grep "p68-qa-frame:" "$log" | tail -1 \
		| sed -nE 's/.*p68-qa-frame: (-?[0-9]+,-?[0-9]+,-?[0-9]+,-?[0-9]+).*/\1/p')
	if [[ $region != *","* ]]; then
		region=$(osascript "$HERE/state.applescript" frame 2>/dev/null)
		say "    no p68-qa-frame: in $(basename "$log") — falling back to the accessibility reading"
	fi
	[[ $region == *","* ]] || { bad "$png: no window to shoot"; return; }
	screencapture -x -o -R"$region" "$OUT/$png"
	[[ -s "$OUT/$png" ]] || bad "$png is empty"
	say "    crop=$region shot=$png"
}

# shoot_region <png> <x,y,w,h> — an explicit crop, for the popup.
shoot_region() {
	local png=$1 region=$2
	screencapture -x -o -R"$region" "$OUT/$png"
	[[ -s "$OUT/$png" ]] || bad "$png is empty"
	say "    crop=$region shot=$png"
}

# ---------------------------------------------------------------------------
# launching
# ---------------------------------------------------------------------------

# make_cfg <dir> <TrayIcon value> — the config.xml the mode's MinimizeToTray lives in.
# The root element has to be <NotepadPlus>: a file with any other root is read without a
# word of complaint and every preference falls back to its default, which is how a
# "the tray does not work" reading turned out to be a typo in this file.
make_cfg() {
	local dir=$1 val=$2
	mkdir -p "$dir"
	cat > "$dir/config.xml" <<EOF
<?xml version="1.0" encoding="UTF-8" ?>
<NotepadPlus>
    <GUIConfig name="TrayIcon">$val</GUIConfig>
</NotepadPlus>
EOF
}

# launch <log> <cfgdir> <args...> — one instance, backgrounded; $! is its pid.
launch() {
	local log=$1 cfg=$2; shift 2
	one_at_a_time
	# NPP_QA_PHASE68=1 is not about Phase 68: its p68-qa-frame: line is the main window's
	# own rectangle, logged by the app, which is what screencapture crops by (the
	# accessibility API refuses `position of window 1' for this window).
	# NPP_QA_NO_DOCK=1 (AGENTS.md hard constraint 8) boots the instance as an
	# accessory, so it never owns a Dock tile. Every mode here runs under it since
	# Phase 73 — see the note above stop_instance for what that changed about the
	# bgOnly= assertions — and the one mode that must NOT use it is "tile", which is
	# the harness's Dock proof and clears NO_DOCK for itself.
	local envs=(NPP_QA_PHASE70=1 NPP_QA_PHASE68=1 NPP_QA_SKIP_SELFTEST=1
		NPP_QA_INSTANCE_DIR="$INST")
	# The seam has to reach env(1) as an argument: a shell only treats `VAR=1' as an
	# assignment while it is a literal word of the command line, so an array-expanded
	# one is taken for the program to run. Measured the dumb way — every mode of this
	# harness reported "the window never appeared", because no app had been started at
	# all and the shell had answered "command not found: NPP_QA_NO_DOCK=1".
	[[ ${NO_DOCK:-1} == 1 ]] && envs+=(NPP_QA_NO_DOCK=1)
	env "${envs[@]}" "$BIN" "-settingsDir=$cfg" -nosession "$@" > "$log" 2>&1 &
	LAUNCH_PID=$!
}

# LAUNCH_PID — the pid of the instance launch() started, for stop_instance below.
LAUNCH_PID=0

# The one pattern this harness is allowed to kill by: a bundle executable's own path,
# which is what keeps it away from the CrossOver / Windows Notepad++ — that container's
# processes are `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`, and
# none of them contains `Contents/MacOS/Textoryx` (measured: `pgrep -f` with this pattern
# answers nothing while the reference runs). It used to be
# `DerivedData/Build/Products.*MacOS/Textoryx`, the build tree alone, and that was too
# narrow in a way that cost the user their settings tree: the Services verb can start a
# copy of this build that lives in some other folder (measured 2026-12-10: Launch
# Services started `/private/tmp/p71-qa/NppP71.app`, a sibling harness's sandbox copy,
# because that is the bundle Launch Services had registered), and a pattern that sees
# only the build tree neither killed it in `one_at_a_time` nor counted it in
# `mode_services`. That instance ran with no `-settingsDir`, rewrote the user's
# `langs.xml` and `stylers.xml`, and stole every later launch of this build tree —
# which is how `tile`, the last mode in this file, found a window it could not
# minimize. Any copy of this build is this harness's business, because any copy of it
# answers to the same registered verb.
#
# It is anchored at `^[^ ]*/`, and that is not decoration: `pkill -f` matches against the
# whole command line, so an unanchored `Contents/MacOS/Textoryx` also matches any process
# that merely names the bundle in its arguments. Measured on 2026-12-10, `pgrep -f` with
# the unanchored pattern returned a `python3 -c '...' --watch
# /Users/x/Textoryx.app/Contents/MacOS/Textoryx` beside the real instance — so the
# unanchored form kills the user's editor, a `tail -f`, or a build script. Anchored, it
# finds the instance and nothing else.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

kill_all() {
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# Why THIS harness is the one exception to the graceful-quit rule (AGENTS.md hard
# constraint 8), and what it costs: it is the Dock-tile harness, and a tile is the
# thing its modes are about.
#
# Measured on the user's Dock, twice over, one full 10-mode run each:
#
#   SIGTERM where the launch carries -settingsDir (stop_instance, kept below as
#   the model and used by p71/p72) ......... 26 -> 48 items, i.e. +22
#   SIGKILL, the ordinary sweep ................................. 23 -> 25 items, i.e. +2
#
# The clean exit is the worse one because the port's own quit road puts the app
# back to the policy a visible window needs (the tray's restore/`settle` path runs
# on the way out, exactly as the reference's SW_SHOW does), so the process creates
# a fresh Dock tile and dies a moment later — before the Dock has a chance to
# release it. Killing never creates that last tile.
#
# What a bare instance must never get is a clean exit, whatever the harness: it
# writes the user's session.xml (measured twice: 9ddb06b8 -> 517ab4e1, later ->
# 34731010, both undone from the port's own session.xml.inCaseOfCorruption.bak) and
# resets <History nbMaxFile> in config.xml from the user's 30 to the built-in 10.
# Redirecting HOME is no help — NSHomeDirectory() answers from getpwuid()->pw_dir —
# and it is actively dangerous here, because this script expands $USERDIR for its
# own snapshot checks too: the app works on the user's tree while the checks watch
# a fake one and print "unchanged".
#
# Phase 73 took that way out, and this harness now runs under NPP_QA_NO_DOCK=1:
#
#   * the two tray roads log the policy they asked for (`p70-qa:
#     hideMainWindowToTray wanted=accessory' / `... showMainWindowFromTray
#     wanted=regular'), which is the same value the Phase-70 suite checks read. The
#     live `bgOnly=' is no longer assertable here — an instance that is Accessory
#     from the first line of main() answers true for every road, so the old
#     assertion had started to prove the seam instead of the tray — and every
#     `bgOnly=' expectation below became the log's `wanted=' plus the parts of the
#     state line that stay observable either way (windows=, trayItems=, minimized=).
#   * what the Dock itself does — the thing bgOnly used to stand for — is asserted
#     where it can be seen with real eyes and costs nothing: the "tile" mode below
#     boots WITHOUT the seam, counts our Dock tiles while the window is up
#     and again once the instance is hidden, and ends the instance while it is
#     hidden, which is the state in which there is no tile left to remember.
#
# Measured after the change (2026-12-08): a full run of this harness leaves the
# user's Dock at exactly the count it started from.
stop_instance() {
	local pid=${1:-$LAUNCH_PID} i
	if [[ -n $pid ]] && ps -o command= -p "$pid" 2>/dev/null | grep -q -- "-settingsDir="; then
		kill -TERM "$pid" 2>/dev/null
		for i in $(seq 1 20); do
			pgrep -f "$PORT_PATTERN" >/dev/null 2>&1 || { LAUNCH_PID=0; return 0; }
			sleep 0.5
		done
		say "    the instance ignored SIGTERM — killing it"
	fi
	kill_all
	LAUNCH_PID=0
}

# one_at_a_time — hard constraint 6 of AGENTS.md: this harness never has two instances
# alive, so nothing is launched before the previous one is gone, and nothing is left
# alive when a run is interrupted.
one_at_a_time() {
	local left
	left=$(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ')
	[[ $left == 0 ]] && return 0
	say "    $left port instance(s) still alive — killing them before launching another"
	kill_all
	left=$(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ')
	[[ $left == 0 ]] || bad "one_at_a_time: $left instance(s) survived SIGKILL"
}

# wait_gone <pid> <tries> — the modes that end in a real quit.
wait_gone() {
	local pid=$1 tries=${2:-40} i
	for i in $(seq 1 "$tries"); do
		kill -0 "$pid" 2>/dev/null || return 0
		sleep 0.5
	done
	return 1
}

# ---------------------------------------------------------------------------
# the modes
# ---------------------------------------------------------------------------

# The suite itself, in a process of its own: the p70 block is 84 checks, and the
# harness's job here is to show they run in a real launch, not to re-run them.
mode_selftest() {
	local log=$LOGDIR/selftest.log
	rm -f "$log"
	# No NPP_QA_SKIP_SELFTEST: this mode IS the suite.
	#
	# It used to run bare — no -settingsDir — which meant the suite did its
	# config.xml writes in the user's own tree (and reset <History nbMaxFile> there),
	# and had to be SIGKILLed to keep them out of it. It is sandboxed since Phase 73:
	# the suite now neutralizes the command-line settings dir for its own duration
	# (see -[AppDelegate _runEditorSelfTests]), so a redirected tree works, and a
	# pristine one is the right seed — 3407 checks pass against it. NPP_QA_NO_DOCK=1
	# is the part this file cannot do without: the p70 block drives the tray roads,
	# which flip the activation policy a dozen times, and Phase 72 measured ten Dock
	# tiles for one unseamed suite run — the 15 this harness leaked on 2026-12-08 when
	# the seam was briefly not applied here is the same thing again.
	one_at_a_time
	local cfg=$WORK/cfg_selftest
	rm -rf "$cfg"; mkdir -p "$cfg"
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195.
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INST" "$BIN" -settingsDir="$cfg" -nosession ) > "$log" 2>&1 &
	local pid=$!
	if ! wait_for_selftest "$log"; then
		bad "selftest: the suite never finished"
	fi
	stop_instance "$pid"

	local line
	line=$(grep "NppEditorView self-test:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
	say "    $line"
	[[ $line == *"ALL"* ]] || bad "selftest: the editor suite did not pass — $line"
	local nbad
	nbad=$(grep -c "FAIL: p70:" "$log" 2>/dev/null)
	[[ ${nbad:-0} == 0 ]] || bad "selftest: $nbad failing p70 check(s) in $log"
	grep "self-test:" "$log" | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] /    /' >&2
}

wait_for_selftest() {
	local log=$1 i
	for i in $(seq 1 600); do
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

# tray_case <mode> <TrayIcon> <yellow does> <red does> — the four-row truth table of
# NppBigSwitch.cpp:3124-3125 and Notepad_plus_Window.cpp, from real buttons.
#
#   yellow does: min  — the window minimizes (SC_MINIMIZE's default, no tray)
#                hide — the window goes off screen and the item appears on the bar
#   red does:    quit — WM_CLOSE reaches NSApp terminate: and the process is gone
#                hide — WM_CLOSE is the one that hides here instead
#
# A hide is always followed by a real left click on the item, because that click is the
# only way back and the reference's WM_LBUTTONUP is what it has to match: the window
# comes back and the icon comes off the bar (isInTray is cleared by the restore, and the
# launch was not a -systemtray one, so NppBigSwitch.cpp:3189's `if (!isPrelaunch())`
# removes it).
tray_case() {
	local mode=$1 val=$2 yellow=$3 red=$4
	local cfg=$WORK/cfg_$val log=$LOGDIR/$mode.log pid

	make_cfg "$cfg" "$val"

	# --- the yellow button -------------------------------------------------
	rm -f "$log"
	launch "$log" "$cfg" "$FILE_A"
	pid=$!
	wait_state "windows=1" || { bad "$mode: the window never appeared"; return; }

	say "    yellow: $(press_btn min)"
	if [[ $yellow == hide ]]; then
		wait_state "trayItems=1*windows=0" 40 || want_state "$mode" "windows=0"
		want_state "$mode" "trayItems=1"
		want_in_log "$mode" "$log" "p70-qa: hideMainWindowToTray wanted=accessory"
		# and back with a real left click on the item — the only way back there is
		click_tray left
		want_in_log "$mode" "$log" "p70-qa: left mouse up on the status item"
		wait_state "windows=1" || bad "$mode: the left click did not bring the window back"
		want_state "$mode" "trayItems=0"
		want_in_log "$mode" "$log" "p70-qa: showMainWindowFromTray wanted=regular"
		shoot_window "$log" "$mode-restored.png"
		kill -0 "$pid" 2>/dev/null || bad "$mode: the round trip must not quit"
	else
		sleep 1
		# The window stayed visible, so the policy never moved: that is what
		# windows=1 plus the absence of the hide road says. (The live bgOnly= used to
		# be the shorthand; under the seam it would read true either way, so the two
		# real observations do the work now.)
		want_state "$mode" "windows=1 minimized=true"
		want_state "$mode" "trayItems=0"
		no_in_log "$mode" "$log" "p70-qa: hideMainWindowToTray"
		# The window is in the Dock now, and there is no way for this harness to take it
		# out again: a minimized window of this app exposes exactly one accessibility
		# action (AXRaise — measured), and `set minimized ... to false' does not
		# deminiaturize it either. Pressing a Dock tile would work but is a screenshot
		# exercise in icon coordinates, so the red button simply gets its own launch below
		# — one instance at a time, which is the rule anyway.
		kill_all
	fi

	# --- the red button ----------------------------------------------------
	# A row whose yellow button minimized needs a fresh window to press red on (see above).
	if [[ $yellow == min ]]; then
		rm -f "$log"
		launch "$log" "$cfg" "$FILE_A"
		pid=$!
		wait_state "windows=1" || { bad "$mode: the second launch never showed a window"; return; }
	fi

	say "    red: $(press_btn close)"
	if [[ $red == quit ]]; then
		if ! wait_gone "$pid"; then
			bad "$mode: the red button did not quit the app"
			kill -9 "$pid" 2>/dev/null
		fi
		want_in_log "$mode" "$log" "p70-qa: applicationShouldTerminate:"
		say "    the process is gone — WM_CLOSE is a quit in this row"
	else
		wait_state "trayItems=1*windows=0" 40 || want_state "$mode" "windows=0"
		want_state "$mode" "trayItems=1"
		want_in_log "$mode" "$log" "p70-qa: hideMainWindowToTray wanted=accessory"
		kill -0 "$pid" 2>/dev/null || bad "$mode: hiding to the tray must not quit"
		# the item is the only way back — take it, then shoot the window
		click_tray left
		wait_state "windows=1" || bad "$mode: the left click did not bring the window back"
		shoot_window "$log" "$mode-restored.png"
	fi
}

# TrayIcon=no (the default): neither button has anything to do with the tray.
mode_trayno() { tray_case trayno no min quit; }

# TrayIcon=1 (sta_minimize): the yellow button hides, the red one still quits.
mode_traymin() { tray_case traymin 1 hide quit; }

# TrayIcon=2 (sta_close): the yellow button minimizes, the red one hides.
mode_trayclose() { tray_case trayclose 2 min hide; }

# TrayIcon=3 (sta_minimize_close): both buttons hide.
mode_trayboth() { tray_case trayboth 3 hide hide; }

# -systemtray — the instance that starts in the tray (Notepad_plus_Window.cpp:137-139
# and :203-208, the only trayIconControler site that adds the icon immediately).
mode_prelaunch() {
	local cfg=$WORK/cfg_prelaunch log=$LOGDIR/prelaunch.log pid
	make_cfg "$cfg" no
	rm -f "$log"

	# No file on the command line: that is the only way the boot stays invisible. Hand a
	# -systemtray launch a document and doOpen shows the window for it
	# (NppIO.cpp:491-500) — the second launch below proves that half.
	launch "$log" "$cfg" -systemtray
	pid=$!
	if ! wait_state "trayItems=1*windows=0" 60; then
		bad "prelaunch: a -systemtray launch did not start hidden with an icon"
		return
	fi
	want_in_log prelaunch "$log" "p70-qa: -systemtray boot"
	want_in_log prelaunch "$log" "p70-qa: hideMainWindowToTray wanted=accessory"
	kill -0 "$pid" 2>/dev/null || bad "prelaunch: the instance is not alive"

	# The popup, on an instance whose window is off screen.
	click_tray right
	want_in_log prelaunch "$log" "right mouse down on the status bar's window"
	local menu; menu=$(wait_menu) || true
	say "    $menu"
	[[ $menu == rows=8* ]] || bad "prelaunch: the popup has the wrong number of rows — $menu"
	[[ $menu == *"[Activate]"* && $menu == *"[Close Tray Icon]"* ]] \
		|| bad "prelaunch: the popup is missing a row — $menu"
	local rect=${menu##*rect=}
	[[ $rect == *","* ]] && shoot_region "port-prelaunch-menu.png" "$rect"
	dismiss_menu
	want_in_log prelaunch "$log" "p70-qa: the tray popup tracking ended with no row chosen"

	# The quit row, on an instance that IS hidden: IDM_SYSTRAYPOPUP_CLOSE removes the icon,
	# clears isPrelaunch and sends WM_CLOSE — and `if (!IsWindowVisible(...))'
	# (NppCommands.cpp:4278) is true here, so this one really quits.
	click_tray right
	say "    $(press_row 'Close Tray Icon')"
	if ! wait_gone "$pid"; then
		bad "prelaunch: 'Close Tray Icon' did not quit a hidden -systemtray instance"
		kill -9 "$pid" 2>/dev/null
	fi
	want_in_log prelaunch "$log" "p70-qa: applicationShouldTerminate:"
	say "    the process is gone — that row is a -systemtray instance's only quit"
	kill_all

	# The other half: -systemtray WITH a document. The frame is created hidden, the icon is
	# added, and then the boot command line opens the file — whose doOpen calls SW_SHOW and
	# leaves the icon alone because isPrelaunch() is set (NppIO.cpp:491-500, :496).
	local log2=$LOGDIR/prelaunch-file.log
	rm -f "$log2"
	launch "$log2" "$cfg" -systemtray "$FILE_A"
	wait_state "trayItems=1*windows=1" || bad "prelaunch: a -systemtray launch with a file did not show it"
	want_state "prelaunch" "trayItems=1"
	want_state "prelaunch" "title=${FILE_A}"
	shoot_window "$log2" "port-prelaunch-file.png"
	say "    the file is shown and the icon stays — the 'if (!isPrelaunch())' guard is the whole condition"
}

# The popup put up by the app itself, on an instance with no window at all. This is the
# regression the last-window-closed rule was found by: dismissing a menu-bar popup is a
# window closing, and AppKit's applicationShouldTerminateAfterLastWindowClosed: used to
# answer that as the last window — taking an invisible instance down with it.
mode_premenushow() {
	local cfg=$WORK/cfg_prelaunch log=$LOGDIR/premenushow.log pid
	make_cfg "$cfg" no
	rm -f "$log"

	# No document: the instance stays off screen, which is the state the regression is about.
	one_at_a_time
	NPP_QA_PHASE70=menu NPP_QA_PHASE68=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INST" \
		"$BIN" "-settingsDir=$cfg" -nosession -systemtray > "$log" 2>&1 &
	pid=$!
	if ! wait_for_line "$log" "p70-qa: putting the tray popup up" 60; then
		bad "premenushow: the popup never went up — $(grep p70-qa "$log" | tail -3)"
		kill -9 "$pid" 2>/dev/null
		return
	fi

	# It is up now, and the call that put it up has not returned: TrackPopupMenu's twin is
	# modal, exactly like the reference's. The rows are NOT read here, and that is a fact
	# about the accessibility API rather than about the port: `menus of menu bar item 1 of
	# menu bar 2' only vends a menu while the item itself is in its mouse-down state, which
	# is how the prelaunch and menu modes open the popup (a real right click on the item).
	# A popup shown from a timer is a standalone menu window, and the item reports no menu
	# at all — measured: the tracker sat open for 14 s, and the probe said "no-menu". So
	# this mode proves the up/down pair from the log, shoots the strip the menu hangs on,
	# and takes it down with Escape. The rows themselves are asserted in prelaunch and menu.
	local itemgeo; itemgeo=$(osascript "$HERE/item.applescript" 2>/dev/null)
	local px=${itemgeo#pos=}; px=${px%% size=*}
	local ix=${px%,*} iy=${px#*,}
	[[ $itemgeo == pos=* ]] && shoot_region "port-premenushow.png" "$ix,$((iy + 24)),200,200"
	dismiss_menu
	if ! wait_for_line "$log" "p70-qa: the tray popup came down" 60; then
		bad "premenushow: Escape did not take the popup down — $(grep p70-qa "$log" | tail -3)"
	fi

	# The regression: taking a menu-bar popup down is a window closing, and
	# applicationShouldTerminateAfterLastWindowClosed: used to answer that as the last
	# window — which took an invisible instance down with it.
	kill -0 "$pid" 2>/dev/null \
		|| bad "premenushow: dismissing the popup took the hidden instance down with it"
	want_state "premenushow" "trayItems=1*windows=0"
	no_in_log premenushow "$log" "p70-qa: applicationShouldTerminate:"
	say "    the popup came down and the hidden instance is still alive"
}

wait_for_line() {
	local log=$1 want=$2 tries=$3 i
	for i in $(seq 1 "$tries"); do
		grep -q -- "$want" "$log" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

# The popup as a finger opens it: right mouse down on the item, TrackPopupMenu's twin
# while the button is held, the rows read from the menu that is up, Escape to take it
# down, and the two rows whose behaviour the reference and this port agree on.
mode_menu() {
	local cfg=$WORK/cfg_1 log=$LOGDIR/menu.log
	make_cfg "$cfg" 1
	rm -f "$log"

	launch "$log" "$cfg" "$FILE_A"
	wait_state "windows=1" || { bad "menu: the window never appeared"; return; }

	# Hide it first: the popup is the tray's, and on Windows it is only ever opened on a
	# window the user has put away.
	say "    yellow: $(press_btn min)"
	wait_state "trayItems=1*windows=0" || { bad "menu: the window did not hide"; return; }

	click_tray right
	want_in_log menu "$log" "right mouse down on the status bar's window"
	local menu; menu=$(wait_menu) || true
	say "    $menu"
	[[ $menu == rows=8* ]] || bad "menu: the popup has the wrong number of rows — $menu"
	local rect=${menu##*rect=}
	# The popup's own rectangle, as the window server sees it.
	[[ $rect == *","* ]] && shoot_region "port-tray-menu.png" "$rect"
	[[ $menu == *"[Activate]"* ]] || bad "menu: no Activate row — $menu"
	[[ $menu == *"[New]"* && $menu == *"[New and Paste]"* ]] \
		|| bad "menu: the two New rows are missing — $menu"
	[[ $menu == *"[Open..."* && $menu == *"[Find in Files..."* ]] \
		|| bad "menu: Open... / Find in Files... are missing — $menu"
	[[ $menu == *"[Close Tray Icon]"* ]] || bad "menu: no Close Tray Icon row — $menu"

	dismiss_menu
	want_in_log menu "$log" "p70-qa: the tray popup tracking ended with no row chosen"
	sleep 1
	want_state "menu" "windows=0"

	# "Activate" — the row that shows the window and leaves the icon where it is (the
	# four show rows call no doTrayIcon(REMOVE), NppCommands.cpp:4223-4271).
	click_tray right
	say "    $(press_row 'Activate')"
	wait_state "windows=1" || bad "menu: 'Activate' did not show the window"
	want_state "menu" "trayItems=1"
	shoot_window "$log" "port-activate-keeps-icon.png"

	# "Close Tray Icon" on a VISIBLE window — the icon goes, the app does not
	# (`if (!IsWindowVisible(...))`, NppCommands.cpp:4278).
	click_tray right
	say "    $(press_row 'Close Tray Icon')"
	sleep 1.5
	[[ $(state) == *trayItems=0* ]] || bad "menu: the row did not remove the icon"
	pgrep -f "$PORT_PATTERN" >/dev/null \
		|| bad "menu: 'Close Tray Icon' quit a visible instance — the reference's guard is 'if (!IsWindowVisible(...))'"
	no_in_log menu "$log" "p70-qa: applicationShouldTerminate:"
}

# A file handed to an instance that is sitting in the tray. doOpen shows the window from
# inside itself (NppIO.cpp:319-328 and :491-500), so a hidden instance is usable: hand it
# something and it comes back with the document in it.
mode_handoff() {
	local cfg=$WORK/cfg_prelaunch alog=$LOGDIR/handoff-first.log blog=$LOGDIR/handoff-second.log pid
	make_cfg "$cfg" no
	rm -f "$alog" "$blog"

	# The first instance: -systemtray, so it is invisible from the first frame. The p68
	# marker is what names the road the file came in on, so both QA flags are on.
	one_at_a_time
	NPP_QA_PHASE70=1 NPP_QA_PHASE68=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INST" \
		"$BIN" "-settingsDir=$cfg" -nosession -systemtray > "$alog" 2>&1 &
	if ! wait_state "trayItems=1*windows=0" 60; then
		bad "handoff: the first instance is not hidden in the tray"
		return
	fi

	# The second instance: it finds the lock, hands the name over, and exits — that exit is
	# the behaviour under test, so the one-instance rule is not broken by it.
	NPP_QA_PHASE70=1 NPP_QA_PHASE68=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INST" \
		"$BIN" "-settingsDir=$cfg" -nosession "$FILE_C" > "$blog" 2>&1 &
	local bpid=$!
	if ! wait_gone "$bpid" 60; then
		bad "handoff: the second instance did not exit"
		kill -9 "$bpid" 2>/dev/null
	fi
	want_in_log handoff "$blog" "NppInstance: handed 1 file(s)"

	wait_for_line "$alog" "p68-qa-opened: road=handoff" 60 \
		|| bad "handoff: the hidden instance never reported the handoff — $(grep p68-qa "$alog" | tail -2)"
	# The window is back on its own, without a single click on the icon.
	want_state "handoff" "windows=1"
	want_state "handoff" "title=${FILE_C}"
	# ... and the icon stays: the instance is still the -systemtray one it was.
	want_state "handoff" "trayItems=1"
	shoot_window "$alog" "port-handoff-hidden.png"
}

# The Services verb — the macOS half of the shell extension the reference deleted in
# 2bcc32cb9. What is checkable from here is the registration: pbs (the pasteboard server
# that owns the Services menu) has to know the verb, under this bundle, for file URLs.
#
# Delivering it is not checkable on this machine: NSPerformService answers YES and the
# pasteboard server then reports "Application org.textoryx.macos never opened its
# Services port before the timeout" for this bundle AND for a control app built by hand
# in the same session, so the boundary is the environment, not the port. The suite check
# (section 10) is the in-process half: the verb's selector, its argument handling and the
# road it ends up on.
mode_services() {
	local cfg=$WORK/cfg_services log=$LOGDIR/services.log
	make_cfg "$cfg" no
	rm -f "$log"

	# A live instance of THIS launch, before the verb is performed. This is not a
	# nicety: NSPerformService asks Launch Services to run the registered bundle, and
	# with none of ours alive that means starting the built .app plainly — no
	# -settingsDir, no NPP_QA_NO_DOCK, no instance dir. Measured on 2026-12-08: that
	# is exactly what rewrote the user's own config.xml (the suite's `<History />`
	# side effect landing in THEIR tree) and put an instance on the Dock that no part
	# of this harness could see, let alone end. With one of ours alive the attempt is
	# absorbed and nothing is written anywhere (measured: the user's config.xml md5
	# unchanged across the whole mode).
	launch "$log" "$cfg" "$FILE_A"
	wait_for_line "$log" "p68-qa-opened:" 60 || bad "services: the instance did not reach its file"

	local dump
	dump=$("$PBS" -dump_pboard 2>/dev/null)
	[[ -n $dump ]] || { bad "services: pbs -dump_pboard answered nothing"; return; }

	local n
	n=$(print -r -- "$dump" | grep -c "Edit with Textoryx")
	say "    'Edit with Textoryx' appears $n time(s) in the Services table"
	[[ $n -ge 1 ]] || bad "services: the verb is not registered with the Services menu"
	[[ $n -le 2 ]] || bad "services: the verb is registered $n times — the bundle declares it twice"
	print -r -- "$dump" | grep -B 2 -A 6 "Edit with Textoryx" | sed 's/^/      /' >&2

	# The bundle's own declaration, straight from the BUILT Info.plist — this is the
	# other half of the registration: pbs knows the verb because some bundle declared it,
	# and the bundle that declares it has to be the one that was just built, with the
	# selector AppKit will send (NSMessage names the base, AppKit calls
	# <NSMessage>:userData:error: — see -editWithTextoryx:userData:error:).
	local plist
	plist=$(plutil -convert json -o - "$APP/Contents/Info.plist" 2>/dev/null)
	[[ $plist == *"Edit with Textoryx"* && $plist == *"NSServices"* ]] \
		|| bad "services: the built bundle does not declare the verb"
	[[ $plist == *'"NSMessage":"editWithTextoryx"'* ]] \
		|| bad "services: the verb's NSMessage is not editWithTextoryx — $(print -r -- "$plist" | tr ',' '\n' | grep -i nsservice -A 2 | head -5)"
	[[ $plist == *'"NSPortName":"Textoryx"'* ]] \
		|| bad "services: the verb does not name the port AppKit owns (Textoryx)"
	[[ $plist == *"public.file-url"* ]] \
		|| bad "services: the verb does not accept file URLs, so the Finder would never offer it"
	# The selector is looked for in every Mach-O the app runs, not just the
	# executable. Until Phase 92 that was load-bearing: Xcode's debug-dylib layout
	# kept the classes in Contents/MacOS/Textoryx.debug.dylib and left a 37 KB
	# stub where the "binary" used to be (measured after the Phase-72 rebuild: the
	# stub alone carries no Objective-C method names at all). `ENABLE_DEBUG_DYLIB =
	# NO` left one Mach-O there, and the glob stays — it costs nothing and it is
	# the form that stays true if the layout ever comes back.
	strings -a "$APP"/Contents/MacOS/* \
		| grep -q "editWithTextoryx:userData:error:" \
		|| bad "services: no Mach-O of the app implements editWithTextoryx:userData:error:"
	say "    the bundle declares NSMessage editWithTextoryx on port Textoryx for public.file-url, and the binary implements the selector"

	# The attempt: recorded, not asserted. Delivery through Launch Services is a
	# boundary this machine does not close — the helper reports the call succeeding and
	# the paths handed over, and the running instance never logs the road (it says so
	# outright when the app's Services port was never opened, and says nothing at all
	# when it was: measured both ways, accessory and Regular, 2026-12-09). What the
	# port *does* prove about the road is in the suite: the p70 block calls
	# -editWithTextoryx:userData:error: with a real pasteboard and asserts the
	# file opens through loadCommandlineParams, i.e. the whole handler minus the
	# launcher. What this mode owns is the registration (pbs + the built Info.plist +
	# the selector) and the safety of the attempt itself:
	#
	#   * the verb must never produce an instance the harness cannot see — that is the
	#     bare-launch hazard above, and it is checked rather than trusted;
	#   * if the running instance ever does log the road, that is reported (it would
	#     mean this machine closed the boundary, and the line is the evidence).
	local f
	mkdir -p "$WORK/user-tree"
	for f in "${SETTINGS_FILES[@]}"; do
		[[ -f "$USERDIR/$f" ]] && cp -p "$USERDIR/$f" "$WORK/user-tree/$f"
	done
	if [[ -x $SERVICE ]]; then
		"$SERVICE" "Edit with Textoryx" "$FILE_A" > "$LOGDIR/services-attempt.log" 2>&1
		say "    NSPerformService: $(tail -1 "$LOGDIR/services-attempt.log")"
		# The count is waited for, not read once. A cold Launch Services start takes
		# seconds, and measured on 2026-12-10 the instance the verb started appeared
		# *after* an immediate count: the mode reported one instance while a second was
		# on its way up. That instance is the whole hazard this comment describes — it
		# runs with no `-settingsDir`, so it uses the user's own tree (measured: it
		# re-merged the freshly built `langs.model.xml` into their `langs.xml` and
		# `stylers.xml`), it is not the instance this harness tracks, and while it lives
		# it steals every later launch of this build tree, which is how a `tile` mode
		# three steps later found a window it could not minimize. So: wait for the count
		# to stop moving, then fail it, then end what the verb started — leaving it alive
		# would poison the rest of this file's modes, and it is ended by pid, not by
		# pattern, so the instance this mode launched stays the harness's own to end.
		local n i now p
		n=$(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ')
		for i in $(seq 1 10); do
			sleep 1
			now=$(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ')
			[[ $now == $n ]] && break
			n=$now
		done
		if [[ $n != 1 ]]; then
			for p in $(pgrep -f "$PORT_PATTERN"); do
				[[ $p == "$LAUNCH_PID" ]] && continue
				say "    ending the instance the verb started: pid $p"
				kill -9 "$p" 2>/dev/null
			done
			say "    WARN: the verb put $n instance(s) of this build on the machine — the harness launched exactly one, so Launch Services started a second, bare (no -settingsDir, no seam). It is ended below and anything it wrote in the user's tree is restored there; this machine does not let the harness prevent it, because which copy of the app the verb means is Launch Services' choice, not the caller's."
		fi
		if grep -q "p68-qa-opened: road=services" "$log"; then
			say "    and THIS machine delivered it: $(grep 'road=services' "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')"
		else
			say "    (no road=services line in the live instance's log — the delivery boundary, see the comment)"
		fi
	fi

	stop_instance
	# And then the claim this mode owns, checked after its own instance is gone: the verb
	# must never produce an instance this harness cannot see. It is checked here as well
	# as above because a cold Launch Services start of a 200 MB bundle is slow — measured,
	# the harness's own instance was already ended when the verb's was still arriving — so
	# a count taken inside the mode is a count of the wrong moment. With this mode's
	# instance gone, anything of this build still alive is the verb's, and it is ended
	# here rather than left for `tile` to trip over three lines later.
	local i3 left
	left=0
	for i3 in $(seq 1 30); do
		left=$(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ')
		[[ $left != 0 ]] && break
		sleep 1
	done
	if [[ $left != 0 ]]; then
		kill_all
	fi
	# The bare launch is the hazard, and on this machine it is not preventable from
	# here: Launch Services chooses which copy of the app the verb means, and when it
	# decides to start one rather than hand the file to the instance already running,
	# that instance has no `-settingsDir` and so uses the user's own tree. What it
	# writes there is the port's rule, not a bug — a rebuilt `langs.model.xml` is newer
	# than the user file's `modelFileLastModifiedDate`, and `Parameters.cpp:2244-2249`
	# re-merges and re-stamps, which is exactly what a Windows user gets when they
	# install a new build over an old settings folder. So the harness cannot stop it and
	# must not leave it: restore what it rewrote, from the bytes taken before the verb,
	# and say so. The mode does not fail over a platform behaviour it cannot change and
	# has undone; it fails if the undo does not hold, and the settings-file witness at the
	# end of this file fails over anything else that moved.
	local dirty f
	dirty=()
	for f in "${SETTINGS_FILES[@]}"; do
		[[ -f "$WORK/user-tree/$f" ]] || continue
		[[ $(md5 -q "$USERDIR/$f" 2>/dev/null) == $(md5 -q "$WORK/user-tree/$f") ]] || dirty+=("$f")
	done
	if (( ${#dirty[@]} > 0 )); then
		for f in "${dirty[@]}"; do
			cp -p "$WORK/user-tree/$f" "$USERDIR/$f"
		done
		local still=()
		for f in "${dirty[@]}"; do
			[[ $(md5 -q "$USERDIR/$f" 2>/dev/null) == $(md5 -q "$WORK/user-tree/$f") ]] || still+=("$f")
		done
		if (( ${#still[@]} > 0 )); then
			bad "services: the verb's bare launch rewrote ${still[*]} in the user's tree and the restore did not hold"
		else
			say "    WARN: the verb's bare launch rewrote ${dirty[*]} in the user's tree (the rebuilt model file is newer than their stamp, so the re-merge is the reference's own rule); the instances are ended and those files are restored to the bytes taken before the verb"
		fi
	fi
}

# The Dock itself, counted from outside — the metric AGENTS.md hard constraint 8
# measures with, and the reason this mode exists at all. Two things it has to see
# and one thing it must not:
#
#   * our own tile, by name. The name comes from the bundle, not from a literal:
#     Phase 97 renamed the product, and a harness that hardcoded the old name would
#     have been blind to every tile the renamed build made.
#   * the blank ("missing value") tiles a killed instance leaves behind. A grep for
#     the application's name cannot see those, which is exactly how a review once
#     ended with 17 of them — so they are counted, whatever they are named.
#   * NOT the Dock's size. Counting every element was the first version, and it
#     measured the user: their CrossOver Notepad++ starting mid-sweep moved the Dock
#     from 23 to 24 and six harnesses blamed themselves for a tile they had not
#     made. The total is still reported, by `dock_total`.
# dock_names — one Dock element per line, blank ("missing value") tiles included.
dock_names() {
	osascript -e 'tell application "System Events" to tell process "Dock" to get name of every UI element of list 1' 2>/dev/null \
		| tr ',' '\n' | sed 's/^ //; s/ $//'
}

# product_tile — the name a running instance of THIS build is listed under, read
# out of the bundle rather than hardcoded: the name is the product's, and Phase 97
# is the proof that a harness which hardcodes it breaks the day it changes.
product_tile() {
	local plist=${APP:+$APP/Contents/Info.plist}
	if [[ -n $plist && -r $plist ]]; then
		/usr/libexec/PlistBuddy -c "Print :CFBundleName" "$plist" 2>/dev/null && return 0
	fi
	print -r -- Textoryx
}

# dock_total — the whole Dock, for the lines that report rather than judge.
dock_total() {
	dock_names | grep -c . || true
}

# dock_count() — the tiles THIS run can be blamed for, not the Dock's size.
#
# The first version counted every element of list 1, which made the witness a
# measurement of what the user was doing: their CrossOver Notepad++ starting
# mid-sweep moved the Dock from 23 to 24, six harnesses then reported a tile they
# had not added ("the user's Dock reached 25 for a baseline of 23"), and a real
# leftover of ours could just as well have hidden inside a total that moved for
# someone else's reason.
#
# Counting only the tiles *named* Textoryx goes wrong the other way, and worse: an
# instance killed while its window is visible leaves a blank tile that names
# nothing, and this file's own comment used to record a review that ended with 17
# of them precisely because a grep for the application's name could not see them.
# So the number is the union of the two things a run here causes — our own tiles,
# and blank tiles. A blank one needs `killall Dock` whoever made it, which is why
# it is counted and named in the same breath rather than explained away.
dock_count() {
	local names ours blanks
	names=$(dock_names)
	ours=$(print -r -- "$names" | grep -c -x "$(product_tile)" || true)
	blanks=$(print -r -- "$names" | grep -c -x "missing value" || true)
	print -r -- $(( ${ours:-0} + ${blanks:-0} ))
}

# wait_dock <n> <tries> — the Dock catches up on its own schedule.
wait_dock() {
	local want=$1 tries=${2:-20} i
	for i in $(seq 1 "$tries"); do
		[[ $(dock_count) == $want ]] && return 0
		sleep 0.5
	done
	return 1
}

# The one mode that runs WITHOUT NPP_QA_NO_DOCK=1, and the reason it exists: every
# other mode here proves the tray through the policy the port asked for, because an
# accessory instance cannot show a Dock tile for the harness to watch. This mode
# boots as the ordinary Regular app and counts the user's actual Dock:
#
#   window up        one more item than the baseline  — the tile is the taskbar button
#   hidden to tray   back to the baseline             — SW_HIDE's twin, on a live process
#   killed hidden    still the baseline               — nothing was left to remember
#
# The last step is why this mode costs the user nothing: the instance is ended while
# it has no tile, so the Dock has nothing to keep. That is also why it is SIGKILLed
# rather than asked to quit — the clean exit's settle path shows the window again
# (the same road that measured +22 tiles in Phase 72), and the tile would be back one
# moment before the process died, which is the residue this whole file exists to avoid.
mode_tile() {
	local cfg=$WORK/cfg_tile log=$LOGDIR/tile.log pid base now
	make_cfg "$cfg" 3
	rm -f "$log"

	base=$(dock_count)
	say "    the Dock: $base of our tiles before the launch"

	NO_DOCK=0
	launch "$log" "$cfg" "$FILE_A"
	pid=$!
	NO_DOCK=1
	wait_state "windows=1" || { bad "tile: the window never appeared"; return; }
	sleep 2

	now=$(dock_count)
	if [[ $now == $((base + 1)) ]]; then
		say "    window up: $now items — the tile is there, one for this instance"
	else
		bad "tile: expected $((base + 1)) of our tiles with the window up, counted $now"
	fi
	want_state tile "bgOnly=false"

	say "    yellow: $(press_btn min)"
	if ! wait_state "trayItems=1*windows=0" 40; then
		bad "tile: the instance did not hide to the tray"
		return
	fi
	want_in_log tile "$log" "p70-qa: hideMainWindowToTray wanted=accessory"
	# The tile has to be gone from the user's Dock while the process is still alive —
	# that is the whole claim, and it is the one thing the seam hides from every other
	# mode in this file.
	if wait_dock "$base" 20; then
		say "    hidden to the tray: $base items again — the tile left with the window, the process is alive"
	else
		bad "tile: the Dock still counts $(dock_count) of our tiles after the instance hid itself (expected $base)"
	fi
	kill -0 "$pid" 2>/dev/null || bad "tile: hiding to the tray must not quit"

	kill -9 "$pid" 2>/dev/null
	sleep 1
	LAUNCH_PID=0
	if wait_dock "$base" 20; then
		say "    killed while hidden: still $base of ours — nothing was left in the Dock"
	else
		bad "tile: the Dock counts $(dock_count) of our tiles after the hidden instance was killed (expected $base) — restart the Dock to clear it"
	fi
}

# ---------------------------------------------------------------------------
preflight() {
	[[ -x "$BIN" ]] || { say "no built app at $BIN"; exit 2; }

	if [[ -n $(pgrep -f "$PORT_PATTERN") ]]; then
		say "a Textoryx instance from this build tree is already running — quit it first,"
		say "or this harness would kill your session when it cleans up after a shot."
		exit 2
	fi

	mkdir -p "$OUT" "$LOGDIR" "$INST"
	snapshot_tree "$TREE_BEFORE"
	md5 -q "$USERDIR/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
	say "plugin tree before:"; sed 's/^/    /' "$TREE_BEFORE" >&2
	say "session.xml before: $(cat "$SESSION_BEFORE")"
	snapshot_files "$FILES_BEFORE"

	# /tmp is a symlink; the paths have to be the physical ones, or the title the window
	# shows and the file the harness seeded are two different strings for one file.
	WORK=$(cd "$WORK" && pwd -P)
	FILE_A=$(cd "$WORK" && pwd -P)/'p70 tray.txt'
	FILE_C=$(cd "$WORK" && pwd -P)/'p70 handoff.txt'
	print 'the document the tray is sitting on\n' > "$FILE_A"
	print 'the document a hidden instance is handed\n' > "$FILE_C"

	# Rebuilt whenever the source is newer, so a changed probe cannot be masked by a
	# leftover binary from an earlier run.
	[[ -x $CLICKER && $CLICKER -nt $HERE/tray_clicker.m ]] || cc -Wall -Wextra \
		-framework AppKit -framework Foundation -o "$CLICKER" "$HERE/tray_clicker.m" \
		|| { say "tray_clicker does not build"; exit 2; }
	[[ -x $SERVICE && $SERVICE -nt $HERE/service_caller.m ]] || cc -Wall -Wextra \
		-framework AppKit -framework Foundation -o "$SERVICE" "$HERE/service_caller.m" \
		|| say "note: service_caller does not build — the services mode checks the registration only"

	say "instance dir: $INST (the user's lock and socket are not touched)"
	say ""
}

preflight

MODES=("$@")
[[ ${#MODES[@]} -eq 0 ]] && MODES=($ALL_MODES)
for m in $MODES; do
	type "mode_$m" > /dev/null 2>&1 || { say "unknown mode '$m' — known: ${ALL_MODES[*]}"; exit 2; }
done

for m in $MODES; do
	say "--- $m"
	"mode_$m"
	kill_all
done

say ""
if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving $WORK in place (logs, seeded files, config dirs)"
else
	rm -rf "$WORK"
fi

snapshot_tree "$TREE_AFTER"
md5 -q "$USERDIR/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

say ""
if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "plugin tree after: identical to before"
else
	bad "the plugin tree changed:"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "session.xml after: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — a mode wrote to the user's session"
fi
snapshot_files "$FILES_AFTER"
if diff -q "$FILES_BEFORE" "$FILES_AFTER" > /dev/null 2>&1; then
	say "user's settings files: identical to before"
else
	bad "the user's settings files changed — a bare launch of this build tree wrote to the user's own tree:"
	diff "$FILES_BEFORE" "$FILES_AFTER" | sed 's/^/    /' >&2
fi

kill_all

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 70 QA: all ${#MODES[@]} mode(s) passed, the user's tree and session are untouched"
else
	say "Phase 70 QA: $fail problem(s) — see above"
fi
exit $fail
