#!/bin/zsh
# Phase-93 QA harness — File ▸ Open opens the Open panel, and nothing dies on the
# way.
#
# The user's report of 2026-12-13 18:37, with a screenshot of the debugger paused
# in -[NppCommandDispatcher fileOpen]: "The app just hard crashed when I click on
# "File" --> Clicked "Open". So please fix this. I'm worred other menu items in
# the app bar will break."
#
# The Open panel was innocent. It was measured first, on its own, from the same
# build — it opens and closes. What killed the process was the popup that had
# carried the row:
#
#   1. -[NppMenuPopupController _trackMenu:…] ends. Its teardown is right: order
#      out every level, then `_levels removeAllObjects`, because the menu is over.
#   2. It then sends the chosen row's action — deliberately after the teardown, so
#      a dialog the command opens is not buried by the parent's restore (Phase 89).
#   3. -[NppCommandDispatcher fileOpen] enters -[NSOpenPanel runModal].
#   4. That modal loop services the display the ordered-out popup still carries:
#      -[NppMenuPopupHostView drawRect:] → -drawLevel:0 → `_levels[0]` on an empty
#      array → -[__NSArrayM objectAtIndexedSubscript:] raises NSRangeException →
#      uncaught through AppKit's draw pass → the process dies. Measured on a build
#      without the guard: gone within a second of the click, launcher status 133, and
#      no crash report written — a run that dies this way leaves nothing to analyse,
#      which is why this phase is a gate rather than an essay.
#
# `orderOut:` does not clear a display flag a window already has, and the level's
# host view keeps its `levelIndex`, so AppKit can ask a dead level to paint again
# at any later moment it wants that window recomposed. The fix is the painter's
# answer to "draw level 0 of a menu that no longer exists": there is nothing to
# draw, so draw nothing (NppMenuPopupController.mm, -drawLevel:). The panel needed
# no change at all.
#
# Why the report named fileOpen: the throw happens while the panel's modal loop is
# on the stack, below it in the frames and above everything else. The panel is
# where the debugger stopped, and the crash report — had there been one — would
# have said the same. There was no crash report: the process was paused in lldb,
# and a paused process has not died. That absence is why this phase's deliverable
# is a gate rather than an essay: the road is now driven, on every run, by a seam
# that reaches the same state the user reached.
#
# Why the user's other worry is answered by a row of the table and not by a
# sentence: every owner-drawn popup in this app shares this one paint path — the
# thirteen menu-bar titles, the toolbar's two menus, the tab-strip and tray popups
# — so every row of every menu shared the defect. `rows` puts four through it:
# Settings ▸ Preferences, Search ▸ Find and ? ▸ About, which end in a window, and
# File ▸ Open, which ends in the modal panel and is therefore listed LAST — its
# action never hands the main thread back, so a modal row placed earlier would
# silently stop the rows after it, and a gate that reports one row and calls it
# four tells you nothing.
#
# Three things about the harness itself, learned the hard way on 2026-12-13 and
# recorded here because they are the sort of thing that makes a gate lie:
#
#   * a seam must not talk to AppKit from a detached thread. The first version of
#     NPP_QA_PHASE93 asked the shared NSOpenPanel for a favour from a second
#     thread; the throw reached the port's crash handler and the owner saw three
#     boxes — "Unknown Exception" ("An exception that we did not yet found its
#     name is just caught", the handler's own catch(...) wording), "Recovery
#     initiating" and "Recovery success". Those boxes are the product's real crash
#     recovery (NppCrashRecovery.mm, Phase 71), and the crash was the harness's.
#     The observer thread here therefore asks the WindowServer (CoreGraphics), not
#     AppKit, and says so where it does it.
#   * a main-queue block does not run while -runModal owns the thread, and a
#     synthetic key event with no window number does not reach a panel's modal
#     loop. Both were tried as ways of dismissing the panel; the first left it
#     sitting on screen (the owner's 19:29 screenshot) and the second did nothing.
#     So the panel is left open on purpose and the harness ends the instance once
#     it has read the markers.
#   * the WindowServer keeps an ordered-out window in its on-screen list. Counting
#     "every window of this pid" says "a panel appeared" the moment a menu opens —
#     the popup's own layer-101 window is enough. The probe counts layer 0 and 8
#     only: the frame, and the panel.
#
# The steps:
#
#   click    the user's road WALKED AS THE USER WALKED IT — the pointer on the row.
#            This is the only route that reproduces the defect, and that is a
#            finding rather than an accident: the pointer sitting on the popup makes
#            the tracking loop queue a repaint of the level, and the teardown then
#            empties the level out from under that queued repaint. The keyboard road
#            below closes the popup without queueing one, so it passes even with the
#            painter's guard removed — measured both ways on 2026-12-13, and the
#            pre-fix run is in README.md. A harness that had stopped at the keyboard
#            road would have called the bug fixed while it was still there.
#            Real pointer events mean the shell running this harness must be trusted
#            for Accessibility; if it is not, the step says so and fails, rather than
#            reporting a pass it did not measure.
#
#   open     the same road by keyboard, and the row it chose: the span evidence that
#            neither the action nor the Open panel is the defect
#
#   spans    the two spans that never failed — the panel alone, and the row's
#            action with no popup in front of it — plus the four rows through the
#            popup. A defect that reproduces only on the full road is only worth
#            knowing if the spans are measured beside it
#
#   suite    the three suites, totals pinned. Phase 93 changes one painter's
#            entry, so a total that moved would mean it changed something else
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# -nosession, NPP_QA_NO_DOCK=1, and it starts from /private/tmp — the port reads
# its own startup directory while it loads (Parameters.cpp:374-378) and macOS
# guards that read inside Desktop, Documents and Downloads, so a harness launching
# from this checkout asks the user a question on every run (see LAUNCH_CWD). The
# suite is the exception and its reason is in step_suite. The user's settings tree,
# session.xml and Dock are witnessed before and after, and a run that moves any of
# them is a failing run even if every row compared. Nothing here sends anything to
# the network, and nothing here touches the CrossOver reference: the only processes
# any step kills are ones whose executable path is this build tree's own.
#
# Usage:  ./run.sh              all three steps, in the order above (~4 min)
#         ./run.sh click        only the pointer repro
#         ./run.sh --list       the step names
# Env:    KEEP=1   leave /tmp/p93-qa in place (the sandboxes and the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase93"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p93-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p93-tree-before.txt
TREE_AFTER=/tmp/p93-tree-after.txt
SESSION_BEFORE=/tmp/p93-session-before.md5
SESSION_AFTER=/tmp/p93-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# Where every seam launch starts from, and the reason it is not the repository:
# the port's startup-directory read is guarded by macOS inside ~/Desktop, and this
# checkout lives there. See qa/phase92's LAUNCH_CWD for the backtrace.
LAUNCH_CWD=/private/tmp

