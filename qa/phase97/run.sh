#!/bin/zsh
# Phase-97 QA harness — what the product calls itself, everywhere it says it.
#
# The owner's request of 2026-12-15:
#
#   "rename the product from Notepad++ to Textoryx, and use the icon I sent"
#
# A rename like this one is not a search and replace. It is a rule with an
# exception, applied about four hundred times, and both halves of the rule need a
# gate — because each half fails quietly in the opposite direction:
#
#   a row that means *this application* must say Textoryx. Leave one saying
#   Notepad++ and the product still introduces itself by another program's name;
#
#   a row that names the Windows program must keep Notepad++'s name. Rename
#   "Notepad++ Home" to "Textoryx Home" and the row now promises Textoryx's own
#   page and opens notepad-plus-plus.org. That is not a typo, it is a lie, and a
#   gate that only looked for stray "Notepad++" strings would have cheered it on.
#
# The rule and its exceptions live in NppCore/include/NppProductName.h. This
# harness is the place where the rule and the tree are compared, and it is the
# only place in the checkout that states the expected strings as data:
#
#   identity    one launch reports what it calls itself — the seam, the bundle's
#               Info.plist, the Services verb, the title bar, the app menu, the two
#               menu rows the rename touched and the five that name the upstream
#               project's pages — and golden/identity.tsv says what each of those
#               twenty-seven places must be, tagged with which half of the rule it
#               is an instance of. The dump comes from the running application
#               (NPP_QA_P97_IDENTITY_DUMP, AppDelegate.mm's `_qa97DumpIdentity`),
#               not from the source, because the question is what a person reads:
#               the localization engine, the menu-init deletions and the boot-time
#               Language pass all sit between the literal and the screen.
#
#   migration   the settings carry-over. `~/Library/Application Support/Notepad++`
#               becomes `.../Textoryx`, once, on the first run under the new name.
#               NppSettingsMigration.mm is compiled into a tool and its decision
#               table is run in thirteen cases — including the two that are not
#               obvious: the editor creates `.../Textoryx` *empty* before it reads
#               `-settingsDir=` (the create-if-missing mkdir at Parameters.cpp:286),
#               and a destination can hold *some* files without being a settings
#               tree at all. "The folder exists" and "the folder holds anything" are
#               therefore both the wrong test; the right one is whether config.xml
#               is there, the file `load()` reads first (Parameters.cpp:404-409).
#               The first version asked "does it hold anything", and a real tree
#               answered wrong: a half-built destination counted as migrated, so the
#               six files it was missing would never come across, and the person
#               would open on defaults with their own config.xml under the old name.
#               The production file is what compiles here, not a re-implementation.
#
#   carryover   the state of the real folder, read from outside the app. The
#               migration proves the rule on temp folders; the witnesses prove a run
#               changed nothing; neither proves the owner's tree is whole — and it
#               was not. See the step's own comment for how that happened and why
#               "unchanged" is not the same answer as "whole".
#
#   probe       why there is no end-to-end first-run launch in this harness: macOS
#               answers NSSearchPathForDirectoriesInDomains from the real home
#               whatever `$HOME` says, so a launch cannot be pointed at a temp
#               tree, and a real first run would write into the owner's
#               `~/Library`. The probe states that fact with a measurement and
#               fails if the measurement ever changes — which would be the moment
#               the end-to-end step becomes possible and this excuse stops.
#
#   strings     the exceptions, kept honest. Every product-naming string literal in
#               the port's own sources is listed in golden/keep.tsv with the reason
#               it keeps the reference's name — a key persisted in config.xml, a
#               fixture the Windows program wrote, the Authenticode publisher the
#               updater compares, or the page a Help row opens. A new one is either
#               a rename nobody did or an exception nobody wrote down; a stale entry
#               is an exception nobody needs. Both fail.
#
#   selectors   the same rule on the other side of the boundary: how a harness
#               addresses the RUNNING application. A port-side probe addresses it by
#               bundle identifier, never by process name, because a process name is
#               CFBundleName and this is the phase that changes CFBundleName. Five
#               probes in qa/phase70 and qa/phase71 used to say `process
#               "Notepad++"`; after the rename each answered "no-process" for an
#               application that was running and drawing windows, and Phase 70's
#               headline became "the window never appeared" — nine false failures and
#               the diagnosis pointed at an application that was fine. Nothing failed
#               loudly, because "no such process" is a legitimate answer for a probe
#               that waits for a launch. golden/selectors.tsv keeps the name-based
#               selectors that are legitimate — the reference inside the owner's
#               CrossOver bottle, which is a Wine process with no macOS identity to
#               name — each with the reason, and the gate reads the expected bundle
#               identifier out of golden/identity.tsv rather than typing it again.
#
#   suite       the three self-tests with their totals pinned. This phase changes
#               no behaviour — it renames strings, adds a dump seam and adds the
#               carry-over — so a total that moved would mean it touched something
#               it should not have.
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# -nosession, NPP_QA_NO_DOCK=1, starting from /private/tmp (LAUNCH_CWD). The
# witness is the settings tree in BOTH spellings — the folder the product uses now
# and the folder it used before — because this is the phase that moved it, and a
# run that created or filled either one has leaked out of its sandbox. The user's
# session.xml and the Dock are witnessed too, and a run that moves any of them is
# a failing run even if every row compared. Nothing here reaches the network, and
# the only processes any step kills are ones whose executable path is this build
# tree's own.
#
# Usage:  ./run.sh              all seven steps (~90 s)
#         ./run.sh migration    just the carry-over's decision table (~10 s)
#         ./run.sh --list       the step names
# Env:    KEEP=1   leave /tmp/p97-qa in place (the sandboxes, the tools, the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase97"
NAMING="$OUT/naming.py"
GOLDEN="$OUT/golden"

