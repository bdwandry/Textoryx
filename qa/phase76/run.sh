#!/bin/zsh
# Phase-76 QA harness — behaviour parity, measured against goldens the reference's source
# (or an independent oracle) already answered.
#
# Phase 76 is the phase that STOPS RE-PINNING. Every phase before it proved behaviour by
# asserting a value a human typed into a source file next to the code being tested, which
# is fine for "does the port do what the port does" and useless for "does the port do what
# Notepad++ does". Here the expected values come from files in qa/phase76/golden, and each
# file says where its numbers came from:
#
#   * the reference's own source, cited by line — encodings[] and its menu chain
#     (EncodingMapper.cpp:23-73, menuCmdID.h:428-478, Notepad_plus.rc:883-987), the session
#     reader/writer pair (Parameters.cpp:3416/:4832), the UDL reader (:4353/:5143/:5180),
#     the extended-mode escape parser (FindReplaceDlg.cpp:132-253) and buildSearchFlags
#     (FindReplaceDlg.h:141);
#   * an oracle that is neither program, where one exists — Python's `codecs` for the
#     Windows and DOS code pages, Python's XML parser for session.xml and the .udl.xml
#     files, and the SCFIND_* / SCE_USER_* constants parsed out of the vendored headers
#     both programs build against;
#   * plain pins where the shared vendored engine is the authority (Scintilla's byte
#     positions, pugixml's output form).
#
# The steps
#
#   generators  the four generators agree with the reference right now. `encodings.py table`
#               re-reads encodings[], menuCmdID.h and the .rc and compares them with the
#               port's menu; `sessions.py contract` and `udl.py contract` gate the port's
#               attribute lists and GlobalMappers against the reference's, at source level;
#               `search.py check` and `encodings.py check` re-derive their tables and demand
#               no drift. A generator that fails here means the reference moved, not the port.
#   coverage    how much of Encoding ▸ Character sets the port can actually convert, and a
#               check that every code page it cannot is NAMED in README.md. An undocumented
#               gap is a bug; a documented one is a decision.
#   suite       the startup suite with the corpus: 199 / 159 / 3505. The 45 extra checks are
#               the golden tables run against the live port, and the step also hands the
#               rewritten session files to qa/phase76/sessions.py so the writer is judged
#               twice — once inside the app, once from Python.
#   baseline    the same suite WITHOUT the corpus: 3460, the number every other harness
#               pins. This is the proof that the corpus is additive: NPP_QA_P76_GOLDEN unset
#               and the Phase-76 block does nothing at all.
#   stable      regenerate every golden and require the files in qa/phase76/golden to be
#               byte-identical. A corpus nobody can re-derive is a screenshot with extra
#               steps, so re-derivability is the thing being tested here.
#
# Every launch carries NPP_QA_NO_DOCK=1 and its own -settingsDir and NPP_QA_INSTANCE_DIR.
# AGENTS.md hard constraint 8: one launch owns exactly one Dock spot, and the measured way
# to own none is the accessory policy. Hard constraint 6: the harness ends every instance it
# starts. The user's settings tree, session.xml and Dock are witnessed before and after, and
# a run that moves any of them is a failing run even if every check above passed — this phase
# makes the app read and write session files and import user defined languages, so the
# sandbox is not a formality, it is the whole difference between a test and an incident.
#
# Nothing here prints to the network, and nothing here touches the CrossOver reference.
#
# Usage:  ./run.sh                  every step (~5 min; the two suite launches are most of it)
#         ./run.sh generators suite only these steps
#         ./run.sh --list           the step names
#
# Env:   KEEP=1   leave /tmp/p76-qa in place (the sandboxes, the logs, the rewritten sessions)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
GOLDEN="$PORT/qa/phase76/golden"

OUT="$PORT/qa/phase76"
WORK=/tmp/p76-qa

