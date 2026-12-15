#!/bin/zsh
# Phase-77 QA harness — performance: measured, budgeted, and attributed to whoever owns it.
#
# Phase 77 is the performance pass, and a performance pass has a particular way of going
# wrong: a number goes up, someone "fixes" it, and the fix either changes behaviour the
# reference defines or touches code the port is not allowed to touch. So this harness spends
# as much effort on WHERE a cost lives as on how big it is:
#
#   contract   the large-file subsystem, expression by expression, reference source vs port
#              source (qa/phase77/largefile.py, 30 expressions: the threshold read and
#              write, the `fileSize >= threshold` decision, the SC_DOCUMENTOPTION_STYLES_NONE
#              document, the 2GB allocation request, the four allow* predicates, and the four
#              places a large file is refused a backup). Where the only authority for a
#              behaviour is "what the reference's code says", the honest test is whether the
#              two texts still agree — and a probe that matches NEITHER file fails, so a
#              refactor cannot retire a check in silence.
#   hotpaths   the vendored engines, tree by tree, by digest (Scintilla 74 + headers 11 +
#              Lexilla 158 + Boost regex 4 files, all byte-identical to the reference's own
#              copies), and the port's own hot paths against the reference's (the 128 KiB+4
#              chunked reader, the function-list zone parser). This is what lets the phase
#              say "this cost is Notepad++'s" instead of "the port is slow".
#   fixtures   every measured file, regenerated from a fixed seed and required to hash to
#              what golden/fixtures.tsv says. A benchmark whose input moved is a different
#              benchmark.
#   largefile  golden/largefile.tsv re-derived from the reference's expressions and required
#              byte-identical — including the comparison operator, which the generator READS
#              out of Buffer.cpp rather than remembering.
#   suite      the startup suite with both corpora: 199 / 159 / 3559. The 54 checks this
#              phase adds run the port against those derived tables on real files: the six
#              thresholds in bytes, the five sizes around the threshold through
#              Buffer::isLargeFile(), all 32 rows of the four feature predicates, the
#              no-styling document option, word wrap turned off, Normal Text kept, and a save
#              that writes no backup while the same save on a small file writes one.
#   p77only    the suite with only this phase's corpus: 3514. Additive, and independent of
#              Phase 76's tables.
#   baseline   the suite with no corpus at all: 3460, the number every earlier harness pins.
#   perf       the Release bundle, measured and held to golden/budget.tsv. Startup, the 1 MB
#              to 64 MB sweep, 2 000 000 lines, 32 MB in one line, 32 MB in 32 KB lines,
#              UTF-8, CP1252, and session restore from 25 to 400 tabs. The budgets are mostly
#              RATIOS on purpose — absolute times move with the machine, shape does not.
#              Skipped, loudly, if the Release bundle has not been built.
#
# Every launch carries NPP_QA_NO_DOCK=1 and its own -settingsDir and NPP_QA_INSTANCE_DIR.
# AGENTS.md hard constraint 8: one launch owns exactly one Dock spot, and the measured way to
# own none is the accessory policy. Hard constraint 6: the harness ends every instance it
# starts. The user's settings tree, session.xml and Dock are witnessed before and after, and a
# run that moves any of them is a failing run even if every check above passed: this phase
# makes the app load real files, take real backups and rewrite config.xml, so the sandbox is
# not a formality — it is the whole difference between a test and an incident.
#
# Nothing here prints to the network, and nothing here touches the CrossOver reference. Wine
# is never timed: a second notepad++.exe would steal focus and add windows to the user's
# screen, and its numbers would not be the authority anyway — the reference's SOURCE is.
#
# Usage:  ./run.sh                    every step (~10 min; perf is most of it)
#         ./run.sh contract suite     only these steps
#         ./run.sh --list             the step names
#
# Env:   KEEP=1      leave /tmp/p77-qa in place (the sandboxes, the logs, the measured TSV)
#        P77_PERF=0  skip the perf step (the rest of the phase does not need a Release build)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
RELEASE="$PORT/build/Products/Release/Textoryx.app/Contents/MacOS/Textoryx"
GOLDEN="$PORT/qa/phase77/golden"
GOLDEN76="$PORT/qa/phase76/golden"

OUT="$PORT/qa/phase77"
WORK=/tmp/p77-qa

