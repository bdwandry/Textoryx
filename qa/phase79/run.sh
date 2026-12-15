#!/bin/zsh
# Phase-79 QA harness — accessibility and keyboard navigation, measured from outside.
#
# Phase 79 gives the port two things the Windows original gets from the operating system
# for free: an accessibility tree for the chrome it draws itself, and a dialog key loop.
# Both are easy to claim from inside the process and impossible to demonstrate there:
# asking the port what it set is self-confirming, the trap Phase 76 wrote down. So every
# number here comes from one of two outside sources — the Accessibility API (tools/nppax,
# an AXUIElement client, which is what VoiceOver sits on) and the reference's own dialog
# templates (the WS_TABSTOP flags in the DIALOGEX blocks ARE the reference's Tab order,
# because ::IsDialogMessageW — Notepad_plus_Window.cpp:469 — walks those controls).
#
#   rc        the reference's templates, parsed, with its counts pinned: 61 dialogs,
#             956 controls, 362 tab stops. If Notepad++ upstream changes a template, this
#             is where the phase notices instead of in a join that re-blessed itself.
#   dump      one sandboxed launch, asked to describe its own chrome and every dialog's
#             loop: the text a bar DRAWS next to the text it VENDS, the loop closed, an
#             initial first responder, and no shown control that Tab cannot reach.
#   chrome    the same launch read from OUTSIDE, item by item against that dump: same
#             items, same names, same verbs, same enabled state. This is the step that
#             found the port's whole drawn chrome answering AXEnabled=false — VoiceOver
#             refusing to press chrome that works — while the dump said "enabled".
#   join      the two Tab orders walked together. Every difference is either a state the
#             user can see (hidden, disabled, another tab page) or a row of
#             golden/exceptions.tsv with a reason and a citation; an unexplained row
#             fails the run.
#   stale     the other half of an honest exceptions table: a reason whose difference has
#             gone away is a lie by omission.
#   golden    golden/join.tsv and golden/tree.tsv re-derived and required byte-identical.
#             tree.tsv is the phase's most honest artifact: the chrome exactly as an AX
#             client reads it, which is what a screen reader says.
#   suite     the editor suite with both corpora: 199 / 159 / 3559.
#   baseline  the same suite with no corpus: 3460, the number every earlier harness pins.
#
# Nothing here needs a screenshot, and nothing here touches the user: one launch,
# accessory policy (AGENTS.md hard constraint 8), its own -settingsDir and
# NPP_QA_INSTANCE_DIR, ended by the harness (hard constraint 6). The Dock, the user's
# settings tree and session.xml are witnessed before and after; a run that moves any of
# them fails whatever the checks said. The CrossOver reference is not touched at all —
# both sides of every comparison here are data, not pixels.
#
# Usage:  ./run.sh                 every step
#         ./run.sh dump chrome     only these steps
#         ./run.sh --list          the step names
#
# Env:   KEEP=1  leave /tmp/p79-qa in place (the sandbox, the logs, the dump, the tree)
#        NPP_QA_P79_BLESS=1  rewrite the golden files from a good run (do it on purpose:
#                            golden/tree.tsv is what a screen reader says)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase79"
WORK=/tmp/p79-qa
TOOL="$OUT/checklist.py"
NPPAX="$PORT/tools/nppax"
DUMPFILE=$WORK/ax.tsv
TREEFILE=$WORK/nppax.tsv

