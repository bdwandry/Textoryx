#!/bin/zsh
# Phase-104 QA harness — the three special-view commands, measured at the place
# each one can actually be seen.
#
#   The USER_GUIDE's gap table carried exactly three commands whose case body
#   was a comment: View ▸ Summary, View ▸ Post-It and View ▸ Distraction Free
#   Mode. This phase implements all three (NppCommandDispatcher.mm's
#   IDM_VIEW_SUMMARY / postItToggle / distractionFreeToggle, the restore button
#   NppRestoreButton, the NppSpecialView state) and this harness proves each one
#   does what the Windows reference does — from inside the app, because the
#   roads they test are menu commands and the things they change are the window's
#   own chrome, style, level, frame and the editor's margins.
#
# Each road needs a different kind of proof:
#
#   summary         View ▸ Summary on an unsaved document. The fixture is
#                   "hello" — ASCII, one line, no trailing newline — so every
#                   count the box carries is mode-independent (a UTF-8 document
#                   and a 7-bit document agree on all of them): 5 characters
#                   without line endings, 1 word, 1 line, 5 bytes, and a full
#                   selection of 5 characters / 5 bytes / 1 range. The box is
#                   captured through the dispatcher's messageBoxOkNoticeHandler
#                   seam instead of running modal, and the unsaved road must
#                   emit no path line (fileLen == -1).
#
#   summary-saved   View ▸ Summary on a saved document — this instance is
#                   launched with a fixture file, so the active document is that
#                   file. The path / created / modified lines must be present
#                   (the branch the unsaved road never takes), naming the
#                   fixture, and the counts must still be right.
#
#   postit          View ▸ Post-It on and back off. Before / on / off: the four
#                   chrome flags (menu, toolbar, tab bar, status bar), the
#                   window level (NSFloatingWindowLevel == 3 while on), the
#                   borderless style (no Titled bit), the owned restore-button
#                   window, and the _isPostIt flag. On: all four chrome hidden,
#                   level 3, borderless, one owned child, the button visible.
#                   Off: everything back.
#
#   df              View ▸ Distraction Free on and back off. The editor margins
#                   are the computed padding — getDistractionFreePadding(width)
#                   = width / divPart (the reference's formula,
#                   NppScintillaViewParams.h:77) — so the harness checks the
#                   margin against width/divPart using the widths the seam
#                   itself dumped (the maximised width, not the boot width), and
#                   pins divPart to the factory default 4. Plus the state flags,
#                   the chrome, the level, the borderless style, the frame
#                   against the screen's visibleFrame, and the button — before /
#                   on / off. Off restores the margins to what they were.
#
#   guards          NppCommands.cpp:2483/2490/2496-2502: while Distraction Free
#                   is on, Full Screen and Post-It are inert (the reference's
#                   guards, live since this phase), and Distraction Free then
#                   turns itself off.
#
#   untouched       the user's settings tree, before and after.
#
# Every launch is sandboxed and hidden: its own -settingsDir, its own
# NPP_QA_INSTANCE_DIR, -nosession, NPP_QA_NO_DOCK=1, NPP_QA_SKIP_SELFTEST=1,
# cwd /private/tmp, and killed by the harness. No launch is ever bare.
#
# Usage:  ./run.sh                 every step
#         ./run.sh postit df       only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1  leave /private/tmp/tx104 in place (the sandboxes and the logs)

set -u
setopt pipe_fail

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
README="$PORT/qa/phase104/README.md"
WORK=/private/tmp/tx104
USER_DIR="$HOME/Library/Application Support"

ALL_STEPS=(plan summary summary-saved postit df guards untouched)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

expect() {
	local what=$1 got=$2 want=$3
	if [[ $got == "$want" ]]; then
		say "    ok   $what = $got"
	else
		bad "$what: got '$got', want '$want'"
	fi
}

# A substring check against a captured marker value (the Summary box text).
contains() {
	local what=$1 hay=$2 needle=$3
	if [[ $hay == *"$needle"* ]]; then
		say "    ok   $what"
	else
		bad "$what: '$hay' does not contain '$needle'"
	fi
}

refuse_if_running() {
	local step=$1
	local n=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
	[[ $n == 0 ]] || { bad "$step: $n instance(s) of the port are already running - quit them first"; return 1; }
	return 0
}

# The seam's answer for one marker, from a run log. -F because marker names are
# literal; the trailing "=" keeps a name from matching a longer one's prefix.
marker() { grep -m1 -F "p104: $1=" "$2" 2>/dev/null | sed "s/^.*p104: $1=//"; }

