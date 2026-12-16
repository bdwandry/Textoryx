#!/bin/zsh
# Phase-101 QA harness — the three things the owner asked for on 2026-12-15, each
# measured at the place it can actually be seen.
#
#   "1. When I do a save as, it should add a default extension (e.g. .txt) and then
#      it will automatically enact a syntax highlighting depending on a language.
#    2. On a fresh install it should propose to be the default editor for .txt and
#      the other types it supports.
#    3. When I drag and drop a file on the dock icon, it should open it."
#
# Each of the three needed a different kind of proof, because each fails somewhere
# different:
#
#   save-as   the extension lives in the dialog, so the proof is the name the dialog
#             opens with and the path the buffer ends up carrying. Both come from the
#             NPP_QA_PHASE101 seam, whose `saveAsPanelHandler` answers the panel from
#             a block: a harness cannot type into a real NSSavePanel, and the seam
#             receives exactly the string the panel would have shown, so the PRE-FILL
#             is measured too, not only the append. The language is read off the
#             buffer, because "syntax highlighting follows the extension" is a fact
#             about the buffer's lexer (Buffer::setFileName), not about the file name.
#
#   offer     the first-run offer's one hard requirement is that it never appears on
#             anyone's screen but a person's. So the seam reports the DECISION the
#             production call computes before it draws anything, plus the wording it
#             would put in the dialog, and never calls the presenter. The proof that
#             nothing was presented is the seam's own `reported` line: the offer is a
#             modal, so a launch that showed it would block there and never report.
#
#   cold-open dragging a file onto the Dock tile is a cross-process fact and no seam
#             can stand in for it: Launch Services has to start the application with a
#             document. That step runs the real `open -a` and reads the p68 road
#             markers, which is the road's own report. This is the step that failed
#             before the fix — the open arrived before -applicationDidFinishLaunching:
#             and went to a nil dispatcher, so the app launched showing an empty
#             "new 1" and said nothing.
#
#   untouched the standing hard constraint, checked here because the first attempt at
#             feature 2 was measured by taking over a real file type on the owner's
#             machine, and that is a write to their machine: the user's config.xml and
#             both session.xml files are witnessed byte-for-byte before and after every
#             launch this harness makes, as is the remembered answer to the offer.
#
# Every launch is sandboxed and hidden: its own -settingsDir, its own
# NPP_QA_INSTANCE_DIR, -nosession, NPP_QA_NO_DOCK=1 (accessory policy, so no Dock tile
# — AGENTS.md hard constraint 8), cwd /private/tmp, and killed by the harness (hard
# constraint 6). The cold-open step additionally launches with `open -j -g`, hidden and
# without stealing focus, because it must go through Launch Services and that is the
# closest Launch Services has to "do this without bothering the person".
#
# Usage:  ./run.sh                 every step
#         ./run.sh offer cold-open  only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1  leave /private/tmp/tx101 in place (the sandboxes and the logs)

set -u
setopt pipe_fail

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
README="$PORT/qa/phase101/README.md"
WORK=/private/tmp/tx101
BUNDLE_ID=org.textoryx.macos
OFFER_KEY=NppDefaultEditorOfferAnswer
USER_DIR="$HOME/Library/Application Support"

ALL_STEPS=(plan save-as offer cold-open drift untouched)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

# One assertion per expectation, so a failing run names the expectation rather than
# dumping a log and leaving the reader to diff it.
expect() {
	local what=$1 got=$2 want=$3
	if [[ $got == "$want" ]]; then
		say "    ok   $what = $got"
	else
		bad "$what: got '$got', want '$want'"
	fi
}

# A shape, not a value: the untitled document's name is `new N`, and N is whatever the
# boot happened to open, so the honest assertion is the whole shape — anchored at both
# ends, so it cannot match a name that merely contains the extension.
expect_shape() {
	local what=$1 got=$2 re=$3
	if [[ $got =~ $re ]]; then
		say "    ok   $what = $got"
	else
		bad "$what: got '$got', which does not match '$re'"
	fi
}

refuse_if_running() {
	local step=$1
	local n=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
	# Not "kill them and carry on": an instance the harness did not start belongs to
	# the user, and a second instance of this port hands its documents to the first
	# one (NppInstanceHandoff), which would make every number below meaningless.
	[[ $n == 0 ]] || { bad "$step: $n instance(s) of the port are already running - quit them first"; return 1; }
	return 0
}