# The reference's own templates, pinned by rcstops.py.
REF_DIALOGS=61
REF_CONTROLS=956
REF_STOPS=360
# What one launch of the port reports, pinned: the four drawn surfaces, and the totals
# the join's verdicts add up to. These are not "some number the run produced" — they are
# the numbers the phase established, and a move in any of them is a change in the port.
DUMP_DIALOGS=20
DUMP_CONTROLS=496
DUMP_STOPS=165
DUMP_MENUBAR=16
DUMP_TOOLBAR=32
DUMP_STATUSBAR=6
# The join's verdicts, pinned. stops+hidden+disabled+other-page (100+18+5+31) is every
# tab stop the reference's templates declare for these 20 windows; gap must stay 0 — a
# difference with no row in golden/exceptions.tsv is the failure this phase exists to catch.
JOIN_STOPS=100
JOIN_HIDDEN=18
JOIN_DISABLED=5
JOIN_OTHERPAGE=31
JOIN_GAPS=0
# golden/tree.tsv's rows: 16 menu bar items + 32 toolbar buttons + 1 tab + 6 status
# fields, as the outside client reads them.
TREE_ITEMS=55
# The suite's totals, exactly as every earlier harness expects them.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITH_BOTH=3559
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p79-tree-before.txt
TREE_AFTER=/tmp/p79-tree-after.txt
SESSION_BEFORE=/tmp/p79-session-before.md5
SESSION_AFTER=/tmp/p79-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. Two hazards, both measured on 2026-12-10:
#
#   * unanchored, the pattern matches any process that merely *mentions* the bundle in
#     its arguments. `pgrep -f "Contents/MacOS/Textoryx"` answered a
#     `python3 -c '...' --watch /Users/x/Textoryx.app/Contents/MacOS/Textoryx` beside
#     the real instance, so an unanchored `pkill -9` kills the user's editor, a
#     `tail -f`, or a build script that names the bundle.
#   * narrowed to the build tree, it misses a copy of this build that lives somewhere
#     else — a harness sandbox, or wherever Launch Services decides to start the
#     registered bundle. That is the one instance that must never survive: it carries no
#     `-settingsDir`, so it runs in the user's own settings tree.
#
# It still cannot reach the user's CrossOver reference: that container's processes are
# `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`, and none of their
# command lines begins with a path ending in `Contents/MacOS/Textoryx`.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(rc dump chrome join stale golden suite baseline)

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

no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