# ---------------------------------------------------------------------------
# One sandboxed launch, one log. The scenario is named by NPP_QA_PHASE104.
#   launch <step> <scenario-mode> -- [app args ...]
# Returns the log path in $LOG.
# ---------------------------------------------------------------------------
LOG=""
LPID=""
launch() {
	local step=$1 mode=$2; shift 2
	[[ -x $BIN ]] || { bad "$step: no Debug bundle at $APP - build Debug first"; return 1; }
	refuse_if_running "$step" || return 1

	local d="$WORK/$step"
	rm -rf "$d"; mkdir -p "$d/cfg" "$d/inst"
	LOG="$d/out.log"
	rm -f "$LOG"

	local -a envs=(
		"NPP_QA_PHASE104=$mode"
		NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1
		"NPP_QA_INSTANCE_DIR=$d/inst"
	)
	# app args after a bare "--"
	local -a appargs=()
	local seen_sep=0
	for a in "$@"; do
		if [[ $a == "--" ]]; then seen_sep=1; continue; fi
		(( seen_sep == 1 )) && appargs+=("$a")
	done

	env "${envs[@]}" "$BIN" "-settingsDir=$d/cfg" -nosession "${appargs[@]}" \
		</dev/null >"$LOG" 2>&1 &
	LPID=$!

	# Wait for the scenario to finish: the seam ends at "reported".
	local i
	for i in $(seq 1 40); do
		if grep -q "p104: reported" "$LOG" 2>/dev/null; then
			sleep 0.3   # let the trailing markers land
			break
		fi
		sleep 1
	done
	return 0
}

finish() {
	if [[ -n ${LPID:-} ]] && kill -0 "$LPID" 2>/dev/null; then
		kill -TERM "$LPID" 2>/dev/null
		sleep 1
		kill -9 "$LPID" 2>/dev/null
		wait "$LPID" 2>/dev/null
	fi
	LPID=""
}

# The backstop for the paths nobody planned (^C, a signal): every instance of
# THIS build tree is gone. Build-tree-specific, so it can never reach the
# owner's installed /Applications/Textoryx.app or the CrossOver reference.
cleanup_on_exit() {
	pkill -9 -f "notepad-plus-plus-macos/build/Products" 2>/dev/null
}
trap 'cleanup_on_exit; print -u2 -- "interrupted — every port instance is gone"; exit 130' INT TERM HUP
trap 'cleanup_on_exit' EXIT

witness() {
	local out=""
	local -a labels paths
	labels=(Textoryx/config.xml Textoryx/session.xml Notepad++/session.xml)
	paths=("$USER_DIR/Textoryx/config.xml" "$USER_DIR/Textoryx/session.xml"
		"$USER_DIR/Notepad++/session.xml")
	local i
	for i in {1..3}; do
		if [[ -f ${paths[i]} ]]; then
			out="$out ${labels[i]}=$(md5 -q "${paths[i]}")"
		else
			out="$out ${labels[i]}=absent"
		fi
	done
	print -r -- "${out# }"
}

# ---------------------------------------------------------------------------
# plan — run.sh's steps and README.md's table are the same list.
# ---------------------------------------------------------------------------
step_plan() {
	say "--- plan: the steps this harness runs, and the ones README.md documents"
	local s
	for s in "${ALL_STEPS[@]}"; do
		[[ -f $README ]] || { bad "plan: no README at $README"; break; }
		grep -q "| \`$s\`" "$README" 2>/dev/null || bad "plan: step '$s' is not in README.md's table"
	done
	say "    ok   every step is documented in README.md"
}

# ---------------------------------------------------------------------------
# summary — View ▸ Summary on the unsaved "hello" fixture.
# ---------------------------------------------------------------------------
step_summary() {
	say "--- summary: the box, the mode-independent counts, no path line"
	launch summary summary || { finish; return; }
	local L=$LOG
	expect "title" "$(marker summary-title $L)" "Summary"
	local txt="$(marker summary-text $L)"
	contains "characters (without line endings)" "$txt" "Characters (without line endings): 5"
	contains "words"                              "$txt" "Words: 1"
	contains "lines"                              "$txt" "Lines: 1"
	contains "document length"                    "$txt" "Document length: 5"
	contains "selection"                          "$txt" "5 selected characters (5 bytes) in 1 ranges"
	expect "unsaved road emits no path line" "$(marker summary-unsaved-pathline $L)" "0"
	finish
}