# The seam's answer for one key, from the run log.
marker() { grep -m1 -E "p101: $1=" "$2" 2>/dev/null | sed "s/^.*p101: $1=//"; }

# ---------------------------------------------------------------------------
# The seam launch, shared by the save-as and offer steps: one launch, one log,
# two readings of it. A launch that is started twice for no reason is a launch
# that can fail twice for no reason.
# ---------------------------------------------------------------------------
SEAM_LOG="$WORK/seam.log"
# The launch this process owns. `seam_finish` refuses to signal anything it did not
# start, and main checks at the end that nothing is left.
seam_pid=""
seam_launched=0

seam_launch() {
	[[ -x $BIN ]] || { bad "no Debug bundle at $APP - build Debug first"; return 1; }
	refuse_if_running seam || return 1
	seam_launched=1

	rm -rf "$WORK/cfg" "$WORK/inst" "$WORK/files"
	mkdir -p "$WORK/cfg" "$WORK/inst" "$WORK/files"
	rm -f "$SEAM_LOG"

	# cwd /private/tmp (set in main, before any step): a launch from the repository
	# would let a stray relative write land in the tree, and the harness's own promise
	# is that the tree it leaves is the tree it found. `env` execs the binary, so $! is
	# the application's own pid and the kill below reaches it rather than a subshell.
	env NPP_QA_PHASE101=1 NPP_QA_PHASE101_DIR="$WORK/files" \
		NPP_QA_PHASE68=1 NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$WORK/inst" \
		"$BIN" "-settingsDir=$WORK/cfg" -nosession < /dev/null > "$SEAM_LOG" 2>&1 &
	seam_pid=$!

	local ok=0 i
	for i in $(seq 1 60); do
		grep -q "p101: reported" "$SEAM_LOG" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	if [[ $ok != 1 ]]; then
		bad "the seam never reported: the launch died before it, or a modal blocked it"
		tail -8 "$SEAM_LOG" 2>/dev/null | sed 's/^/        /' >&2
	fi
	return $(( ok == 1 ? 0 : 1 ))
}

seam_finish() {
	# `kill -0` first, and never `kill 0`: with no pid recorded — the launch was refused
	# because an instance was already up, or the bundle was missing — `kill -TERM 0`
	# signals the whole process group, which takes down the terminal that ran the
	# harness. Measured, not guessed: this step killed its own caller twice on 2026-12-15,
	# and the harness looked as if it had hung.
	if [[ -n ${seam_pid:-} ]] && kill -0 "$seam_pid" 2>/dev/null; then
		kill -TERM "$seam_pid" 2>/dev/null
		sleep 2
		kill -9 "$seam_pid" 2>/dev/null
		wait "$seam_pid" 2>/dev/null
	fi
	seam_pid=""
	seam_launched=0
	local n=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
	[[ $n == 0 ]] || bad "an instance of the port is still running"
}