qa_end() {
	local pid=$1 i
	[[ -n $pid ]] || return 0
	kill -TERM "$pid" 2>/dev/null
	for i in $(seq 1 20); do
		kill -0 "$pid" 2>/dev/null || break
		[[ $(ps -o state= -p "$pid" 2>/dev/null | tr -d ' ') == Z* ]] && break
		sleep 0.5
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# run_tool <step> <mode> [args...] — one mode of checklist.py, its output echoed, its
# exit status the step's verdict. Every mode prints its own FAIL lines already.
run_tool() {
	local step=$1 mode=$2; shift 2
	local out
	out=$(cd "$PORT" && NPP_QA_P79_DUMP="$DUMPFILE" NPP_QA_P79_AX="$TREEFILE" \
		python3 "$TOOL" "$mode" "$@" 2>&1)
	local rc=$?
	print -u2 -- "$out" | sed 's/^/    /'
	[[ $rc == 0 ]] || bad "$step: checklist.py $mode exited $rc"
	return $rc
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_rc() {
	say "--- rc: the reference's dialog templates, parsed"
	run_tool rc rc
	no_instances "rc"
}

step_dump() {
	say "--- dump: one sandboxed launch, asked to describe its own chrome and loops"
	local cfg=$WORK/cfg inst=$WORK/inst log=$WORK/dump.log
	rm -rf "$cfg" "$inst" "$log" "$DUMPFILE" "$TREEFILE"; mkdir -p "$cfg" "$inst"
	NPP_QA_P79_AX_DUMP="$DUMPFILE" NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 60); do
		[[ -s $DUMPFILE ]] && break
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.5
	done
	# The outside tree is read from the SAME launch: it is the other half of every
	# comparison below, and a second launch would be a second set of windows.
	[[ -s $DUMPFILE ]] && "$NPPAX" "$pid" --depth 6 --actions > "$TREEFILE" 2>"$WORK/nppax.err"
	qa_end "$pid"
	if [[ ! -s $DUMPFILE ]]; then
		bad "dump: the launch wrote no dump — the seam is dead"
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
		return
	fi
	if [[ ! -s $TREEFILE ]]; then
		bad "dump: tools/nppax read no tree — is this shell trusted for Accessibility?"
		tail -3 "$WORK/nppax.err" 2>/dev/null | sed 's/^/        /' >&2
	fi
	grep -q "p79-dump: wrote" "$log" || bad "dump: no p79-dump line in the log"
	# The header the port writes about itself, pinned: the four drawn surfaces. The menu
	# bar's 16 is 13 titles plus the three right-hand shortcuts the reference's bar draws
	# (＋ ▼ ✕); a hidden bar or a fresh settings dir changes it, and then this says so
	# before the join shifts every label after it.
	local got
	got=$(grep -m1 '^# menubar-items' "$DUMPFILE" | cut -f2)
	[[ $got == $DUMP_MENUBAR ]] || bad "dump: $got menu bar items, expected $DUMP_MENUBAR"
	got=$(grep -m1 '^# toolbar-items' "$DUMPFILE" | cut -f2)
	[[ $got == $DUMP_TOOLBAR ]] || bad "dump: $got toolbar items, expected $DUMP_TOOLBAR"
	got=$(grep -m1 '^# statusbar-items' "$DUMPFILE" | cut -f2)
	[[ $got == $DUMP_STATUSBAR ]] || bad "dump: $got status bar parts, expected $DUMP_STATUSBAR"
	got=$(grep -c '^dialog' "$DUMPFILE")
	[[ $got == $DUMP_DIALOGS ]] || bad "dump: $got dialogs, expected $DUMP_DIALOGS"
	got=$(grep -c '^ctl' "$DUMPFILE")
	[[ $got == $DUMP_CONTROLS ]] || bad "dump: $got control rows, expected $DUMP_CONTROLS"
	got=$(grep -c '^stop' "$DUMPFILE")
	[[ $got == $DUMP_STOPS ]] || bad "dump: $got tab stops, expected $DUMP_STOPS"
	# A dump that did not finish must never read as a small one: the seam catches its own
	# exceptions, and the trailer is the only proof it got to the end.
	grep -q '^# done' "$DUMPFILE" || bad "dump: no '# done' trailer — the collector threw"
	grep -q '^# exception' "$DUMPFILE" && bad "dump: the collector threw: $(grep '^# exception' "$DUMPFILE")"
	say "    $(wc -c < "$DUMPFILE" | tr -d ' ') bytes: $DUMP_DIALOGS dialogs, $DUMP_CONTROLS controls, $DUMP_STOPS stops; $(wc -l < "$TREEFILE" | tr -d ' ') elements read from outside"
	run_tool dump dump
	no_instances "dump"
}

step_chrome() {
	say "--- chrome: what an AX client reads, against what the port says it vends"
	run_tool chrome chrome
	run_tool tree tree
	no_instances "chrome"
}

step_join() {
	say "--- join: the two Tab orders, every row with a verdict"
	run_tool join join
	local out got
	out=$(cd "$PORT" && NPP_QA_P79_DUMP="$DUMPFILE" python3 "$TOOL" join 2>&1)
	got=$(print -r -- "$out" | grep -o "gap=[0-9]*" | cut -d= -f2)
	[[ $got == $JOIN_GAPS ]] || bad "join: gap=$got — an unexplained difference is the whole failure this phase exists to catch"
	for pair in "stops=$JOIN_STOPS" "hidden=$JOIN_HIDDEN" "disabled=$JOIN_DISABLED" \
	            "other-page=$JOIN_OTHERPAGE"; do
		got=$(print -r -- "$out" | grep -o "${pair%%=*}=[0-9]*" | cut -d= -f2)
		[[ $got == ${pair##*=} ]] || bad "join: ${pair%%}*=$got, expected ${pair##*=}"
	done
	say "    pinned: $JOIN_STOPS in parity, $JOIN_HIDDEN hidden, $JOIN_DISABLED disabled, $JOIN_OTHERPAGE on another page, $JOIN_GAPS unexplained"
	no_instances "join"
}

step_stale() {
	say "--- stale: does every exception still explain a real difference?"
	run_tool stale stale
	no_instances "stale"
}

step_golden() {
	say "--- golden: the pinned join and the pinned outside tree"
	run_tool golden golden
	run_tool tree tree
	if [[ -f $OUT/golden/tree.tsv ]]; then
		local n=$(( $(wc -l < "$OUT/golden/tree.tsv" | tr -d ' ') - 4 ))
		[[ $n == $TREE_ITEMS ]] || bad "golden: tree.tsv has $n items, expected $TREE_ITEMS"
		say "    golden/tree.tsv: $TREE_ITEMS chrome items as the outside client reads them"
	fi
	no_instances "golden"
}

# run_suite <tag> <corpus> — one sandboxed launch of the editor suite. Phase 79 changes
# behaviour in the dialogs' key loops and the chrome's accessibility, not the editor, so
# these two steps are the regression proof rather than a formality.
run_suite() {
	local tag=$1 which=$2 want=$3
	local cfg=$WORK/$tag-cfg inst=$WORK/$tag-inst log=$WORK/$tag.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	local -a envv=(NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst")
	[[ $which == both ]] && envv+=(NPP_QA_P77_GOLDEN="$PORT/qa/phase77/golden" \
		NPP_QA_P76_GOLDEN="$PORT/qa/phase76/golden" NPP_QA_P76_OUT="$WORK/rewrite")
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195 against the pinned 199.
	( cd "$PORT" && exec env PWD="$PORT" "${envv[@]}" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && break
		sleep 1
	done
	# How the process ended, settled before anything is said about it. `qa_end` is what
	# normally ends it, and the exit status is what separates the two failures this
	# branch can mean: a process that was killed by a signal, and one that quit on its
	# own in the middle of the suite. Without the status the message can only guess —
	# measured on 2026-12-10, three harnesses said "the process was gone" about a launch
	# that had in fact run eight seconds of the EditorView self-test and then stopped,
	# and the tail they printed was nothing but AppKit's `NSEventModifierFlagFunction`
	# noise, because that noise is what a menu rebuild emits and it fills any tail.
	local how
	if kill -0 "$pid" 2>/dev/null; then
		how="was still running when the wait ended and this harness ended it"
	else
		wait "$pid" 2>/dev/null
		local w=$?
		if (( w > 128 )); then
			how="died with signal $(kill -l $(( w - 128 )) 2>/dev/null || echo "$(( w - 128 ))")"
		else
			how="exited by itself with status $w"
		fi
	fi
	qa_end "$pid"
	if ! grep -q "NppEditorView self-test:" "$log"; then
		bad "$tag: the suite never finished — the process $how, before the third "
			"summary"
		cp "$log" "$OUT/$tag-died.log" 2>/dev/null
		# The last lines that are NOT the key-equivalent noise, which is what a tail of
		# this log otherwise shows, and how many instances are alive right now.
		grep -v "NSEventModifierFlagFunction" "$log" | tail -6 | sed 's/^/        /' >&2
		say "    (the whole log is kept at $OUT/$tag-died.log: $(wc -l < "$log" | tr -d ' ') line(s), $(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ') instance(s) of this build alive)"
		return
	fi
	local line got
	for line in "NppCore self-test|$TOTAL_CORE" "NppBuffer self-test|$TOTAL_BUFFER" \
	           "NppEditorView self-test|$want"; do
		got=$(grep "${line%%|*}:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "$tag: no '${line%%|*}:' line in $log"; continue; }
		[[ $got == *"ALL ${line##*|} checks"* ]] \
			|| bad "$tag: ${line%%|*} answered '$got', not the pinned ${line##*|}"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "$tag: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }
}

step_suite() {
	say "--- suite: both corpora (the family this phase must not have broken)"
	run_suite suite both $TOTAL_WITH_BOTH
	no_instances "suite"
}

step_baseline() {
	say "--- baseline: the same suite with no corpus at all"
	run_suite baseline none $TOTAL_WITHOUT_CORPUS
	no_instances "baseline"
}

# ---------------------------------------------------------------------------
# the run
# ---------------------------------------------------------------------------

steps=("$@")
if (( ${#steps[@]} == 1 )) && [[ ${steps[1]} == "--list" ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

[[ -x $BIN ]] || { bad "the Debug bundle is not built: $BIN"; exit 1; }
[[ -x $NPPAX ]] || { bad "tools/nppax is not built: $NPPAX"; exit 1; }

# Measuring next to a running instance proves nothing, and this harness's own cleanup
# would kill it — so refuse to start instead.
if [[ $(count_instances) != 0 ]]; then
	bad "an instance of this build tree is already running — end it first"
	exit 1
fi

rm -rf "$WORK"; mkdir -p "$WORK"
DOCK_BEFORE=$(dock_count)
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null
say "witnesses: Dock $DOCK_BEFORE of our tiles · the user's settings tree snapshotted · session.xml $(cat "$SESSION_BEFORE")"

for s in "${steps[@]}"; do
	function_name="step_$s"
	if (( ! $+functions[$function_name] )); then
		bad "no such step: $s  (try: ${ALL_STEPS[*]})"
		continue
	fi
	$function_name
done

SESS_BEFORE=$(cat "$SESSION_BEFORE")
DOCK_AFTER=$(dock_count)
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null
say ""
if diff -q "$TREE_BEFORE" "$TREE_AFTER" >/dev/null 2>&1; then
	say "user's settings tree: identical to before"
else
	bad "the user's settings tree changed:"
	diff "$TREE_BEFORE" "$TREE_AFTER" | head -12 | sed 's/^/        /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: untouched ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($SESS_BEFORE) -> ($(cat "$SESSION_AFTER"))"
fi
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"
else
	bad "the Dock went from $DOCK_BEFORE of our tiles to $DOCK_AFTER"
fi
no_instances "the end of the run"

say ""
if (( fail == 0 )); then
	say "Phase 79: OK — ${#steps[@]} step(s) green; $JOIN_STOPS stops in parity, $JOIN_GAPS unexplained, $TREE_ITEMS chrome items pinned"
else
	say "Phase 79: $fail failure(s)"
fi
exit $(( fail > 0 ))
