#!/bin/zsh
# Phase-94 QA harness — the text of a tab you left behind comes back.
#
# The owner's report of 2026-12-13 21:34, with a picture of one tab named "new 4"
# holding "sdadsda": "when I open the app and let say make 4 new empty tabs. Then close
# the program. Then re-open the program. I would expect the same 4 tabs to be opened and
# restore whatever text I had in there. Even if I didn't actually save them to a specific
# file. The normal windows version does this just fine and does some sort of pre-caching
# or saving of a document, even if I didn't actually save it. So can you fix this please."
#
# The pre-caching has a name in the reference: snapshot mode (NppGUI::_isSnapshotMode,
# Parameters.h:871 — factory ON). A document you never saved is written to
# %USER%\backup\<name>@<timestamp> and remembered in session.xml's backupFilePath, and
# the next launch reads its CONTENT from that backup file (NppIO.cpp:2540-2547). The
# reference keeps that file in step with the document from six places:
#
#   Notepad_plus.cpp:5070        switchEditViewTo
#   Notepad_plus.cpp:5271        activateBuffer
#   NppNotification.cpp:969/983  a click on the other view's tab bar
#   NppBigSwitch.cpp:1010        the 7 s timer
#   NppBigSwitch.cpp:2960        the exit path
#
# The port had two of the six — the timer and the exit — and both of those see only the
# tab you are STANDING ON. So the text of every tab you had switched away from was saved
# by nothing. It still went into session.xml, because getCurrentOpenedFiles counts any
# document with content (Notepad_plus.cpp:6615-6616), but with an empty backupFilePath,
# and the next launch has no content to read: the tab does not come back at all.
#
# Measured on the pre-fix build, four tabs holding a distinct text each: the session
# wrote four <File> entries, three of them with backupFilePath="", ONE backup file
# existed, and the relaunch restored ONE tab. Three tabs of text gone. That is the report.
#
# The fix is the two in-product syncs, at the reference's positions: activateBuffer and
# switchEditViewTo in NppViewManager.mm, plus the other-view tab-bar click that the port
# routes through the same method as the selection change (AppKit has no NM_CLICK /
# TCN_SELCHANGE pair). Phase 24 had left the switchEditViewTo one as a comment reading
# "factory default off" — the flag is factory ON, and the owner's own config.xml asks for
# a 3000 ms snapshotBackupTiming.
#
# The four steps:
#
#   spread   the claim. Four tabs, a DIFFERENT text in each, walked in tab order with no
#            wait for the timer, then ⌘Q, then a second launch that reads every tab's
#            text back. This is the step that fails with the defect, and it was verified
#            to fail: on a build whose activateBuffer lacked the sync it reports four
#            `backup=none` rows, one restored tab and the wrong active index.
#
#   road     the owner's road exactly as reported and as screenshotted — four tabs, the
#            text in the one that ends up active, ⌘Q. It passes WITH the defect, because
#            the active tab is the one the exit path can save. It stays in for two
#            reasons: it pins that the plain case works, so the finding reads as "the
#            tabs you left behind" rather than "session restore is broken"; and it is the
#            road the owner will walk by hand, so its rows are the ones that say what they
#            will see.
#
#   empty    four tabs, nothing typed in any of them, ⌘Q. The other half of the report —
#            "the same 4 tabs" — is the one thing the reference declines: an untitled
#            document with no content is never written to session.xml
#            (Notepad_plus.cpp:6615-6616), so four empty tabs come back as one fresh
#            "new 1", on Windows too. Pinned here so it stays a decision with a citation
#            instead of a surprise.
#
#   suite    the three suites, totals pinned. Phase 94 adds two calls that the reference
#            already had; a total that moved would mean it changed something else.
#
# Two things this harness has to do differently from the others here, both recorded
# because they are the sort of thing that makes a gate lie:
#
#   * NO -nosession. That flag is isSnapshotMode()'s third term, so passing it would
#     switch the mechanism under test off and every road would then "pass" by restoring
#     nothing. Every launch still gets its OWN -settingsDir, so the owner's settings tree
#     is never the one written to.
#   * the quitting launch must exit by itself. ⌘Q goes through applicationShouldTerminate:,
#     which is where the exit-time backup and the session write live; if the app is still
#     alive after the quit marker, a prompt is sitting on the owner's screen asking about
#     unsaved documents, which means snapshot mode did not cover the quit. The step says
#     that in those words instead of reporting a timeout.
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# NPP_QA_NO_DOCK=1, and it starts from /private/tmp — the port reads its own startup
# directory while it loads (Parameters.cpp:374-378) and macOS guards that read inside
# Desktop, Documents and Downloads, so a harness launching from this checkout asks the
# user a question on every run (see LAUNCH_CWD). The suite is the exception and its
# reason is in step_suite. The user's settings tree, session.xml and Dock are witnessed
# before and after, and a run that moves any of them is a failing run even if every row
# compared. Nothing here sends anything to the network, and nothing here touches the
# CrossOver reference: the only processes any step kills are ones whose executable path is
# this build tree's own.
#
# Usage:  ./run.sh              all four steps, in the order above (~3 min)
#         ./run.sh spread       only the claim
#         ./run.sh --list       the step names
# Env:    KEEP=1   leave /tmp/p94-qa in place (the sandboxes and the logs)

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase94"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p94-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p94-tree-before.txt
TREE_AFTER=/tmp/p94-tree-after.txt
SESSION_BEFORE=/tmp/p94-session-before.md5
SESSION_AFTER=/tmp/p94-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes are
# `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# Where every seam launch starts from, and the reason it is not the repository: the
# port's startup-directory read is guarded by macOS inside ~/Desktop, and this checkout
# lives there. See qa/phase92's LAUNCH_CWD for the backtrace.
LAUNCH_CWD=/private/tmp