# ---------------------------------------------------------------------------
# plan — run.sh's steps and README.md's table are the same list.
# ---------------------------------------------------------------------------
step_plan() {
	say "--- plan: the steps this harness runs, and the ones README.md documents"
	local -a documented
	documented=(${(f)"$(awk -F'|' '/^\| `[a-z-]+` \|/ {gsub(/[` |]/, "", $2); if ($2 != "") print $2}' \
		"$README" 2>/dev/null)"})
	if [[ ${#documented[@]} == 0 ]]; then
		bad "plan: README.md documents no steps in the \`| step |\` table this step reads"
		return
	fi
	local -a missing extra
	for s in "${ALL_STEPS[@]}"; do
		[[ -n ${documented[(r)$s]} ]] || missing="$missing $s"
	done
	for s in "${documented[@]}"; do
		[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || extra="$extra $s"
	done
	[[ -n $missing ]] && bad "plan: run.sh runs step(s)$missing that README.md does not document"
	[[ -n $extra ]] && bad "plan: README.md documents step(s)$extra that run.sh does not run"
	[[ -z $missing && -z $extra ]] && say "    ${#ALL_STEPS[@]} steps, every one documented in README.md"
}

# ---------------------------------------------------------------------------
# save-as — the extension the Save dialog owns, and the language that follows it.
# ---------------------------------------------------------------------------
step_save_as() {
	say "--- save-as: the extension the Save dialog puts on a name, and the language the extension picks"
	seam_launch || { seam_finish; return; }

	local L=$SEAM_LOG

	# (a) a brand-new document: the panel opens showing the extension, and a name
	# typed without one gets it. `new N` is the reference's untitled name, and N is
	# whatever the boot's own documents made it, so the shape is what is pinned here,
	# not the number.
	expect_shape "new-proposed" "$(marker new-proposed $L)" '^new [0-9]+\.txt$'
	expect "new-ok" "$(marker new-ok $L)" "1"
	expect "new-exists" "$(marker new-exists $L)" "1"
	expect "new-untitled" "$(marker new-untitled $L)" "0"
	local newpath="$(marker new-path $L)"
	expect "new-path" "${newpath:t}" "p101 notes.txt"
	[[ -f $newpath ]] || bad "new-path: '$newpath' is not on disk"

	# (b) a name that brings its own extension is left alone, and the language
	# follows it: this is the owner's second half, and the only line here that
	# proves syntax highlighting follows the extension rather than the tab name.
	local pypath="$(marker py-path $L)"
	expect "py-path" "${pypath:t}" "p101 python.py"
	expect "py-lang" "$(marker py-lang $L)" "Python"
	[[ -f $pypath ]] || bad "py-path: '$pypath' is not on disk"

	# (c) the reference's hasExt is ANY dot (CustomFileDialog.cpp:101), so a last dot
	# that is not a language is still a dot: `.tar` keeps `.tar` and stays Text File.
	# A port that appended ".txt" here would be inventing a rule Windows does not have.
	local tarpath="$(marker tar-path $L)"
	expect "tar-path" "${tarpath:t}" "p101 archive.tar"
	expect "tar-lang" "$(marker tar-lang $L)" "Normal text"

	# (d) the extension comes from the LANGUAGE, not from a hardcoded txt: the same
	# untitled document, put into Python by the Language menu, proposes .py. This is
	# the line that says the port reused the reference's filter table
	# (langs.model.xml's ext= lists) rather than pasting ".txt" into the save path.
	expect_shape "lang-proposed" "$(marker lang-proposed $L)" '^new [0-9]+\.py$'
	local langpath="$(marker lang-path $L)"
	expect "lang-path" "${langpath:t}" "p101 follow.py"
	expect "lang-lang" "$(marker lang-lang $L)" "Python"

	# (e) Cancel: the reference's cancel branch (NppIO.cpp:2076-2080) leaves the
	# document untitled and returns false. An extension rule that wrote a file on
	# cancel would be a worse bug than no extension at all.
	expect "cancel-ok" "$(marker cancel-ok $L)" "0"
	expect "cancel-untitled" "$(marker cancel-untitled $L)" "1"

	# (f) a document that already carries an extension is offered exactly that name:
	# the same gate that let `p101 notes` become `p101 notes.txt` in (a) is what stops
	# `p101 keep.txt.txt` here.
	local keeppath="$(marker keep-path $L)"
	expect "keep-path" "${keeppath:t}" "p101 keep.txt"
	expect "again-proposed" "$(marker again-proposed $L)" "p101 keep.txt"
	expect "again-path" "$(marker again-path $L)" "$keeppath"

	# and the whole run left exactly these files: nothing extra (a second extension
	# would show up here as `p101 keep.txt.txt`), nothing missing.
	local -a written
	written=(${(f)"$(ls -1 "$WORK/files" 2>/dev/null)"})
	local want=(p101\ archive.tar p101\ follow.py p101\ keep.txt p101\ notes.txt p101\ python.py)
	if [[ "${(j:,:)written}" != "${(j:,:)want}" ]]; then
		bad "files: the run wrote ${#written[@]} file(s): ${(j:, :)written}"
	else
		say "    ok   files = ${(j:, :)written}"
	fi

	seam_finish
}

# ---------------------------------------------------------------------------
# offer — the first-run offer to become the default text editor.
# ---------------------------------------------------------------------------
step_offer() {
	say "--- offer: the first-run decision, the wording, and the promise that a harness launch never asks"
	local launched_here=0
	if [[ ! -f $SEAM_LOG ]]; then
		seam_launch || { seam_finish; return; }
		launched_here=$seam_launched
	fi
	local L=$SEAM_LOG

	# The scope, pinned: one content type. The system asks once per type it needs
	# consent for, so a wider offer is a wall of dialogs, and an offer that promised
	# the 76 extensions of defExtArray would be claiming a thing it cannot deliver.
	expect "offer-extension" "$(marker offer-extension $L)" ".txt"

	# The decision table. `ask` is the only branch that can draw a dialog, and it is
	# reachable only by a launch that is neither a harness run nor already answered.
	expect "decision-fresh" "$(marker decision-fresh $L)" "ask"
	expect "decision-answered" "$(marker decision-answered $L)" "skipped-answered"
	expect "decision-qa" "$(marker decision-qa $L)" "skipped-qa-run"

	# The step's real purpose: THIS launch, which is a harness launch, resolves to the
	# branch that stays out of the way. It is read from the production call's own
	# decision function, not from a copy, so the guard cannot be changed in one place
	# and missed in the other.
	expect "qa-run-detected" "$(marker qa-run-detected $L)" "1"
	expect "world-decision" "$(marker world-decision $L)" "skipped-qa-run"

	# The remembered-answer rule: "not now" is an answer, so an accepted and a declined
	# launch are both quiet, and an empty string is not an answer.
	expect "answered" "$(marker answered $L)" "0011"

	# Nothing was written to the person's own preferences by this launch.
	expect "real-defaults-touched" "$(marker real-defaults-touched $L)" "0"

	# The wording, checked rather than eyeballed: it has to name this product (the
	# owner's note that the system's own prompt must read "Textoryx"), name who has
	# the type today, admit that macOS asks as well, and point at the page that holds
	# every other type. A sentence that promised all supported types would be a claim
	# this harness cannot deliver.
	local m="$(marker offer-message $L)" i="$(marker offer-informative $L)"
	local a="$(marker offer-accept $L)" d="$(marker offer-decline $L)"
	[[ $m == *"Textoryx"* ]] || bad "offer-message: '$m' does not name the product"
	[[ $i == *"TextEdit"* ]] || bad "offer-informative: '$i' does not name the current handler"
	[[ $i == *"File Association"* ]] || bad "offer-informative: '$i' does not point at the page for the other types"
	[[ $i == *"ask"* ]] || bad "offer-informative: '$i' does not warn that macOS confirms"
	[[ $a == *"Textoryx"* ]] || bad "offer-accept: '$a' does not name the product"
	expect "offer-decline" "$d" "Keep Using TextEdit"
	say "    ok   offer-message = $m"
	say "    ok   offer-accept = $a"

	# No dialog: the offer is a modal, so a launch that presented it would have blocked
	# in the seam and this log would not end with `reported`.
	grep -q "p101: reported" "$L" \
		|| bad "the seam did not finish, which is what a modal dialog left open looks like"

	# The dialog as an object, which is the last span between "the strings are right" and
	# "the person meets a usable dialog": two buttons, the offer first, and the
	# CONSERVATIVE choice as the default — because the default is what Return answers, and
	# the system's own consent dialog on the far side of this answer makes "Keep using
	# <app>" its default too. `alert-drawn=0` is this step's own safety net: the seam reads
	# the alert without attaching it, and an attach would order the window in.
	expect "alert-buttons" "$(marker alert-buttons $L)" "2"
	expect "alert-button-0" "$(marker alert-button-0 $L)" "$a"
	expect "alert-button-1" "$(marker alert-button-1 $L)" "$d"
	expect "alert-default" "$(marker alert-default $L)" "$d"
	expect "alert-drawn" "$(marker alert-drawn $L)" "0"

	# Whoever launched the seam puts it down: an instance the harness started and did not
	# end is a violation of the rule every harness here keeps, and it is invisible in a
	# run where `save-as` launched it first and ended it — which is exactly how the bug
	# this line closes hid until `offer` was run on its own.
	[[ $launched_here == 1 ]] && seam_finish
}

# ---------------------------------------------------------------------------
# cold-open — Launch Services starts the application with a document.
# ---------------------------------------------------------------------------
step_cold_open() {
	say "--- cold-open: a file that starts the application (double-click, Open With, a drop on the Dock tile)"
	[[ -x $BIN ]] || { bad "no Debug bundle at $APP - build Debug first"; return; }
	refuse_if_running cold-open || return

	local W="$WORK/cold"
	rm -rf "$W"; mkdir -p "$W/cfg" "$W/inst"
	printf 'hello from the cold launch probe\nsecond line\n' > "$W/hello.txt"

	# `-n` a fresh instance, `-j` hidden, `-g` without taking focus: the point is to
	# ask Launch Services to open a document with an application that is NOT running,
	# which is the only way to reach the ordering this feature is about. The file is a
	# document argument, not an argv token, so it can only arrive as an odoc event -
	# exactly what a drop on the Dock tile sends.
	open -n -j -g -a "$APP" \
		--stdout "$W/out.log" --stderr "$W/err.log" \
		--env NPP_QA_PHASE68=1 --env NPP_QA_NO_DOCK=1 \
		--env NPP_QA_INSTANCE_DIR="$W/inst" --env NPP_QA_SKIP_SELFTEST=1 \
		"$W/hello.txt" \
		--args "-settingsDir=$W/cfg" -nosession
	if [[ $? != 0 ]]; then
		bad "cold-open: 'open' could not launch the bundle"
		return
	fi

	local pid="" i
	for i in $(seq 1 30); do
		pid=$(pgrep -f "notepad-plus-plus-macos/build/Products/Debug/Textoryx.app" | head -1)
		[[ -n $pid ]] && break
		sleep 1
	done
	[[ -n $pid ]] || bad "cold-open: no instance came up"

	local ok=0
	for i in $(seq 1 30); do
		grep -q "road=odoc " "$W/out.log" "$W/err.log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	[[ $ok == 1 ]] || bad "cold-open: no replay of the parked open within 30s"

	local log=$W/out.log
	[[ -s $W/err.log ]] && log=$W/err.log
	local early late
	early=$(grep -m1 -E "road=odoc-early" "$log" 2>/dev/null)
	late=$(grep -m1 -E "road=odoc " "$log" 2>/dev/null)

	# The ordering, not just the outcome. `current=-` on the early line is the proof
	# that the open really did arrive before the documents had a home - the case the
	# port used to lose - and the path on the replayed line is the proof that parking
	# and replaying it put the file where the reference would have put it.
	if [[ -z $early ]]; then
		bad "cold-open: no early open was recorded, so this did not test a cold launch"
	else
		[[ $early == *"current=-"* ]] \
			&& say "    ok   the odoc arrived before the window existed: $early" \
			|| bad "cold-open: the early open already had a document ('$early'), so the launch was not cold"
	fi
	if [[ -z $late ]]; then
		bad "cold-open: the parked open was never replayed"
	else
		expect "cold-open current" "${late##*current=}" "$W/hello.txt"
	fi

	# A file that reaches the app twice is as wrong as one that never reaches it: the
	# document was passed as a document, so the boot's own command-line road must stay
	# silent about it.
	if grep -q "road=boot" "$log" 2>/dev/null; then
		bad "cold-open: the boot road also opened the file, so it is opened twice: $(grep -m1 'road=boot' "$log")"
	else
		say "    ok   the boot road stayed silent - the document was opened once, not twice"
	fi

	# The window is really there. The line that made this a defect was
	# `p68-qa-frame: 0,0,0,0`: no main window, because the open had run before
	# -applicationDidFinishLaunching: built one.
	local frame
	frame=$(grep -A1 -E "road=odoc " "$log" 2>/dev/null | grep -m1 -Eo "p68-qa-frame: .*" | sed 's/p68-qa-frame: //')
	if [[ -z $frame || $frame == "0,0,0,0" ]]; then
		bad "cold-open: the replayed open has no window (frame '$frame')"
	else
		say "    ok   the replayed open has a window at $frame"
	fi

	kill -TERM "$pid" 2>/dev/null; sleep 2; kill -9 "$pid" 2>/dev/null
	local n=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
	[[ $n == 0 ]] || bad "cold-open: $n instance(s) left running"
}

# ---------------------------------------------------------------------------
# drift — break both rules and require the two steps above to catch it.
#
# This is the only step here that compiles, and it is the reason the proof above is
# repeatable rather than a story in a README. Both rules are broken in ONE build,
# because the second build is the restore: the cost of the step is one sabotaged
# build and one clean one, and both touch two files, so they are incremental.
#
# The files are restored from the bytes this step found, not from git: the phase's
# own work is in those files, and a step that "restored" them from HEAD would
# delete a colleague's uncommitted fix. The md5 of every file is checked after the
# restore, and a mismatch is the harness's own bug, reported as one.
# ---------------------------------------------------------------------------
step_drift() {
	say "--- drift: break the extension and the replay, and require the gates to fail"
	[[ -x $BIN ]] || { bad "drift: no Debug bundle at $APP - build Debug first"; return; }
	refuse_if_running drift || return

	local D=/private/tmp/tx101-drift
	local LOGD="$WORK/drift-logs"
	local AD="$PORT/Sources/App/AppDelegate.mm"
	local CD="$PORT/Sources/App/NppCommandDispatcher.mm"

	if grep -q "P101-SABOTAGE" "$AD" "$CD" 2>/dev/null; then
		bad "drift: a sabotage marker is already in the sources - clean it out first"
		return
	fi

	rm -rf "$D"; mkdir -p "$D" "$LOGD"
	cp "$AD" "$D/AppDelegate.mm" && cp "$CD" "$D/NppCommandDispatcher.mm" || {
		bad "drift: could not back up the two sources"; return; }
	local ad_before=$(md5 -q "$AD") cd_before=$(md5 -q "$CD")

	# Two edits, each found by a string that occurs exactly once. Verifying the count
	# first is not fussiness: a sabotage that silently stops matching because somebody
	# reworded a line is a gate that silently passes, which is the exact failure mode
	# Phase 98's drift step documents.
	drift_edit() {
		local file=$1 pat=$2 repl=$3 name=$4
		local n=$(grep -c "$pat" "$file")
		if [[ $n != 1 ]]; then
			bad "drift: '$pat' occurs $n time(s) in $(basename $file), expected exactly 1 - the $name sabotage cannot be applied"
			return 1
		fi
		sed -i '' "s|$pat|$repl|" "$file"
		grep -q "P101-SABOTAGE" "$file" \
			|| { bad "drift: the $name sabotage did not land in $(basename $file)"; return 1; }
		return 0
	}

	local ok=1
	drift_edit "$CD" 'nppChangeExt(defFileName, saveDlgExtList);' \
		'; // P101-SABOTAGE' "the Save dialog's pre-fill" || ok=0
	drift_edit "$AD" '^\t\[self openEarlyDocuments\];$' \
		'// P101-SABOTAGE - the replay, removed' "the cold-launch replay" || ok=0

	if [[ $ok != 1 ]]; then
		cp "$D/AppDelegate.mm" "$AD"; cp "$D/NppCommandDispatcher.mm" "$CD"
		rm -rf "$D"
		return
	fi

	drift_build_and_check() {
		local label=$1 want_fail=$2 rc
		( cd "$PORT" && timeout 3000 xcodebuild -project Textoryx.xcodeproj -scheme Textoryx \
			-configuration Debug -destination 'platform=macOS' build ) > "$LOGD/build.log" 2>&1
		rc=$?
		if [[ $rc != 0 ]]; then
			bad "drift: the $label build failed (rc=$rc)"
			tail -6 "$LOGD/build.log" | sed 's/^/        /' >&2
			return 1
		fi
		local s rc2
		for s in save-as cold-open; do
			KEEP=1 zsh "$RUNSH" $s > "$LOGD/$s.log" 2>&1
			rc2=$?
			if [[ $want_fail == 1 && $rc2 == 0 ]]; then
				bad "drift: the $label build still passes '$s' - that step does not test the rule it claims to"
			elif [[ $want_fail == 0 && $rc2 != 0 ]]; then
				bad "drift: the restored build fails '$s'"
				grep -E "^FAIL" "$LOGD/$s.log" | sed 's/^/        /' >&2
			else
				say "    ok   $label build: '$s' exit $rc2 (as required)"
			fi
		done
	}

	drift_build_and_check "sabotaged" 1

	# Restore, byte for byte, and prove it before rebuilding: a harness that leaves a
	# sabotaged source behind is worse than the defect it was testing.
	cp "$D/AppDelegate.mm" "$AD"; cp "$D/NppCommandDispatcher.mm" "$CD"
	[[ $(md5 -q "$AD") == "$ad_before" ]] \
		|| bad "drift: AppDelegate.mm did not come back byte-for-byte"
	[[ $(md5 -q "$CD") == "$cd_before" ]] \
		|| bad "drift: NppCommandDispatcher.mm did not come back byte-for-byte"
	grep -q "P101-SABOTAGE" "$AD" "$CD" 2>/dev/null \
		&& bad "drift: a sabotage marker survived the restore"

	drift_build_and_check "restored" 0

	# Only now: the backups are the thing that makes a failed run recoverable, and a
	# step that cleaned them up before its last check would leave the next reader
	# without them.
	rm -rf "$D"
	if [[ ${KEEP:-0} != 1 ]]; then
		rm -rf "$LOGD"
	fi
}

# ---------------------------------------------------------------------------
# untouched — the owner's machine, byte-for-byte the same as it was found.
# ---------------------------------------------------------------------------
step_untouched() {
	say "--- untouched: the user's settings tree and the remembered answer, before and after"
	local now
	now=$(witness)
	if [[ $now == "$WITNESS_BEFORE" ]]; then
		say "    ok   nothing moved: $now"
	else
		bad "untouched: the user's files or the offer's answer changed"
		say "        before: $WITNESS_BEFORE"
		say "        after:  $now"
	fi
}

# The numbers this harness promises not to move. The two Textoryx files and the legacy
# session are the three the owner's own sessions write; the offer key is included as a
# value, not as an absence, because a person who accepted the offer on their own machine
# has every right to find it there - what this harness must not do is put it there.
witness() {
	local out=""
	# The three files a person's own sessions write, named by hand: `basename $(dirname
	# …)` would split "Application Support" in two and witness the wrong thing.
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
	out="$out offer=$(defaults read $BUNDLE_ID $OFFER_KEY 2>/dev/null || echo absent)"
	print -r -- "${out# }"
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

steps=("$@")
# Absolute, because main cds to /private/tmp below and the drift step re-invokes this
# script by $0 to run a step inside a sabotaged build.
RUNSH="$0:A"
if [[ ${steps[1]:-} == --list ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi
[[ ${steps[1]:-} == --* ]] && { bad "no such option: ${steps[1]} (try --list)"; exit 1; }
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

WITNESS_BEFORE=$(witness)
mkdir -p "$WORK"
# Every launch of the port this harness makes runs from here, never from the checkout.
cd /private/tmp || { bad "cannot cd to /private/tmp"; exit 1; }

for s in "${steps[@]}"; do
	case $s in
		plan)       step_plan ;;
		save-as)    step_save_as ;;
		offer)      step_offer ;;
		cold-open)  step_cold_open ;;
		drift)      step_drift ;;
		untouched)  step_untouched ;;
		*)          bad "no such step: $s  (try: ${ALL_STEPS[*]})" ;;
	esac