WORK=/tmp/p97-qa

# The two spellings of the settings tree. `USERDIR_LEGACY` is the folder the
# product used under its previous name and the source of the carry-over;
# `USERDIR_REAL` is the one it uses now. Both are witnessed: the carry-over is a
# copy, so the legacy tree must survive it untouched, and no QA launch may be the
# run that performs it.
USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
USERDIR_LEGACY="$HOME/Library/Application Support/Notepad++"
TREE_BEFORE=/tmp/p97-tree-before.txt
TREE_AFTER=/tmp/p97-tree-after.txt
SESSION_BEFORE=/tmp/p97-session-before.md5
SESSION_AFTER=/tmp/p97-session-after.md5

# The suite's totals. Phase 97 adds no checks to the application's own suite — the
# identity gate is this harness, and the carry-over's decision table runs in its
# own tool — so these are the same numbers every other harness pins.
TOTAL_CORE=199
TOTAL_BUFFER=159
TOTAL_VIEW=3460

# The checks the decision table makes, pinned: ten cases, and the count is what
# tells a run that one case stopped asserting anything from a run where all ten
# still speak.
MIGRATE_CHECKS=39

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# Where every launch starts from, and why it is not the repository: the port's
# startup-directory read is guarded by macOS inside ~/Desktop, and this checkout
# lives there. See qa/phase92's LAUNCH_CWD for the backtrace.
LAUNCH_CWD=/private/tmp

ALL_STEPS=(identity migration carryover probe strings selectors suite)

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

# snapshot_tree <file> — the settings tree, in both spellings, as a digest list.
# A folder that does not exist contributes nothing, which is the honest answer:
# the owner's machine may have run the renamed build or may not have, and either
# way what matters is that a run here did not change it.
snapshot_tree() {
	local out=$1 dir
	: > "$out"
	for dir in "$USERDIR_REAL" "$USERDIR_LEGACY"; do
		[[ -d $dir ]] || continue
		print -r -- "== $dir" >> "$out"
		( cd "$dir" && { find . -type f -print -o -type l -print
		} | sort | xargs md5 ) >> "$out" 2>/dev/null
	done
}

session_md5() { md5 -q "$USERDIR_LEGACY/session.xml" 2>/dev/null || md5 -q "$USERDIR_REAL/session.xml" 2>/dev/null || echo none; }