# The four numbers this phase pins. 3460 is the baseline every earlier harness expects and
# must keep seeing; 3514 is that plus this phase's 54 golden checks; 3559 adds Phase 76's 45
# back on top, which is what a full-corpus run reports. All three are 31 higher than the
# numbers this phase first pinned: Phase 79's accessibility block runs on every launch.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITH_BOTH=3559
TOTAL_WITH_P77=3514
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p77-tree-before.txt
TREE_AFTER=/tmp/p77-tree-after.txt
SESSION_BEFORE=/tmp/p77-session-before.md5
SESSION_AFTER=/tmp/p77-session-after.md5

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

ALL_STEPS=(contract hotpaths fixtures largefile suite p77only baseline perf)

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

# no_instances <what> — hard constraint 6, after every step.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# qa_end <pid> — SIGTERM first (a clean exit tells LaunchServices the app is done, which is
# what takes its Dock entry back), SIGKILL only for a process that ignores it.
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

# The user's own tree, as a witness (the same walk qa/phase73/74/75/76 use, for the same
# reason: the whole pipeline inside the subshell, or a broken witness reports "identical").
snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# run_suite <tag> <corpus-set> — one sandboxed launch, the log kept, all three totals pinned.
# corpus-set: both | p77 | nocorpus.
run_suite() {
	local tag=$1 which=$2
	local cfg=$WORK/$tag-cfg inst=$WORK/$tag-inst log=$WORK/$tag.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	local -a envv=(NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst")
	[[ $which == both || $which == p77 ]] && envv+=(NPP_QA_P77_GOLDEN="$GOLDEN")
	[[ $which == both ]] && envv+=(NPP_QA_P76_GOLDEN="$GOLDEN76" NPP_QA_P76_OUT="$WORK/rewrite")
	env "${envv[@]}" "$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$log" 2>&1 &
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
	SUITE_LOG=$log
	if ! grep -q "NppEditorView self-test:" "$log"; then
		bad "$tag: the suite never finished — the process $how, before the third "
			"summary"
		cp "$log" "$OUT/$tag-died.log" 2>/dev/null
		# The last lines that are NOT the key-equivalent noise, which is what a tail of
		# this log otherwise shows, and how many instances are alive right now.
		grep -v "NSEventModifierFlagFunction" "$log" | tail -6 | sed 's/^/        /' >&2
		say "    (the whole log is kept at $OUT/$tag-died.log: $(wc -l < "$log" | tr -d ' ') line(s), $(pgrep -f "$PORT_PATTERN" | wc -l | tr -d ' ') instance(s) of this build alive)"
		return 1
	fi
	local line got want
	# All three totals are pinned, not just "did it say ALL". The reason is a trap an earlier
	# harness fell into while it was being written: NppSelfTest reads the shipped
	# Resources/localization/english.xml through a path RELATIVE TO THE WORKING DIRECTORY
	# (NppSelfTest.cpp:1009, and its `if (f)` skips the four checks inside when the file is
	# not there), so a harness that launches the binary from anywhere but the port root
	# reports "ALL 195 checks passed" — a green run that quietly lost four checks. Pinning
	# the number turns that into a failure; the `cd` below is what keeps it green.
	for line in "NppCore self-test|$TOTAL_CORE" "NppBuffer self-test|$TOTAL_BUFFER" \
	           "NppEditorView self-test|$WANT_TOTAL"; do
		got=$(grep "${line%%|*}:" "$SUITE_LOG" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		want=${line##*|}
		[[ -n $got ]] || { bad "$tag: no '${line%%|*}:' line in $log"; continue; }
		[[ $got == *"ALL $want checks"* ]] \
			|| bad "$tag: ${line%%|*} answered '$got', not the pinned $want"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$SUITE_LOG")
	[[ ${n:-0} == 0 ]] || { bad "$tag: $n FAIL line(s)"; grep "FAIL:" "$SUITE_LOG" | head -4 | sed 's/^/        /' >&2; }
	return 0
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_contract() {
	say "--- contract: the large-file subsystem, reference source vs port source"
	local out
	out=$(python3 "$PORT/qa/phase77/largefile.py" contract 2>&1)
	if [[ $? != 0 ]]; then
		bad "contract: largefile.py contract failed"
		print -u2 -- "$out" | sed 's/^/        /'
		return
	fi
	print -u2 -- "$out" | sed 's/^/    /'
	no_instances "contract"
}

step_hotpaths() {
	say "--- hotpaths: which costs the port owns, and which it inherited"
	local out
	out=$(python3 "$PORT/qa/phase77/hotpaths.py" report 2>&1)
	if [[ $? != 0 ]]; then
		bad "hotpaths: hotpaths.py report failed"
		print -u2 -- "$out" | sed 's/^/        /'
		return
	fi
	print -u2 -- "$out" | grep -E "IDENTICAL|DIFFERS|OK|GONE|MISSING|DRIFT|REVIEW" | sed 's/^/    /'
	# The engine trees being byte-identical is the load-bearing fact of this phase: every
	# engine-side cost in the report is Notepad++'s own. If a vendored tree ever drifts, the
	# phase must stop claiming that, so the count is pinned here as well as printed.
	local n=$(print -r -- "$out" | grep -c "IDENTICAL")
	[[ $n == 6 ]] || bad "hotpaths: $n of 6 vendored engine trees match the reference's copies — the phase's attribution depends on all 6"
	no_instances "hotpaths"
}

step_fixtures() {
	say "--- fixtures: regenerate every measured file and re-hash it"
	local out
	out=$(python3 "$PORT/qa/phase77/fixtures.py" reproduce "$WORK/fixtures" 2>&1)
	if [[ $? != 0 ]]; then
		bad "fixtures: the regenerated set does not match golden/fixtures.tsv"
		print -u2 -- "$out" | sed 's/^/        /'
		return
	fi
	print -u2 -- "$out" | grep -E "OK|DRIFT|MISSING" | sed 's/^/    /'
	local n=$(ls "$WORK/fixtures" 2>/dev/null | wc -l | tr -d ' ')
	[[ $n == 9 ]] || bad "fixtures: $n files in the regenerated set, expected 9"
	say "    $(du -sh "$WORK/fixtures" 2>/dev/null | cut -f1) of fixtures, every digest exactly what the manifest says"
	no_instances "fixtures"
}

step_largefile() {
	say "--- largefile: the derived tables, re-derived"
	local w=$WORK/largefile
	rm -rf "$w"; mkdir -p "$w"
	python3 "$PORT/qa/phase77/largefile.py" goldens "$w/largefile.tsv" 2>&1 | sed 's/^/    /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "largefile: largefile.py goldens failed"
	if [[ -f "$w/largefile.tsv" ]] && ! cmp -s "$w/largefile.tsv" "$GOLDEN/largefile.tsv"; then
		bad "largefile: a fresh derivation differs from qa/phase77/golden/largefile.tsv"
		diff "$w/largefile.tsv" "$GOLDEN/largefile.tsv" 2>/dev/null | head -12 | sed 's/^/        /' >&2
	else
		say "    golden/largefile.tsv is exactly what the reference's expressions say today"
	fi
	# The operator is the whole argument of this table, so say it out loud.
	local op=$(grep -o 'isLargeFile = fileSize [>=]*' "$PORT/NppCore/src/Buffer.cpp" | head -1 | awk '{print $4}')
	say "    the detection operator, read out of the port's Buffer.cpp: '$op'"
	[[ $op == ">=" ]] || bad "largefile: the port's detection operator is '$op', the table was derived for '>='"
	# And the budgets must still describe the metrics the harness computes.
	python3 "$PORT/qa/phase77/perf.py" budget "$WORK/never-measured.tsv" 2>&1 | grep -q "missing" \
		&& say "    perf.py refuses to grade a run it has not measured (no silent pass)"
	no_instances "largefile"
}

step_suite() {
	say "--- suite: both corpora (Phase 76's tables + this phase's)"
	local WANT_TOTAL=$TOTAL_WITH_BOTH
	run_suite suite both || { no_instances "suite"; return; }
	say "    editor suite: $TOTAL_WITH_BOTH = $TOTAL_WITHOUT_CORPUS baseline + 45 (p76) + 54 (p77)"
	no_instances "suite"
}

step_p77only() {
	say "--- p77only: this phase's corpus alone"
	local WANT_TOTAL=$TOTAL_WITH_P77
	run_suite p77only p77 || { no_instances "p77only"; return; }
	say "    editor suite: $TOTAL_WITH_P77 — the 54 checks are this phase's, and they need nothing from p76"
	no_instances "p77only"
}

step_baseline() {
	say "--- baseline: the same suite with no corpus at all"
	local WANT_TOTAL=$TOTAL_WITHOUT_CORPUS
	run_suite baseline nocorpus || { no_instances "baseline"; return; }
	say "    editor suite: $TOTAL_WITHOUT_CORPUS checks — without NPP_QA_P77_GOLDEN the Phase-77 block does nothing"
	say "    (that is the whole point of gating it on the corpus: qa/phase73's sweep and every"
	say "     earlier harness keep the number they were written against)"
	no_instances "baseline"
}

step_perf() {
	say "--- perf: the Release bundle, measured and held to golden/budget.tsv"
	if [[ ${P77_PERF:-1} == 0 ]]; then
		say "    skipped (P77_PERF=0)"
		return
	fi
	[[ -x $RELEASE ]] || { bad "perf: no $RELEASE — build it with -configuration Release (the project builds products into build/Products)"; return; }
	local out
	# The fixtures the perf matrix measures are the ones this step just regenerated, and the
	# same digests the `fixtures` step proved.
	out=$(NPP_QA_P77_FX="$WORK/fixtures" NPP_QA_P77_WORK="$WORK/perf" \
		python3 "$PORT/qa/phase77/perf.py" measure --rounds ${P77_ROUNDS:-3} "$WORK/measured.tsv" 2>&1)
	if [[ $? != 0 ]]; then
		bad "perf: the measurement run did not complete"
		print -u2 -- "$out" | tail -12 | sed 's/^/        /'
		no_instances "perf"
		return
	fi
	print -u2 -- "$out" | grep -E "^  [a-z(]" | sed 's/^/    /'
	out=$(python3 "$PORT/qa/phase77/perf.py" budget "$WORK/measured.tsv" 2>&1)
	if [[ $? != 0 ]]; then
		bad "perf: this run does not hold the budgets in golden/budget.tsv"
		print -u2 -- "$out" | grep -E "OVER|FAIL|NOTE" | sed 's/^/        /'
	else
		print -u2 -- "$out" | grep -E "OK|NOTE" | sed 's/^/    /'
	fi
	no_instances "perf"
}

# ---------------------------------------------------------------------------
# the driver
# ---------------------------------------------------------------------------

if [[ ${1:-} == --list ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi

STEPS=("${@:-}")
[[ ${#STEPS[@]} == 0 || -z ${STEPS[1]} ]] && STEPS=("$ALL_STEPS[@]")
for s in "${STEPS[@]}"; do
	[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || { say "unknown step '$s'; known: ${ALL_STEPS[*]}"; exit 2; }
done

[[ -x $BIN ]] || { say "no $BIN — build the Textoryx scheme first"; exit 2; }
[[ -d $GOLDEN ]] || { say "no $GOLDEN — the goldens are part of this phase"; exit 2; }
mkdir -p "$WORK"

# The suite's own working directory is part of its contract: NppSelfTest.cpp:1009 opens the
# shipped english.xml through a path relative to the CWD and skips the four checks inside it
# when the open fails. Launching from anywhere but the port root therefore reports a green
# 195 instead of 199. Every other harness in this port is run from the root for the same
# reason; do it here too, and pin the totals above so a future relocation says so out loud.
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }
[[ -f Resources/localization/english.xml ]] \
	|| { say "no $PORT/Resources/localization/english.xml — the NppCore suite would lose 4 checks"; exit 2; }

# The perf harness measures the Release bundle and kills its own launches; neither is safe to
# do next to something already running from this build tree.
[[ $(count_instances) == 0 ]] || { say "quit the running port instance(s) first — measuring next to them proves nothing"; exit 2; }

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)  session.xml: $(md5 -q "$USERDIR_REAL/session.xml" 2>/dev/null)"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"

for s in "${STEPS[@]}"; do
	case $s in
		contract)  step_contract ;;
		hotpaths)  step_hotpaths ;;
		fixtures)  step_fixtures ;;
		largefile) step_largefile ;;
		suite)     step_suite ;;
		p77only)   step_p77only ;;
		baseline)  step_baseline ;;
		perf)      step_perf ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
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
	bad "the run changed the user's settings tree"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | head -20 | sed 's/^/        /' >&2
fi

if diff -u "$SESSION_BEFORE" "$SESSION_AFTER" > /dev/null; then
	say "user's session.xml: untouched"
else
	bad "the run touched the user's session.xml"
fi

DOCK_AFTER=$(dock_count)
if [[ $DOCK_AFTER == $DOCK_BEFORE ]]; then
	say "Dock: $DOCK_AFTER of our tiles, unchanged"
else
	bad "our tiles went from $DOCK_BEFORE to $DOCK_AFTER — a launch made a tile"
fi

[[ $(count_instances) == 0 ]] || { bad "$(count_instances) instance(s) still running at the end"; pkill -9 -f "$PORT_PATTERN" 2>/dev/null; }

[[ ${KEEP:-0} == 1 ]] && say "(KEEP=1: $WORK kept — the logs, the fixtures and the measured TSV)" \
	|| rm -rf "$WORK"

if [[ $fail == 0 ]]; then
	say "Phase 77: OK"
	exit 0
fi
say "Phase 77: $fail problem(s)"
exit 1