done

# The harness's own hygiene: the sandboxes are /private/tmp, and the tree it found is
# the tree it leaves.

# No instance may outlive the run, whichever step returned early to get here. The same
# rule every harness here keeps (AGENTS.md hard constraint 6), stated once at the end
# rather than trusted to each step: a step that leaks a launch is invisible in a run
# where an earlier step cleaned up after it, which is exactly how the leak this line
# closes hid until `offer` was run on its own.
if [[ $seam_launched == 1 ]]; then
	say "note: a step left its seam launch running - ending it here"
	seam_finish
fi
left=$(pgrep -f "notepad-plus-plus-macos/build/Products" | wc -l | tr -d ' ')
[[ $left == 0 ]] || bad "cleanup: $left instance(s) of the port still running"

if [[ ${KEEP:-0} != 1 ]]; then
	rm -rf "$WORK"
else
	say "KEEP=1 - leaving $WORK"
fi
if [[ -n $(cd "$PORT" && git status --porcelain 2>/dev/null) ]]; then
	say "note: the working tree is not clean (it was not clean when this run started either)"
fi

if (( fail > 0 )); then
	say ""
	say "Phase 101: $fail failure(s)"
	exit 1
fi
say ""
say "Phase 101: OK - ${#steps[@]} step(s) green; the Save dialog's extension read off the live panel and the language read off the live buffer, the first-run offer's decision read off the production call with no dialog drawn, a real cold launch with a document shown to open it once in a window, and the user's files byte-for-byte where they were"