# The three numbers this phase pins. 3460 is the baseline every earlier harness expects and
# must keep seeing; 3505 is that plus the 45 golden checks the corpus switches on. Phase 79
# moved both by 31: its accessibility block runs on every launch, so it belongs to the
# baseline rather than to a corpus.
# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
# they belong to the baseline rather than to a corpus, and every harness here took
# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
TOTAL_WITH_CORPUS=3505
TOTAL_WITHOUT_CORPUS=3460
TOTAL_CORE=199
TOTAL_BUFFER=159

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p76-tree-before.txt
TREE_AFTER=/tmp/p76-tree-after.txt
SESSION_BEFORE=/tmp/p76-session-before.md5
SESSION_AFTER=/tmp/p76-session-after.md5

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

ALL_STEPS=(generators coverage suite baseline stable)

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

# The user's own tree, as a witness (the same walk qa/phase73/74/75 use, for the same
# reason: the whole pipeline inside the subshell, or a broken witness reports "identical").
snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# run_suite <tag> <corpus|nocorpus> [extra env...] — one sandboxed launch, the log kept.
run_suite() {
	local tag=$1 corpus=$2; shift 2
	local cfg=$WORK/$tag-cfg inst=$WORK/$tag-inst log=$WORK/$tag.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	local -a envv=(NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst")
	[[ $corpus == corpus ]] && envv+=(NPP_QA_P76_GOLDEN="$GOLDEN" NPP_QA_P76_OUT="$WORK/rewrite")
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
	SUITE_CFG=$cfg
	if ! grep -q "NppEditorView self-test:" "${SUITE_LOG}"; then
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
	# All three totals are pinned, not just "did it say ALL". The reason is a trap this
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

step_generators() {
	say "--- generators: the corpus still says what the reference says"
	local one two
	for one in "encodings.py table" "sessions.py contract" "udl.py contract" \
	           "search.py check" "encodings.py check"; do
		set -- ${=one}
		say "    $1 $2"
		two=$(python3 "$PORT/qa/phase76/$1" "$2" 2>&1)
		if [[ $? != 0 ]]; then
			bad "generators: $1 $2 failed"
			print -u2 -- "${two}" | sed 's/^/        /'
			continue
		fi
		print -u2 -- "${two}" | grep -E "OK|note|wrote|no drift" | sed 's/^/        /'
	done
	# The corpus itself must be the committed one, not a fresh derivation.
	local w=$WORK/golden-copy
	rm -rf "$w"; mkdir -p "$w"
	cp "$GOLDEN"/* "$w"/ 2>/dev/null
	python3 "$PORT/qa/phase76/sessions.py" corpus >/dev/null 2>&1 \
		|| bad "generators: sessions.py corpus did not complete"
	python3 "$PORT/qa/phase76/udl.py" corpus >/dev/null 2>&1 \
		|| bad "generators: udl.py corpus did not complete"
	if ! diff -r -q "$w" "$GOLDEN" > /dev/null 2>&1; then
		bad "generators: regenerating the corpus changed a file in qa/phase76/golden"
		diff -r -q "$w" "$GOLDEN" 2>/dev/null | sed 's/^/        /' >&2
	else
		say "    the fixtures and tables regenerate identically (nothing here is a hand-typed number)"
	fi
	no_instances "generators"
}

step_coverage() {
	say "--- coverage: what Encoding ▸ Character sets can actually convert"
	local out
	out=$(python3 "$PORT/qa/phase76/encodings.py" coverage 2>&1) \
		|| { bad "coverage: encodings.py coverage failed"; print -u2 -- "$out" | sed 's/^/        /'; return; }
	print -u2 -- "$out" | grep -E "convertible|of the" | sed 's/^/    /'

	# Every page iconv lacks must appear in README.md as CP<n>. The day someone closes the
	# gap and forgets the README, this step says so; the day macOS gains a converter, the
	# suite's own p76 check says so first.
	local missing=0 cp
	for cp in $(print -r -- "$out" | sed -n 's/.*not convertible: *\([0-9]*\).*/\1/p'); do
		grep -q "CP$cp\b" "$OUT/README.md" || { bad "coverage: CP$cp is not convertible and is not named in README.md"; missing=1; }
	done
	[[ $missing == 0 ]] && say "    every unconvertible page is named in README.md"
	no_instances "coverage"
}

step_suite() {
	say "--- suite: the startup suite against the corpus"
	rm -rf "$WORK/rewrite"; mkdir -p "$WORK/rewrite"
	local WANT_TOTAL=$TOTAL_WITH_CORPUS
	run_suite suite corpus || { no_instances "suite"; return; }
	say "    editor suite: $TOTAL_WITH_CORPUS checks — the baseline plus the $((TOTAL_WITH_CORPUS - TOTAL_WITHOUT_CORPUS)) golden tables"

	# The writer, judged a second time from outside the app: the app wrote the three
	# rewritten session files, Python compares them with the goldens, and the {userPath}
	# placeholder resolves from the path the app itself reported.
	say "    the app's rewritten session files, judged by sessions.py:"
	python3 "$PORT/qa/phase76/sessions.py" rewrite "$WORK/rewrite" 2>&1 | sed 's/^/        /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "suite: the app's rewritten session.xml does not match the goldens"
	no_instances "suite"
}

step_baseline() {
	say "--- baseline: the same suite without the corpus"
	local WANT_TOTAL=$TOTAL_WITHOUT_CORPUS
	run_suite baseline nocorpus || { no_instances "baseline"; return; }
	say "    editor suite: $TOTAL_WITHOUT_CORPUS checks — without NPP_QA_P76_GOLDEN the Phase-76 block does nothing"
	say "    (that is the whole point of gating it on the corpus: qa/phase73's sweep and every"
	say "     earlier harness keep the number they were written against)"
	no_instances "baseline"
}

step_stable() {
	say "--- stable: every golden re-derives byte-for-byte"
	local w=$WORK/stable
	rm -rf "$w"; mkdir -p "$w"
	cp "$GOLDEN"/* "$w"/ 2>/dev/null
	python3 "$PORT/qa/phase76/encodings.py" table    > /dev/null 2>&1 || bad "stable: encodings.py table failed"
	python3 "$PORT/qa/phase76/encodings.py" goldens  > /dev/null 2>&1 || bad "stable: encodings.py goldens failed"
	python3 "$PORT/qa/phase76/sessions.py"  corpus   > /dev/null 2>&1 || bad "stable: sessions.py corpus failed"
	python3 "$PORT/qa/phase76/udl.py"       corpus   > /dev/null 2>&1 || bad "stable: udl.py corpus failed"
	python3 "$PORT/qa/phase76/search.py"    corpus   > /dev/null 2>&1 || bad "stable: search.py corpus failed"
	local n
	n=$(diff -r -q "$w" "$GOLDEN" 2>/dev/null | wc -l | tr -d ' ')
	[[ ${n:-0} == 0 ]] || { bad "stable: $n golden(s) differ from a fresh derivation"
		diff -r -q "$w" "$GOLDEN" 2>/dev/null | sed 's/^/        /' >&2; }
	[[ ${n:-0} == 0 ]] && say "    $(ls "$GOLDEN" | wc -l | tr -d ' ') corpus files, all of them re-derivable"
	no_instances "stable"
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
[[ -d $GOLDEN ]] || { say "no $GOLDEN — the corpus is part of this phase"; exit 2; }
mkdir -p "$WORK"

# The suite's own working directory is part of its contract: NppSelfTest.cpp:1009 opens the
# shipped english.xml through a path relative to the CWD and skips the four checks inside it
# when the open fails. Launching from anywhere but the port root therefore reports a green
# 195 instead of 199. Every other harness in this port is run from the root for the same
# reason; do it here too, and pin the totals above so a future relocation says so out loud.
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }
[[ -f Resources/localization/english.xml ]] \
	|| { say "no $PORT/Resources/localization/english.xml — the NppCore suite would lose 4 checks"; exit 2; }

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)  session.xml: $(md5 -q "$USERDIR_REAL/session.xml" 2>/dev/null)"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"

for s in "${STEPS[@]}"; do
	case $s in
		generators) step_generators ;;
		coverage)   step_coverage ;;
		suite)      step_suite ;;
		baseline)   step_baseline ;;
		stable)     step_stable ;;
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

[[ ${KEEP:-0} == 1 ]] && say "(KEEP=1: $WORK kept — the logs and the rewritten session.xml files)" \
	|| rm -rf "$WORK"

if [[ $fail == 0 ]]; then
	say "Phase 76: OK"
	exit 0
fi
say "Phase 76: $fail problem(s)"
exit 1