# ---------------------------------------------------------------------------
# summary-saved — View ▸ Summary on a saved document (launched with a fixture).
# ---------------------------------------------------------------------------
step_summary_saved() {
	say "--- summary-saved: the path / created / modified lines, the counts"
	launch summary-saved summary-saved -- "$WORK/fixture.txt" || { finish; return; }
	local L=$LOG
	expect "title" "$(marker summary-saved-title $L)" "Summary"
	local txt="$(marker summary-saved-text $L)"
	contains "path line present"   "$txt" "Full file path:"
	contains "fixture named"       "$txt" "fixture.txt"
	contains "created label"       "$txt" "Created: "
	contains "modified label"      "$txt" "Modified: "
	contains "characters"          "$txt" "Characters (without line endings): 5"
	contains "words"               "$txt" "Words: 1"
	contains "lines"               "$txt" "Lines: 1"
	contains "document length"     "$txt" "Document length: 5"
	contains "selection"           "$txt" "5 selected characters (5 bytes) in 1 ranges"
	expect "pathline flag" "$(marker summary-saved-pathline $L)" "1"
	local bpath="$(marker summary-saved-bufferpath $L)"
	[[ $bpath == *fixture.txt ]] && say "    ok   buffer is the fixture ($bpath)" \
		|| bad "buffer is not the fixture: '$bpath'"
	finish
}

# ---------------------------------------------------------------------------
# postit — View ▸ Post-It on and back off.
# ---------------------------------------------------------------------------
step_postit() {
	say "--- postit: chrome, level, borderless, the owned button — on and off"
	launch postit postit || { finish; return; }
	local L=$LOG
	# before: normal window, every chrome visible, no owned child
	expect "before menu"      "$(marker postit-before-menu $L)"      "0"
	expect "before toolbar"   "$(marker postit-before-toolbar $L)"   "0"
	expect "before tabbar"    "$(marker postit-before-tabbar $L)"    "0"
	expect "before statusbar" "$(marker postit-before-statusbar $L)" "0"
	expect "before level"     "$(marker postit-before-level $L)"     "0"
	expect "before borderless" "$(marker postit-before-borderless $L)" "0"
	expect "before children"  "$(marker postit-before-children $L)"  "0"
	expect "before ispostit"  "$(marker postit-before-ispostit $L)"  "0"
	# on: chrome hidden, floating, borderless, the button's owned window
	expect "on menu"      "$(marker postit-on-menu $L)"      "1"
	expect "on toolbar"   "$(marker postit-on-toolbar $L)"   "1"
	expect "on tabbar"    "$(marker postit-on-tabbar $L)"    "1"
	expect "on statusbar" "$(marker postit-on-statusbar $L)" "1"
	expect "on level (NSFloatingWindowLevel)" "$(marker postit-on-level $L)" "3"
	expect "on borderless" "$(marker postit-on-borderless $L)" "1"
	expect "on children (the button)" "$(marker postit-on-children $L)" "1"
	expect "on ispostit"  "$(marker postit-on-ispostit $L)"  "1"
	expect "on button visible" "$(marker postit-on-button-visible $L)" "1"
	# off: everything back
	expect "off menu"      "$(marker postit-off-menu $L)"      "0"
	expect "off toolbar"   "$(marker postit-off-toolbar $L)"   "0"
	expect "off tabbar"    "$(marker postit-off-tabbar $L)"    "0"
	expect "off statusbar" "$(marker postit-off-statusbar $L)" "0"
	expect "off level"     "$(marker postit-off-level $L)"     "0"
	expect "off borderless" "$(marker postit-off-borderless $L)" "0"
	expect "off children"  "$(marker postit-off-children $L)"  "0"
	expect "off ispostit"  "$(marker postit-off-ispostit $L)"  "0"
	expect "off button visible" "$(marker postit-off-button-visible $L)" "0"
	finish
}