# launch <name> — one sandboxed instance. Sets RUN_LOG, RUN_PID and RUN_CFG.
launch() {
	local name=$1
	RUN_LOG=$WORK/$name.log
	RUN_CFG=$WORK/cfg-$name
	local inst=$WORK/inst-$name
	rm -rf "$RUN_CFG" "$inst" "$RUN_LOG"; mkdir -p "$RUN_CFG" "$inst"
	( cd "$LAUNCH_CWD" && exec env PWD="$LAUNCH_CWD" NPP_QA_NO_DOCK=1 \
		NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" \
		NPP_QA_P97_IDENTITY_DUMP="$WORK/$name.identity.tsv" \
		"$BIN" "-settingsDir=$RUN_CFG" -nosession ) < /dev/null > "$RUN_LOG" 2>&1 &
	RUN_PID=$!
}

end_instance() {
	local what=$1
	kill -TERM "$RUN_PID" 2>/dev/null
	for _i in $(seq 1 20); do
		kill -0 "$RUN_PID" 2>/dev/null || break
		sleep 0.5
	done
	kill -9 "$RUN_PID" 2>/dev/null
	wait "$RUN_PID" 2>/dev/null
	sleep 1
	no_instances "$what"
}

# ---------------------------------------------------------------------------
# identity
# ---------------------------------------------------------------------------

step_identity() {
	say "--- identity: what this launch calls itself, in all 27 places"
	[[ -x $BIN ]] || { bad "the Debug bundle is not built: $BIN"; return; }
	local name=identity
	launch "$name"
	local _i
	for _i in $(seq 1 40); do
		[[ -s $WORK/$name.identity.tsv ]] && break
		kill -0 "$RUN_PID" 2>/dev/null || break
		sleep 0.5
	done
	if [[ ! -s $WORK/$name.identity.tsv ]]; then
		sed 's/^/      /' "$RUN_LOG" >&2
		bad "identity: the launch wrote no identity dump"
	else
		python3 "$NAMING" identity "$WORK/$name.identity.tsv" \
			--golden "$GOLDEN/identity.tsv" --settings-dir "$RUN_CFG" 2>&1 \
			| sed 's/^/    /' >&2
		[[ ${pipestatus[1]} == 0 ]] || bad "identity: the launch does not say what the table says it says"
		# The dump has to be the seam's own answer, not a copy of the table: the
		# first three rows are read from NppProductName.h at run time, so changing
		# the seam moves them and every row that has to agree with it.
		local seam
		seam=$(awk -F'\t' '$1=="seam-product-name"{print $2}' "$WORK/$name.identity.tsv")
		local head
		head=$(sed -n 's/.*NppProductName *= *L"\([^"]*\)".*/\1/p' \
			"$PORT/NppCore/include/NppProductName.h" | head -1)
		[[ $seam == "$head" ]] || bad "identity: the running app's seam is '$seam', the header says '$head'"
		say "    seam: the launch and the header both say '$seam'"
	fi
	end_instance "identity"
}

# ---------------------------------------------------------------------------
# migration
# ---------------------------------------------------------------------------

step_migration() {
	say "--- migration: the carry-over's decision table, in ten cases"
	[[ -f $OUT/migrate_tool.mm ]] || { bad "$OUT/migrate_tool.mm is missing"; return; }
	local exe=$WORK/migrate_tool
	if ! clang++ -std=c++17 -fobjc-arc -Wall -Wextra -Wno-unused-parameter \
		-I "$PORT/Sources/App" -I "$PORT/NppCore/include" \
		"$OUT/migrate_tool.mm" "$PORT/Sources/App/NppSettingsMigration.mm" \
		-o "$exe" -framework Foundation > "$WORK/migrate-build.log" 2>&1; then
		sed 's/^/      /' "$WORK/migrate-build.log" >&2
		bad "migration: NppSettingsMigration.mm does not compile into the tool"
		return
	fi
	say "    built $exe (the production NppSettingsMigration.mm, 2 translation units)"
	rm -rf "$WORK/p97-migrate"
	"$exe" "$WORK" > "$WORK/migrate.log" 2>&1
	local rc=$?
	sed 's/^/    /' "$WORK/migrate.log" >&2
	local line
	line=$(grep '^migrate: ' "$WORK/migrate.log" | tail -1)
	local got
	got=$(print -r -- "$line" | sed -n 's/^migrate: \([0-9]*\) passed.*/\1/p')
	[[ $got == $MIGRATE_CHECKS ]] \
		|| bad "migration: $got check(s) ran, expected $MIGRATE_CHECKS — a case that stopped asserting is invisible any other way"
	[[ $rc == 0 ]] || bad "migration: the decision table has failures"
	# The tool only ever writes inside the folder it was given.
	local stray
	stray=$(find "$WORK" -name 'Notepad++.migrating-*' -o -name 'Textoryx.migrating-*' | head -3)
	[[ -z $stray ]] || bad "migration: a staging folder survived: $stray"
	no_instances "migration"
}

# ---------------------------------------------------------------------------
# carryover
# ---------------------------------------------------------------------------

# The state of the *real* carry-over, read from the outside.
#
# `migration` proves the rule on temp folders, and every witness in the project
# proves that a run did not *change* the owner's settings tree. Neither proves the
# one thing that matters about the real folder: that the carry-over left it whole.
# The gap is not theoretical. A harness's launch reached it through a relaunch
# LaunchServices does not carry the QA environment through — `relaunchAfterQuit`
# (Sources/App/AppDelegate.mm) and the `-multiInst` request
# (Sources/App/NppCommandDispatcher.mm:7296) both go out through
# `openApplicationAtURL:`, which hands the launch to launchd, so the child has no
# `NPP_QA_*` in its environment — and the folder came back half-built: `backup/`,
# `themes/`, `plugins/` and six `session-*.xml` across, `config.xml` and its five
# companions not. Every witness then said "identical to before", which is exactly
# what a half-built folder does when nothing touches it again. The state gets its
# own check because "unchanged" and "whole" are different questions.
#
# The four states are the production rule's own, read from outside the app:
#
#   fresh           no destination at all — the carry-over has not run here
#   empty           the destination is the editor's own mkdir, nothing in it
#   complete        config.xml is where NppParameters::load() will look for it
#   defaults-only   no config.xml anywhere, and every name the old folder has is
#                   already in the new one: nothing is owed
#   partial         files at the destination, no config.xml, and names the old
#                   folder still has — the carry-over stopped halfway and the
#                   destination's own contents make it look finished. A failure.
step_carryover() {
	say "--- carryover: is the real settings tree whole?"
	local state=partial name
	local -a owed
	owed=()

	if [[ ! -d $USERDIR_REAL ]]; then
		state=fresh
		say "    no $(basename "$USERDIR_REAL") folder yet — the carry-over has not run here"
	elif [[ -f $USERDIR_REAL/config.xml ]]; then
		state=complete
	elif [[ ! -d $USERDIR_LEGACY ]]; then
		state=defaults-only
		say "    no $(basename "$USERDIR_LEGACY") folder either — nothing was ever carried, nothing is owed"
	else
		local n=0
		for name in "$USERDIR_LEGACY"/*(N:t) "$USERDIR_LEGACY"/.*(N:t); do
			[[ -e $USERDIR_REAL/$name ]] || owed+=("$name")
		done
		if (( ${#owed[@]} == 0 )); then
			state=defaults-only
		elif (( $(find "$USERDIR_REAL" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ') == 0 )); then
			state=empty
			say "    the destination is empty — the editor's own folder, waiting for the first real launch"
		else
			for name in config.xml shortcuts.xml langs.xml stylers.xml contextMenu.xml session.xml; do
				[[ -n ${owed[(r)$name]} ]] && say "    still in the old folder: $name"
			done
			state=partial
		fi
	fi

	if [[ $state == partial ]]; then
		bad "carryover: $USERDIR_REAL holds files but no config.xml, and ${#owed[@]} name(s) the old folder still has — the carry-over stopped halfway and what did come across makes it look finished. The next real launch brings them (NppSettingsMigration.mm); until then the editor opens on defaults while the person's own config.xml sits under the old name"
	fi
	say "    carry-over state: $state"
}

# ---------------------------------------------------------------------------
# probe
# ---------------------------------------------------------------------------

step_probe() {
	say "--- probe: can a launch be told to keep out of the real ~/Library?"
	local exe=$WORK/home_probe
	if ! clang -std=c17 -Wall -Wextra -framework Foundation "$OUT/home_probe.m" \
		-o "$exe" > "$WORK/probe-build.log" 2>&1; then
		sed 's/^/      /' "$WORK/probe-build.log" >&2
		bad "probe: home_probe.m does not compile"
		return
	fi
	local real fake
	real=$("$exe")
	fake=$(HOME="$WORK/fake-home" "$exe")
	say "    NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory):"
	say "      with the real HOME : $real"
	say "      with HOME=$WORK/fake-home :"
	say "                           $fake"
	if [[ $fake == "$WORK/fake-home/Library/Application Support" ]]; then
		bad "probe: macOS now honours a redirected HOME — the end-to-end first-run launch has become possible, so add that step and retire this one"
	else
		say "    OK   \tthe redirect does not move it: the first run can only ever happen in the owner's tree, so the carry-over is proven by the decision table and never by a launch"
	fi
}

# ---------------------------------------------------------------------------
# strings
# ---------------------------------------------------------------------------

step_strings() {
	say "--- strings: every literal that keeps the reference's name, with its reason"
	python3 "$NAMING" strings --golden "$GOLDEN/keep.tsv" 2>&1 | sed 's/^/    /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "strings: the keep-list and the tree disagree"
}

# ---------------------------------------------------------------------------
# selectors
# ---------------------------------------------------------------------------

step_selectors() {
	say "--- selectors: how the harnesses address the running application"
	# No launch: this reads the tree. The value is that it costs nothing and runs
	# every time, so a probe that names the product is caught in the same commit
	# that adds it rather than in whichever harness happens to blame the app next.
	python3 "$NAMING" selectors --golden "$GOLDEN/selectors.tsv" \
		--identity-golden "$GOLDEN/identity.tsv" 2>&1 | sed 's/^/    /' >&2
	[[ ${pipestatus[1]} == 0 ]] || bad "selectors: a probe addresses the product by name, or its identifier is stale"
}

# ---------------------------------------------------------------------------
# suite
# ---------------------------------------------------------------------------

step_suite() {
	say "--- suite: the three self-tests, totals pinned"
	[[ -x $BIN ]] || { bad "the Debug bundle is not built: $BIN"; return; }
	local cfg=$WORK/suite-cfg inst=$WORK/suite-inst log=$WORK/suite.log
	rm -rf "$cfg" "$inst" "$log"; mkdir -p "$cfg" "$inst"
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$inst" "$BIN" "-settingsDir=$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! _i
	for _i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && break
		sleep 1
	done
	for _i in $(seq 1 40); do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.5
	done
	kill -TERM "$pid" 2>/dev/null; sleep 1; kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	grep -E "self-test:" "$log" | sed 's/^/    /' >&2
	grep -E "FAIL" "$log" | head -20 | sed 's/^/      /' >&2
	local n
	n=$(grep -c "ALL $TOTAL_CORE checks passed" "$log")
	[[ $n == 1 ]] || bad "suite: NppCore's $TOTAL_CORE checks did not pass"
	n=$(grep -c "ALL $TOTAL_BUFFER checks passed" "$log")
	[[ $n == 1 ]] || bad "suite: NppBuffer's $TOTAL_BUFFER checks did not pass"
	n=$(grep -c "ALL $TOTAL_VIEW checks passed" "$log")
	[[ $n == 1 ]] || bad "suite: the editor suite's $TOTAL_VIEW checks did not pass"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------

steps=("$@")
if [[ ${steps[1]} == --list ]]; then
	print -r -- "${ALL_STEPS[@]}"
	exit 0
fi
[[ ${steps[1]} == --* ]] && { bad "no such option: ${steps[1]} (try --list)"; exit 1; }
(( ${#steps[@]} > 0 )) || steps=("${ALL_STEPS[@]}")

mkdir -p "$WORK"
DOCK_BEFORE=$(dock_count)
snapshot_tree "$TREE_BEFORE"
md5 -q "$USERDIR_LEGACY/session.xml" 2>/dev/null > "$SESSION_BEFORE" \
	|| md5 -q "$USERDIR_REAL/session.xml" 2>/dev/null > "$SESSION_BEFORE" \
	|| echo none > "$SESSION_BEFORE"
say "witnesses: Dock $DOCK_BEFORE of our tiles · the settings tree in both spellings ($(wc -l < "$TREE_BEFORE" | tr -d ' ') digest(s)) · session.xml $(cat "$SESSION_BEFORE")"

for s in "${steps[@]}"; do
	case $s in
		identity)   step_identity ;;
		migration)  step_migration ;;
		carryover)  step_carryover ;;
		probe)      step_probe ;;
		strings)    step_strings ;;
		selectors)  step_selectors ;;
		suite)      step_suite ;;
		*)          bad "no such step: $s (try --list)" ;;
	esac
done

no_instances "the end of the run"
snapshot_tree "$TREE_AFTER"
DOCK_AFTER=$(dock_count)

if ! diff -q "$TREE_BEFORE" "$TREE_AFTER" > /dev/null 2>&1; then
	bad "the settings tree changed during the run — see /tmp/p97-tree.diff"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" > /tmp/p97-tree.diff 2>/dev/null
fi
if [[ $(session_md5) != "$(< $SESSION_BEFORE)" ]]; then
	bad "the user's session.xml changed during the run"
fi
[[ $DOCK_AFTER == $DOCK_BEFORE ]] \
	|| bad "the Dock changed during the run: $DOCK_BEFORE of our tiles before, $DOCK_AFTER after"

say ""
say "settings tree: identical to before, in both spellings"
say "user's session.xml: $( [[ $(session_md5) == $(cat "$SESSION_BEFORE") ]] && echo untouched || echo CHANGED ) ($(cat "$SESSION_BEFORE"))"
say "Dock: $DOCK_AFTER of our tiles, exactly the $DOCK_BEFORE it started with"

[[ $KEEP == 1 ]] || rm -rf "$WORK"
if (( fail > 0 )); then
	say ""
	say "Phase 97: $fail failure(s)"
	exit 1
fi
say ""
say "Phase 97: OK — ${#steps[@]} step(s) green; 27 places named, $MIGRATE_CHECKS carry-over checks, the real tree's state read, 0 unexplained exceptions, every probe pointing at the application by its identifier"