ALL_STEPS=(click open spans suite)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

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

count_instances() { pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' '; }

# no_instances <what> — hard constraint: leave no instance of this build tree.
# The `open` and `rows` runs leave an Open panel on screen by design, so ending
# them is always a kill, never a SIGTERM-and-hope: the panel's modal loop owns the
# main thread and applicationShouldTerminate: never gets a turn.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# park_pointer — warp the hardware pointer to the desktop, outside this app's window.
# See qa/phase95's README: the pointer is shared, and a gate that warps it and walks
# away leaves the next gate measuring wherever it was left.
park_pointer() { python3 "$PORT/qa/phase54/wclick.py" park > /dev/null 2>&1; }

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# launch <name> <extra env assignments...> — one sandboxed instance, its log at
# $WORK/<name>.log. Sets RUN_LOG and RUN_PID. Starts from LAUNCH_CWD; `exec` keeps
# $! the app's own pid rather than a subshell's.
launch() {
	local name=$1; shift
	# The pointer is a shared resource and this phase's `click` step warps it with a
	# real click. Park on the way in and on the way out (end_instance) so no run —
	# here or in another gate — measures wherever the last one left it. qa/phase95's
	# README keeps the measurement that made this a rule.
	park_pointer
	RUN_LOG=$WORK/$name.log
	local cfg=$WORK/cfg-$name inst=$WORK/inst-$name
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$RUN_LOG"
	( cd "$LAUNCH_CWD" && exec env PWD="$LAUNCH_CWD" NPP_QA_NO_DOCK=1 \
		NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" "$@" \
		"$BIN" "-settingsDir=$cfg" -nosession ) < /dev/null > "$RUN_LOG" 2>&1 &
	RUN_PID=$!
}

# proc_alive <pid> — is the process still running? A process that has died but has
# not been reaped yet is a zombie, and a zombie still answers `kill -0`. Here that
# distinction is the measurement — "the process DIED" is a different finding from
# "the seam hung" — so a zombie counts as dead. Measured the hard way on 2026-12-13:
# a guard-less run reported "no alive marker" for 30 s after the app had aborted.
proc_alive() {
	local st
	st=$(ps -o state= -p "$1" 2>/dev/null | tr -d '[:space:]')
	[[ -n $st && $st != Z* ]]
}

# wait_for <pattern> <secs> <what> — poll the running instance's log. A process
# that dies is reported as dead rather than as a slow boot, because for this phase
# the difference IS the measurement.
wait_for() {
	local pat=$1 secs=$2 what=$3 i
	for i in $(seq 1 "$secs"); do
		grep -q "$pat" "$RUN_LOG" 2>/dev/null && return 0
		proc_alive "$RUN_PID" || return 2
		sleep 1
	done
	return 1
}

end_instance() {
	local what=$1
	kill -9 "$RUN_PID" 2>/dev/null
	wait "$RUN_PID" 2>/dev/null
	sleep 1
	no_instances "$what"
	park_pointer
}

# compare <section> <rows-file> <sentence> — the expected table's section against
# the rows the run wrote, field by field, in order.
compare() {
	local section=$1 rows=$2 sentence=$3
	python3 - "$EXPECTED" "$rows" "$section" "$sentence" <<'PY'
import io, sys

def pairs(line):
    out = []
    for tok in line.split():
        k, sep, v = tok.partition("=")
        if sep:
            out.append((k, v))
    return out

want, in_want = [], False
for l in io.open(sys.argv[1], encoding="utf-8"):
    t = l.strip()
    if t.startswith("#section"):
        in_want = t.split(None, 1)[1].strip() == sys.argv[3]
        continue
    if in_want and t and not t.startswith("#"):
        want.append(pairs(t))

got = [pairs(l) for l in io.open(sys.argv[2], encoding="utf-8") if l.strip()]

bad = 0
if len(want) != len(got):
    print("FAIL: the %s run wrote %d row(s), the expected table has %d"
          % (sys.argv[3], len(got), len(want)))
    for i, g in enumerate(got):
        print("      got  %d: %s" % (i + 1, " ".join("%s=%s" % kv for kv in g)))
    bad += 1

for i in range(min(len(want), len(got))):
    w, g = want[i], got[i]
    if [k for k, _ in w] != [k for k, _ in g]:
        print("FAIL: row %d: expected the keys %s, the run wrote %s"
              % (i + 1, [k for k, _ in w], [k for k, _ in g]))
        bad += 1
        continue
    for (kw, vw), (kg, vg) in zip(w, g):
        if vw != vg:
            print("FAIL: row %d: %s: expected %s, got %s" % (i + 1, kw, vw, vg))
            bad += 1

if bad == 0:
    print("all %d rows: %s" % (len(want), sys.argv[4]))
sys.exit(bad)
PY
	[[ $? == 0 ]] || bad "$3: the report does not match expected.txt (see above)"
}

# popup_frame — the owner-drawn popup's on-screen frame, read from the window
# server: the layer-101 window on screen. Layer 101 is the port's own popup level
# (the frame is layer 0, the Open panel layer 8) and the level windows are the
# only windows this app draws there. Prints "x y w h", or nothing when no popup is
# up. CoreGraphics only: the same reason the seam's observer gives — a second
# process reading the window server must not have to ask AppKit for anything.
popup_frame() {
	python3 "$PORT/qa/phase93/popup_frame.py"
}

# rows_from <log> — the seam's claim lines, in the order the log holds them.
rows_from() {
	grep -o "p93: .*" "$1" | sed 's/^p93: //' | grep -v "^reported$"
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_click() {
	say "--- click: the pointer on the row, the way the report drove it"
	launch click NPP_QA_PHASE93=click
	if ! wait_for "p93: begin" 30 "the seam's begin marker"; then
		bad "click: the seam never began"
		end_instance "click"
		return
	fi
	sleep 2                       # let the popup paint once, so it has a frame
	local frame
	frame=$(popup_frame)
	if [[ -z $frame ]]; then
		bad "click: no popup window to click — the menu did not open, or this shell is"
		bad "click:   not trusted for Accessibility, which real pointer events need"
		say "    (step_open measures the same teardown by keyboard; it cannot reproduce"
		say "     the defect, which is why this step is the one that holds the claim)"
		end_instance "click"
		return
	fi
	# The row's own geometry, from the port: kPadV 2 + kRowH 17 for the row above,
	# then half of this row's 17. Row 1 is "Open..." — row 0 is "New".
	local cx cy
	cx=$(python3 -c "f='$frame'.split(); print(float(f[0]) + float(f[2]) / 2)")
	cy=$(python3 -c "f='$frame'.split(); print(float(f[1]) + 2 + 17 + 8.5)")
	say "    popup at $frame — clicking 'Open...' at $cx,$cy"
	python3 "$PORT/qa/phase54/wclick.py" click $cx $cy > /dev/null 2>&1

	# 20 s: the markers arrive about a second after the click and four seconds
	# apart, so this is slack, not a wait. It is short on purpose — when the defect
	# IS present the app is sitting in the port's crash recovery, whose boxes stay on
	# the owner's screen until this step ends the instance.
	if ! wait_for "click-app-still-alive=1" 20 "the alive marker"; then
		local rc=$?
		say "    the last lines it said:"
		tail -4 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		cp "$RUN_LOG" "$OUT/click-died.log" 2>/dev/null
		if [[ $rc == 2 ]]; then
			bad "click: the process DIED on File -> Open — the defect this phase fixes"
		else
			bad "click: the app never came back from the click — the defect this phase"
			bad "click:   fixes, most likely: the exception reaches the port's crash"
			bad "click:   handler, which shows the recovery boxes on the main thread and"
			bad "click:   waits there (the three boxes the report describes). Ending it."
		fi
		end_instance "click"
		return
	fi
	end_instance "click"

	rows_from "$RUN_LOG" > "$WORK/click-rows.txt"
	compare click "$WORK/click-rows.txt" \
		"the pointer on the row, the teardown, and the panel's modal loop leave the app alive"
}

step_open() {
	say "--- open: File, then Open, the way the user did it"
	launch open NPP_QA_PHASE93=menu
	# The second marker is printed four seconds after the first, by the observer
	# thread, from inside the panel's modal loop. Reaching it is the whole point.
	# The wait is slack, kept short on purpose: on a build that still has the defect
	# the app is sitting in the port's recovery boxes, which stay on the owner's
	# screen until this step ends the instance.
	if ! wait_for "menu-app-still-alive=1" 30 "the alive marker"; then
		local rc=$?
		if [[ $rc == 2 ]]; then
			bad "open: the process DIED on the road File -> Open — the defect this phase fixes"
			say "    the last lines it said:"
			tail -6 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
			cp "$RUN_LOG" "$OUT/open-died.log" 2>/dev/null
			end_instance "open"
			return
		fi
		bad "open: no alive marker within 60 s — the seam never reached the popup"
		tail -6 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		end_instance "open"
		return
	fi
	end_instance "open"

	rows_from "$RUN_LOG" > "$WORK/open-rows.txt"
	compare open "$WORK/open-rows.txt" \
		"the popup's teardown, the row's action and the panel's modal loop leave the app alive"
}

step_spans() {
	say "--- spans: the two that never failed, and four rows through the popup"

	# The panel alone, presented non-modally so the seam can finish and say so.
	launch panel NPP_QA_PHASE93=panel
	if ! wait_for "p93: reported" 40 "the panel seam"; then
		local rc=$?
		if [[ $rc == 2 ]]; then
			bad "spans: the panel span DIED — then the Open panel itself is broken, not only the popup"
		else
			bad "spans: the panel seam never reported"
		fi
		tail -6 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		end_instance "spans-panel"
	else
		end_instance "spans-panel"
		rows_from "$RUN_LOG" > "$WORK/panel-rows.txt"
		compare panel "$WORK/panel-rows.txt" "the Open panel opens and closes on its own"
	fi

	# The row's action with no popup in front of it: the toolbar's and the key
	# equivalent's span, which is why those paths never showed the defect.
	launch command NPP_QA_PHASE93=command
	if ! wait_for "p93: reported" 40 "the command seam"; then
		local rc=$?
		if [[ $rc == 2 ]]; then
			bad "spans: the action span DIED — the defect is below the popup too"
		else
			bad "spans: the command seam never reported"
		fi
		tail -6 "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		end_instance "spans-command"
	else
		end_instance "spans-command"
		rows_from "$RUN_LOG" > "$WORK/command-rows.txt"
		compare command "$WORK/command-rows.txt" "the row's action works with no popup behind it"
	fi

	# Four rows, four menus, one shared paint path.
	launch rows NPP_QA_PHASE93=rows
	# The LAST marker, not the first: the File row's own line is said before its
	# action runs, and the two that follow it are the observer's, four seconds apart
	# — a step that ended the instance at `row=File` would kill the run before the
	# claim it is making could be printed, and then compare the rows it happened to
	# catch. That is how a gate reports four rows and checks three.
	if ! wait_for "modal-app-still-alive=1" 40 "the four rows"; then
		local rc=$?
		if [[ $rc == 2 ]]; then
			bad "spans: a row DIED — another menu item is broken, which is the thing the report worried about"
			cp "$RUN_LOG" "$OUT/rows-died.log" 2>/dev/null
		else
			bad "spans: the four rows did not all report within 40 s"
		fi
		say "    the rows it got to:"
		grep -o "p93: row=.*\|p93: modal-.*" "$RUN_LOG" 2>/dev/null | sed 's/^/        /' >&2
		end_instance "spans-rows"
		return
	fi
	end_instance "spans-rows"

	# The rows only, in the order the seam walks them; the begin line is the
	# section's first row and comes from the same log.
	{ grep -o "p93: begin mode=rows.*" "$RUN_LOG" | sed 's/^p93: //'
	  grep -o "p93: row=.*" "$RUN_LOG" | sed 's/^p93: //'
	  grep -o "p93: modal-panel-was-up.*" "$RUN_LOG" | sed 's/^p93: //'
	  grep -o "p93: modal-app-still-alive.*" "$RUN_LOG" | sed 's/^p93: //'
	} > "$WORK/rows-rows.txt"
	compare rows "$WORK/rows-rows.txt" \
		"every row of the bar survives the popup's teardown, panel-backed ones included"
}

step_suite() {
	say "--- suite: the three suites, unchanged totals"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	# The cwd is part of the suite's contract: NppSelfTest.cpp opens
	# Resources/localization/english.xml through a path relative to the cwd and
	# SKIPS its four english.xml checks when that open fails, so the same suite
	# answers 195 from any other directory and still prints "ALL checks passed".
	# PWD matches, so the port's startup-directory read answers from it rather than
	# opening the directory (qa/phase92).
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$inst" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i ok=0
	for i in $(seq 1 400); do
		proc_alive "$pid" || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	kill -TERM "$pid" 2>/dev/null
	sleep 2
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	if [[ $ok != 1 ]]; then
		bad "suite: the suite never finished — the process was gone before the third summary"
		cp "$log" "$OUT/suite-died.log" 2>/dev/null
		say "    kept suite-died.log; its last lines:"
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
	fi

	local line got
	for line in "NppCore self-test" "NppBuffer self-test" "NppEditorView self-test"; do
		got=$(grep "$line:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "suite: no '$line:' line in $log"; continue; }
		[[ $got == *"ALL"* ]] || bad "suite: $got"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "suite: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }

	# Pinned. Phase 93 adds one guard at the entry of one painter; it adds no check
	# and removes none, so a total that moved would mean it changed behaviour the
	# suites measure while it was at it.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 93 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------

[[ -x "$BIN" ]] || { say "no built app at $BIN — build Debug first (docs/BUILD.md)"; exit 2; }
[[ -f "$EXPECTED" ]] || { say "no expected table at $EXPECTED"; exit 2; }

STEPS=("$@")
if [[ ${STEPS[1]} == --list ]]; then
	print ${ALL_STEPS[*]}
	exit 0
fi
[[ ${#STEPS[@]} == 0 ]] && STEPS=($ALL_STEPS)
for s in $STEPS; do
	[[ ${ALL_STEPS[(r)$s]} == $s ]] || { say "unknown step '$s' — known: ${ALL_STEPS[*]}"; exit 2; }
done

if [[ -n $(pgrep -f "$PORT_PATTERN") ]]; then
	say "a Textoryx instance from this build tree is already running — quit it first,"
	say "or this harness would kill your session when it cleans up after a step."
	exit 2
fi

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"

mkdir -p "$OUT"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)"
say "user's session.xml: $(cat "$SESSION_BEFORE")"

for s in $STEPS; do
	case $s in
		click)  step_click ;;
		open)   step_open ;;
		spans)  step_spans ;;
		suite)  step_suite ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · user's config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
done

# ---------------------------------------------------------------------------
# the invariants
# ---------------------------------------------------------------------------
say ""
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "user's settings tree: identical to before"
else
	bad "the user's settings tree changed — this harness only ever launches with its own"
	say "    -settingsDir, so nothing here should be able to write to it:"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | head -20 | sed 's/^/        /' >&2
fi

if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($SESSION_BEFORE -> $SESSION_AFTER)"
fi

DOCK_AFTER=$(dock_count)
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the user's Dock changed ($DOCK_BEFORE -> $DOCK_AFTER)"
fi

no_instances "the run"

say ""
if [[ $fail == 0 ]]; then
	say "Phase 93 QA: all ${#STEPS[@]} step(s) green — File, Open, and the app is still"
	say "there: the popup's teardown no longer leaves a queued repaint with nothing to draw."
	exit 0
fi
say "Phase 93 QA: $fail failure(s) across ${#STEPS[@]} step(s)."
exit 1