ALL_STEPS=(spread road empty suite)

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

# no_instances <what> — hard constraint: leave no instance of this build tree. The
# `check` launches never quit, so ending them is always a kill.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# drive <name> <cfg> <mode> — one sandboxed launch, its log at $WORK/<name>.log. Sets
# RUN_LOG and RUN_PID. Starts from LAUNCH_CWD; `exec` keeps $! the app's own pid rather
# than a subshell's. Note what is NOT here: no -nosession (that flag is the mechanism),
# and the SAME $cfg for both launches of a road — the second launch is the relaunch.
drive() {
	local name=$1 cfg=$2 mode=$3
	RUN_LOG=$WORK/$name.log
	local inst=$WORK/inst-$name
	mkdir -p "$cfg" "$inst"
	rm -f "$RUN_LOG"
	( cd "$LAUNCH_CWD" && exec env PWD="$LAUNCH_CWD" NPP_QA_NO_DOCK=1 \
		NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" NPP_QA_PHASE94="$mode" \
		"$BIN" "-settingsDir=$cfg" ) < /dev/null > "$RUN_LOG" 2>&1 &
	RUN_PID=$!
}

# fresh <name> — a settings dir of its own, for the first launch of a road.
fresh() {
	rm -rf "$WORK/cfg-$1" "$WORK/inst-$1"
}

cfg_of() { print -- "$WORK/cfg-$1"; }

# proc_alive <pid> — is the process still running? A process that has died but has not
# been reaped yet is a zombie, and a zombie still answers `kill -0`. Here that
# distinction is the measurement — "the quit worked" and "the seam hung" are different
# findings — so a zombie counts as dead.
proc_alive() {
	local st
	st=$(ps -o state= -p "$1" 2>/dev/null | tr -d '[:space:]')
	[[ -n $st && $st != Z* ]]
}

# wait_for <pattern> <secs> <what> — poll the running instance's log.
wait_for() {
	local pat=$1 secs=$2 what=$3 i
	for i in $(seq 1 "$secs"); do
		grep -q "$pat" "$RUN_LOG" 2>/dev/null && return 0
		proc_alive "$RUN_PID" || return 2
		sleep 1
	done
	return 1
}

# wait_exit <secs> <what> — the quit must be the app's own. ⌘Q runs
# applicationShouldTerminate:, which is where the exit-time snapshot backup and the
# session.xml write happen; a process still alive after the quit marker is a process
# sitting on the owner's screen asking about unsaved documents.
wait_exit() {
	local secs=$1 what=$2 i
	for i in $(seq 1 "$secs"); do
		proc_alive "$RUN_PID" || { wait "$RUN_PID" 2>/dev/null; return 0; }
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
}

# rows_from <log> — the seam's claim lines, in the order the log holds them.
rows_from() {
	grep -o "p94: .*" "$1" | sed 's/^p94: //' | grep -v "^reported$"
}

# session_check <cfg> <want-files> <want-backups> <what> — read the session the quit
# wrote, without the seam: how many <File> entries, and how many of them carry a
# backupFilePath. The defect's signature is entries > backups; the fix makes them equal.
# Read from the file rather than trusted from the log because the file is what the next
# launch actually reads.
session_check() {
	local cfg=$1 want_files=$2 want_bak=$3 what=$4
	python3 - "$cfg/session.xml" "$want_files" "$want_bak" "$what" <<'PY'
import io, re, sys

path, want_files, want_bak, what = sys.argv[1:5]
try:
    text = io.open(path, encoding="utf-8").read()
except IOError as e:
    print("FAIL: %s: no session.xml where the quit should have left one (%s)" % (what, e))
    sys.exit(1)

files = re.findall(r"<File\b[^>]*>", text)
withbak = [f for f in files if re.search(r'backupFilePath="[^"]+"', f)]
names = re.findall(r'filename="([^"]*)"', text)

bad = 0
if len(files) != int(want_files):
    print("FAIL: %s: the session holds %d <File> entries, expected %s (%s)"
          % (what, len(files), want_files, ", ".join(names) or "none"))
    bad += 1
if len(withbak) != int(want_bak):
    print("FAIL: %s: %d of those %d entries carry a backupFilePath, expected %s — an "
          "entry without one has no content for the next launch to read"
          % (what, len(withbak), len(files), want_bak))
    bad += 1
if bad == 0:
    print("    session.xml: %d <File> entries, %d with a backup file (%s)"
          % (len(files), len(withbak), ", ".join(names) or "none"))
sys.exit(bad)
PY
	[[ $? == 0 ]] || bad "$4: the session the quit wrote is not what the road promises"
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

# road <mode> <stem> <sentence> <want-files> <want-backups> — one road, both launches:
# the quitting launch and the relaunch that reads back what the session held. The last
# two are what the quitting launch must leave in session.xml, read from the file itself
# rather than trusted from the log — the file is what the relaunch actually reads.
road() {
	local mode=$1 stem=$2 sentence=$3
	fresh $stem
	local cfg=$(cfg_of $stem)

	drive $stem-quit "$cfg" $mode
	if ! wait_for "$mode-quitting" 30 "the seam's quit marker"; then
		local rc=$?
		end_instance "$stem"
		[[ $rc == 2 ]] \
			&& bad "$stem: the instance died before it quit — its last line: $(tail -1 "$RUN_LOG" | sed 's/^.*] //')" \
			|| bad "$stem: the seam never reached the quit"
		return
	fi
	if ! wait_exit 20 "$stem"; then
		bad "$stem: the app did not exit from ⌘Q — a prompt about unsaved documents is on the owner's screen, which means snapshot mode did not cover the quit"
		end_instance "$stem"
		return
	fi
	sleep 1
	rows_from "$RUN_LOG" > "$WORK/$stem-quit.rows"

	session_check "$cfg" "$4" "$5" "$stem"

	drive $stem-back "$cfg" check
	if ! wait_for "p94: reported" 30 "the relaunch's report"; then
		local rc=$?
		end_instance "$stem"
		[[ $rc == 2 ]] \
			&& bad "$stem: the relaunch died — its last line: $(tail -1 "$RUN_LOG" | sed 's/^.*] //')" \
			|| bad "$stem: the relaunch never reported"
		return
	fi
	rows_from "$RUN_LOG" > "$WORK/$stem-back.rows"
	end_instance "$stem"

	compare "$stem-quit" "$WORK/$stem-quit.rows" "the $mode launch: the tabs, their text, and the quit"
	compare "$stem-back" "$WORK/$stem-back.rows" "$sentence"
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

# The claim. Every tab holds its own text, and every tab but the last is left behind
# before the quit — so the only thing that can save a tab's text is the sync the
# reference runs before it switches off that tab. Nothing waits for the 7 s timer.
step_spread() {
	say "--- spread: text in every tab, ⌘Q, then what the next launch restored"
	road spread spread "the relaunch: four tabs back, the right text in each, the active tab the one that was active at the quit" 4 4
}

# The owner's road as reported and as screenshotted: four tabs, the text in the one that
# ends up active. This one passed with the defect in the tree, and it is the road the
# owner walks by hand — so its rows are the promise about what they will see.
step_road() {
	say "--- road: the owner's own road — four tabs, text in the active one, ⌘Q"
	road make road "the relaunch: the tab back under its own name, holding the text" 1 1
}

# The half of the report the reference declines: an untitled document with no content is
# never written to session.xml (Notepad_plus.cpp:6615-6616), so four empty tabs come back
# as one fresh "new 1" — on Windows too.
step_empty() {
	say "--- empty: four tabs, nothing typed in — the reference's own skip, pinned"
	road empty empty "the relaunch: one fresh document, which is what the reference does with empty untitled tabs" 0 0
}

step_suite() {
	say "--- suite: the three suites, unchanged totals"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	# The cwd is part of the suite's contract: NppSelfTest.cpp opens
	# Resources/localization/english.xml through a path relative to the cwd and SKIPS
	# its four english.xml checks when that open fails, so the same suite answers 195
	# from any other directory and still prints "ALL checks passed". PWD matches, so the
	# port's startup-directory read answers from it rather than opening the directory
	# (qa/phase92). -nosession is right HERE: the suite measures the suites, and this
	# step is not about the session.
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

	# Pinned. Phase 94 adds two backup syncs the reference already had, at the two
	# places it runs them; it adds no check and removes none, so a total that moved
	# would mean it changed behaviour the suites measure while it was at it.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 94 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# the run
# ---------------------------------------------------------------------------

mkdir -p "$WORK"

case "$1" in
	--list) print -l ${ALL_STEPS}; exit 0 ;;
esac

STEPS=(${@:-${ALL_STEPS[@]}})
for s in ${STEPS[@]}; do
	[[ " ${ALL_STEPS[*]} " == *" $s "* ]] || { say "unknown step '$s' (try --list)"; exit 2; }
done

# The owner's tree, witnessed before anything runs. No launch here passes -nosession, so
# the session mechanism is live and this is the guard that matters most: every launch
# gets its own -settingsDir, and if the owner's tree moves at all the harness wrote to it.
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
DOCK_BEFORE=$(dock_count)
say "before: $(count_instances) instance(s) of this build tree, Dock at ${DOCK_BEFORE:-?}"
say ""

for s in ${STEPS[@]}; do
	"step_$s"
done

say ""
say "--- the owner's tree"
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

if cmp -s "$TREE_BEFORE" "$TREE_AFTER"; then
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
	say "Phase 94 QA: all ${#STEPS[@]} step(s) green — the tabs you leave behind keep their"
	say "text, because switching off a tab now syncs its backup the way the reference does."
	exit 0
fi
say "Phase 94 QA: $fail failure(s) across ${#STEPS[@]} step(s)."
exit 1