# ---------------------------------------------------------------------------
# df — View ▸ Distraction Free on and back off.
# ---------------------------------------------------------------------------
step_df() {
	say "--- df: the computed padding, the chrome, the frame — on and off"
	launch df df || { finish; return; }
	local L=$LOG
	# before: the configured padding (0 in a fresh config), the boot width
	local bm="$(marker df-before-marginleft $L)"
	local br="$(marker df-before-marginright $L)"
	# on: the three state flags, the padding == width/divPart, chrome, frame
	expect "on isdf"     "$(marker df-on-isdf $L)"     "1"
	expect "on isfs"     "$(marker df-on-isfs $L)"     "1"
	expect "on ispostit" "$(marker df-on-ispostit $L)" "1"
	local width="$(marker df-on-width $L)"
	local divpart="$(marker df-on-divpart $L)"
	expect "divPart is the factory default" "$divpart" "4"
	# the reference's formula (NppScintillaViewParams.h:77): diviser = divPart
	# when > 2 else 4; padding = width / diviser. Computed from the dumped
	# (maximised) width, so it holds on any screen.
	local diviser=$divpart; (( diviser <= 2 )) && diviser=4
	local want=$(( width / diviser ))
	say "    info maximised width=$width divPart=$divpart -> padding=$want"
	expect "on marginleft  == width/divPart" "$(marker df-on-marginleft $L)"  "$want"
	expect "on marginright == width/divPart" "$(marker df-on-marginright $L)" "$want"
	expect "on menu"      "$(marker df-on-menu $L)"      "1"
	expect "on toolbar"   "$(marker df-on-toolbar $L)"   "1"
	expect "on tabbar"    "$(marker df-on-tabbar $L)"    "1"
	expect "on statusbar" "$(marker df-on-statusbar $L)" "1"
	expect "on level (NSFloatingWindowLevel)" "$(marker df-on-level $L)" "3"
	expect "on borderless" "$(marker df-on-borderless $L)" "1"
	expect "on frame == the screen's visibleFrame" "$(marker df-on-frame-eq-visibleframe $L)" "1"
	expect "on button visible" "$(marker df-on-button-visible $L)" "1"
	# off: the flags, the margins (back to what they were), chrome, frame
	expect "off isdf"     "$(marker df-off-isdf $L)"     "0"
	expect "off marginleft  restored"  "$(marker df-off-marginleft $L)"  "$bm"
	expect "off marginright restored"  "$(marker df-off-marginright $L)" "$br"
	expect "off menu"      "$(marker df-off-menu $L)"      "0"
	expect "off toolbar"   "$(marker df-off-toolbar $L)"   "0"
	expect "off tabbar"    "$(marker df-off-tabbar $L)"    "0"
	expect "off statusbar" "$(marker df-off-statusbar $L)" "0"
	expect "off level"     "$(marker df-off-level $L)"     "0"
	expect "off borderless" "$(marker df-off-borderless $L)" "0"
	expect "off button visible" "$(marker df-off-button-visible $L)" "0"
	finish
}

# ---------------------------------------------------------------------------
# guards — the reference's three guards, live since this phase.
# ---------------------------------------------------------------------------
step_guards() {
	say "--- guards: Full Screen and Post-It inert while Distraction Free is on"
	launch guards guards || { finish; return; }
	local L=$LOG
	expect "Distraction Free turns on"        "$(marker guards-df-on $L)"            "1"
	expect "Full Screen inert while DF on"    "$(marker guards-fullscreen-inert $L)" "1"
	expect "Post-It inert while DF on"        "$(marker guards-postit-inert $L)"     "1"
	expect "Distraction Free turns off"       "$(marker guards-df-off $L)"           "0"
	finish
}

# ---------------------------------------------------------------------------
# untouched — the user's settings tree, before and after.
# ---------------------------------------------------------------------------
step_untouched() {
	say "--- untouched: the user's settings tree, before and after"
	local now
	now=$(witness)
	if [[ $now == "$WITNESS_BEFORE" ]]; then
		say "    ok   nothing moved: $now"
	else
		bad "untouched: the user's files changed"
		say "        before: $WITNESS_BEFORE"
		say "        after:  $now"
	fi
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
steps=("$@")
[[ ${steps[1]:-} == --list ]] && { print -u2 -- "${(j: :)ALL_STEPS}"; exit 0; }
[[ ${steps[1]:-} == --* ]] && { bad "no such option: ${steps[1]} (try --list)"; exit 1; }
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

WITNESS_BEFORE=""
WITNESS_BEFORE=$(witness)
mkdir -p "$WORK"
# The saved-document fixture: "hello", five bytes, no trailing newline — the
# same mode-independent counts as the unsaved road.
printf 'hello' > "$WORK/fixture.txt"
cd /private/tmp || { bad "cannot cd to /private/tmp"; exit 1; }

for s in "${steps[@]}"; do
	case $s in
		plan)          step_plan ;;
		summary)       step_summary ;;
		summary-saved) step_summary_saved ;;
		postit)        step_postit ;;
		df)            step_df ;;
		guards)        step_guards ;;
		untouched)     step_untouched ;;
		*)             bad "no such step: $s  (try: ${ALL_STEPS[*]})" ;;
	esac
	# No instance may outlive a step, whichever one returned early.
	[[ -n ${LPID:-} ]] && finish
done

left=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
[[ $left == 0 ]] || bad "cleanup: $left instance(s) of the port still running"

if [[ ${KEEP:-0} != 1 ]]; then
	rm -rf "$WORK"
else
	say "KEEP=1 - leaving $WORK"
fi

if (( fail > 0 )); then
	say ""
	say "Phase 104: $fail failure(s)"
	exit 1
fi
say ""
say "Phase 104: OK - ${#steps[@]} step(s) green; Summary reads the document's counts mode-independently and adds the path/created/modified lines only for a saved file, Post-It hides the four chrome bands, floats the window and owns a restore button (and puts it all back), Distraction Free maximises to the visibleFrame, computes the padding as width/divPart and hides the panels (and restores them), and the reference's guards hold Full Screen and Post-It inert while Distraction Free is on"
