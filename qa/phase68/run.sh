#!/bin/zsh
# Phase-68 QA harness — the command line, the single instance, and the four roads a
# file takes into the app.
#
# The Phase-68 suite proves the parser and the handoff protocol inside one process.
# This script proves the parts that only exist across processes:
#
#   1. snapshot the user's plugin tree and session.xml — as a *witness*, not a
#      target: nothing here writes into the user's config dir any more
#   2. build a throwaway userPath ($WORK/cfg) and run every mode below against it
#      with -settingsDir, each against its own log, asserting the "p68-qa-opened:"
#      marker that names the road the file came in on and the document that ends up
#      shown, and screenshotting the window from the "p68-qa-frame:" marker
#   3. end every instance politely (SIGTERM, SIGKILL only what ignores it) — the
#      sandbox makes a clean exit harmless, and one instance at a time plus a clean
#      exit is what keeps the user's Dock free of leftover tiles (AGENTS.md hard
#      constraint 8)
#   4. re-snapshot and refuse to call the run good unless the user's own tree and
#      session.xml still match their witness
#
# Every launch runs with NPP_QA_INSTANCE_DIR pointed at a folder of its own, so the
# harness's instances can neither hand a file to the user's running instance nor take
# the lock the user's instance holds. Every launch also runs with
# NPP_QA_SKIP_SELFTEST=1 (except the "selftest" mode, which is the suite itself).
#
# Nothing here prints: -quickPrint's print step is redirected to a PDF through
# NppPrinter's CGPDFContext seam (NPP_QA_PHASE68_PDF), and the mode without that
# redirect asserts the seam's DEFAULT — declined and logged, exit still posted.
# Nothing here touches the Windows reference either: every shot is the port's.
#
# Usage:  ./run.sh              every mode, in the order the README lists
#         ./run.sh boot handoff   only these modes
#
# Env:    KEEP=1   leave /tmp/p68-qa (the logs, the seeded files, the instance dir)
#                  and the shots' PDF/JSON outputs in place

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"

# The user's own tree is a witness from Phase 73 on (see qa/phase66/run.sh for the
# full reason). The launches get -settingsDir=<sandbox>, so config.xml, session.xml
# and the plugin root the host creates all live under /tmp/p68-qa, and the user's
# tree is only read — before and after, to prove it never moved.
USERDIR_REAL="$HOME/Library/Application Support/Notepad++"
ROOT_REAL="$USERDIR_REAL/plugins"

OUT="$PORT/qa/phase68"
WORK=/tmp/p68-qa
LOGDIR=$WORK
INSTANCE_DIR=$WORK/instance
FOREIGN=/tmp/p68-foreign

TREE_BEFORE=/tmp/p68-tree-before.txt
TREE_AFTER=/tmp/p68-tree-after.txt
TREE_REAL_BEFORE=/tmp/p68-tree-real-before.txt
TREE_REAL_AFTER=/tmp/p68-tree-real-after.txt
SESSION_BEFORE=/tmp/p68-session-before.md5
SESSION_AFTER=/tmp/p68-session-after.md5

# The main window's factory frame — the fallback crop when a run's own
# p68-qa-frame: line is missing.
FALLBACK_FRAME=364,117,1000,672

ALL_MODES=(selftest boot handoff openurls reopen foreign funclist quickprint
           quickprintpdf loadingtime help nosession assoc)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

snapshot_tree() {
	( cd "$1" && find . -type f | sort | xargs md5 ) > "$2" 2>/dev/null
}

# The files every mode seeds, in a folder of their own. Names with a space on
# purpose: quoting is half of what winmain.cpp:871-887 is about. They are (re)built
# by seed_files, from $WORK's PHYSICAL path: /tmp is a symlink, and Launch Services
# hands back /private/tmp/... for the same file, which would make a road-1 and a
# road-3 assertion disagree about a file that is identical.
CFG=''
INSTDIR=''
FILE_A=''
FILE_B=$WORK/'p68 b.txt'
FILE_C=$WORK/'p68 handoff.txt'
FILE_D=$WORK/'p68 openurls.txt'
FILE_E=''
SRC_CPP=''
PRINT_TXT=''

seed_files() {
	rm -rf "$WORK"
	mkdir -p "$LOGDIR" "$INSTANCE_DIR"
	WORK=$(cd "$WORK" && pwd -P)
	# The throwaway userPath. Rebuilt with the rest of the run's scratch space, so
	# every mode starts from a first-run tree — including the "selftest" mode, whose
	# suite is what proved a pristine tree is the right thing to run against.
	CFG=$WORK/cfg
	INSTANCE_DIR=$WORK/instance
	mkdir -p "$CFG"
	FILE_A=$WORK/'p68 a.txt'
	FILE_B=$WORK/'p68 b.txt'
	FILE_C=$WORK/'p68 handoff.txt'
	FILE_D=$WORK/'p68 openurls.txt'
	FILE_E=$WORK/'p68 nosession.txt'
	SRC_CPP=$WORK/'p68 sample.cpp'
	PRINT_TXT=$WORK/'p68 print.txt'
	print 'line one\nline two\nline three\nline four\nline five\nline six\n' > "$FILE_A"
	print 'the second document\n' > "$FILE_B"
	print 'the file the second instance is holding\n' > "$FILE_C"
	print 'the file Launch Services is holding\n' > "$FILE_D"
	print 'the only document this -nosession launch shows\n' > "$FILE_E"
	print 'the document that would go to the printer\n' > "$PRINT_TXT"
	cat > "$SRC_CPP" <<'EOF'
#include <string>

int p68PhaseSixtyEightCount(int a, int b)
{
	return a + b;
}

static void p68PhaseSixtyEightHelper(const std::string &name)
{
	(void)name;
}
EOF
}

# launch <log> <args...> — one instance, backgrounded; $! is its pid.
# launch <log> [flags…] — every instance runs against the sandbox: -settingsDir
# keeps config/session writes inside $WORK, NPP_QA_INSTANCE_DIR keeps the handoff
# socket away from any instance the user has running, and NPP_QA_NO_DOCK=1 boots it
# as an accessory, which is how a QA launch avoids ever owning a Dock tile
# (AGENTS.md hard constraint 8).
launch() {
	local log=$1; shift
	NPP_QA_PHASE68=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INSTANCE_DIR" \
		"$BIN" -settingsDir="$CFG" "$@" > "$log" 2>&1 &
}

# wait_for <log> <pattern> <tries> — 0.5 s per try.
wait_for() {
	local log=$1 want=$2 tries=${3:-60} i
	for i in $(seq 1 "$tries"); do
		grep -q -- "$want" "$log" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

want_in_log() {
	local mode=$1 log=$2 want=$3
	grep -q -- "$want" "$log" 2>/dev/null \
		|| bad "$mode: '$want' is not in $log — $(grep 'p68-qa\|NppInstance\|NppIpc' "$log" | tail -3)"
}

no_in_log() {
	local mode=$1 log=$2 want=$3
	grep -q -- "$want" "$log" 2>/dev/null \
		&& bad "$mode: '$want' IS in $log — it should not be"
}

# shoot_from_log <log> <png> — crop to the window the run logged.
shoot_from_log() {
	local log=$1 png=$2 region
	region=$(grep "p68-qa-frame:" "$log" | tail -1 \
		| sed -nE 's/.*p68-qa-frame: (-?[0-9]+),(-?[0-9]+),(-?[0-9]+),(-?[0-9]+).*/\1,\2,\3,\4/p')
	[[ -z $region ]] && region=$FALLBACK_FRAME
	screencapture -x -o -R"$region" "$OUT/$png"
	[[ -s "$OUT/$png" ]] || bad "$png is empty"
	say "    crop=$region shot=$png"
}

# shoot_dialog <log> <png> — the app's own smallest on-screen window: the box or the
# dialog the mode opened, instead of the whole desktop behind it. The rectangles come
# from the window server (see -qa68LogWindows), so they are already in screencapture's
# top-left space; layer 1 is a normal window, and under 20000 px it is a tooltip or a
# cursor window rather than a dialog.
shoot_dialog() {
	local log=$1 png=$2 region main
	main=$(grep "p68-qa-frame:" "$log" | tail -1 \
		| sed -nE 's/.*p68-qa-frame: (-?[0-9]+,-?[0-9]+,-?[0-9]+,-?[0-9]+).*/\1/p')
	region=$(grep "p68-qa-window:" "$log" \
		| sed -nE 's/.*layer=([0-9]+) area=([0-9]+) rect=(-?[0-9]+,-?[0-9]+,-?[0-9]+,-?[0-9]+).*/\1 \2 \3/p' \
		| awk -v main="$main" '$3 != main && $2 >= 20000 { print $2, $3 }' \
		| sort -n | head -1 | cut -d' ' -f2)
	if [[ -z $region ]]; then
		say "    no dialog window was logged — falling back to the main window's frame"
		shoot_from_log "$log" "$png"
		return
	fi
	screencapture -x -o -R"$region" "$OUT/$png"
	[[ -s "$OUT/$png" ]] || bad "$png is empty"
	say "    crop=$region shot=$png"
}

# End the instance(s) of THIS build tree. SIGTERM first: the sandbox makes its clean
# exit harmless, and reaching termination is what tells the Dock the app is done
# (AGENTS.md hard constraint 8 measures the difference). SIGKILL only what ignores
# the ask, and the pattern is always this build tree, never a bare "Notepad" glob —
# the user's CrossOver Notepad++ answers to that name.
kill_all() {
	pkill -TERM -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
	local i
	for i in {1..20}; do
		[[ -z $(pgrep -f "^[^ ]*/Contents/MacOS/Notepad") ]] && return 0
		sleep 0.5
	done
	pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
	sleep 1
}

# wait_gone <pid> <tries> — the two silent modes must exit by themselves.
wait_gone() {
	local pid=$1 tries=${2:-60} i
	for i in $(seq 1 "$tries"); do
		kill -0 "$pid" 2>/dev/null || return 0
		sleep 0.5
	done
	return 1
}

# ---------------------------------------------------------------------------
# the modes
# ---------------------------------------------------------------------------

# The suite itself, in a process of its own: the p68 block is 100+ checks, and the
# harness's job here is to show they run in a real launch, not to re-run them.
mode_selftest() {
	local log=$LOGDIR/selftest.log
	rm -f "$log"
	# No NPP_QA_SKIP_SELFTEST: this mode IS the suite. The sandbox is what makes
	# that safe — the suite writes config.xml as it runs, and the seams in
	# -[AppDelegate _runEditorSelfTests] (Phase 73) are what make it work AT ALL
	# against a redirected settings dir: load() re-applies the command-line dir to
	# _userPath, so a block's own temp tree used to be undone by its next load().
	# Before Phase 73 this mode had to run bare, i.e. on the user's own config dir.
	# The suite's cwd is part of its contract: NppSelfTest.cpp opens
	# Resources/localization/english.xml by a path relative to the cwd and *skips*
	# its four english.xml checks when that open fails, so a suite run from
	# anywhere else reports 195 and calls it a pass. PWD is exported to match, so
	# the port's startup-directory read answers from it instead of opening the
	# directory, which is the read macOS guards when the folder is inside
	# ~/Desktop (qa/phase92 measured that).
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INSTANCE_DIR" "$BIN" -settingsDir="$CFG" -nosession ) \
		> "$log" 2>&1 &
	local pid=$!
	# The bound is generous on purpose and it is not a guess: the whole suite answers
	# in about 8 s (measured 2026-12-08 — NppCore and NppBuffer at once, the editor
	# block a few seconds later), so 300 s of silence means the launch stopped, not
	# that it is slow. One sweep run said exactly that on 2026-12-08 while the same
	# mode passed on its own and before and after, and the log it had written was
	# thrown away with the work dir. So the tail is printed on the way out: if this
	# ever fires again, the next run has the evidence in it.
	if ! wait_for "$log" "NppEditorView self-test:" 600; then
		bad "selftest: the suite never finished in 300 s — the launch stopped rather than ran slow"
		tail -25 "$log" 2>/dev/null | sed 's/^/        /' >&2
	fi
	kill -TERM "$pid" 2>/dev/null
	wait_gone "$pid" 20 || kill -9 "$pid" 2>/dev/null
	sleep 1

	local line
	line=$(grep "NppEditorView self-test:" "$log" | tail -1 | sed 's/^.*Notepad++\[[0-9]*:[0-9]*\] //')
	say "    $line"
	[[ $line == *"ALL"* ]] || bad "selftest: the editor suite did not pass — $line"
	local nbad
	nbad=$(grep -c "FAIL: p68:" "$log" 2>/dev/null)
	[[ ${nbad:-0} == 0 ]] || bad "selftest: $nbad failing p68 check(s) in $log"
	grep "self-test:" "$log" | sed 's/^.*Notepad++\[[0-9]*:[0-9]*\] /    /' >&2
}

# Road 1: the files the process was started with.
mode_boot() {
	local log=$LOGDIR/boot.log
	rm -f "$log"
	launch "$log" "$FILE_A" "$FILE_B"
	wait_for "$log" "p68-qa-opened:" || bad "boot: no p68-qa-opened: line in $log"
	sleep 1.5
	want_in_log boot "$log" "road=boot"
	want_in_log boot "$log" "$FILE_A"
	want_in_log boot "$log" "current=$FILE_B"
	shoot_from_log "$log" port-boot.png
	kill_all
}

# Road 2: a second process hands its files over and disappears.
mode_handoff() {
	local alog=$LOGDIR/handoff-first.log blog=$LOGDIR/handoff-second.log
	rm -f "$alog" "$blog"
	launch "$alog" "$FILE_A"
	wait_for "$alog" "NppInstance: receiver listening" || bad "handoff: the first instance is not listening — $(grep NppInstance "$alog" | tail -2)"
	sleep 1

	launch "$blog" "$FILE_C"
	local bpid=$!
	if ! wait_gone "$bpid" 60; then
		bad "handoff: the second instance did not exit — it is still running"
		kill -9 "$bpid" 2>/dev/null
	fi
	want_in_log handoff "$blog" "NppInstance: handed 1 file(s)"
	no_in_log handoff "$blog" "p68-qa-opened:"

	wait_for "$alog" "p68-qa-opened: road=handoff" || bad "handoff: the first instance never reported the handoff — $(grep p68-qa "$alog" | tail -2)"
	want_in_log handoff "$alog" "$FILE_C"
	want_in_log handoff "$alog" "current=$FILE_C"
	sleep 1
	shoot_from_log "$alog" port-handoff.png
	kill_all
}

# Road 3: Launch Services tells the RUNNING app to open a file.
mode_openurls() {
	local alog=$LOGDIR/openurls.log
	rm -f "$alog"
	launch "$alog" "$FILE_A"
	wait_for "$alog" "NppInstance: receiver listening" || bad "openurls: the first instance is not listening"
	sleep 1

	open -a "$APP" "$FILE_D"
	wait_for "$alog" "p68-qa-opened: road=openurls" || bad "openurls: 'open -a' did not reach the running instance — $(grep p68-qa "$alog" | tail -2)"
	want_in_log openurls "$alog" "$FILE_D"
	want_in_log openurls "$alog" "current=$FILE_D"
	sleep 1
	shoot_from_log "$alog" port-openurls.png
	kill_all
}

# A Dock click / `open -a` with no documents: restore and raise, open nothing.
mode_reopen() {
	local alog=$LOGDIR/reopen.log
	rm -f "$alog"
	launch "$alog" "$FILE_A"
	wait_for "$alog" "p68-qa-opened:" || bad "reopen: the first instance never opened its own file"
	sleep 1

	open -a "$APP"
	wait_for "$alog" "p68-qa-reopen:" || bad "reopen: no p68-qa-reopen: line — the relaunch did not reach the running instance"
	no_in_log reopen "$alog" "road=openurls"
	sleep 1
	shoot_from_log "$alog" port-reopen.png
	kill_all
}

# A peer that is not another copy of the binary gets nothing, digest included.
mode_foreign() {
	local alog=$LOGDIR/foreign.log
	rm -f "$alog"
	[[ -x $FOREIGN ]] || { cc -Wall -Wextra -o "$FOREIGN" "$PORT/qa/phase68/foreign_peer.c" \
		|| { bad "foreign: $FOREIGN does not build"; return; }; }

	# The IPC trace on: the mode's whole point is WHICH decision rejected the peer,
	# and "NppIpc: reject:" is the only line that says so.
	NPP_QA_IPC_DEBUG=1 launch "$alog" "$FILE_A"
	wait_for "$alog" "NppInstance: receiver listening" || bad "foreign: the first instance is not listening"
	sleep 1

	"$FOREIGN" "$INSTANCE_DIR/nppInstance.sock" > "$LOGDIR/foreign-peer.out" 2>&1
	local rc=$?
	sleep 1
	say "    the foreign peer says: $(cat "$LOGDIR/foreign-peer.out")"
	[[ $rc == 1 ]] || bad "foreign: the peer was not rejected (exit $rc, expected 1) — $(cat "$LOGDIR/foreign-peer.out")"
	want_in_log foreign "$alog" "NppIpc: reject:"
	no_in_log foreign "$alog" "road=handoff"
	kill_all
}

# -export=functionList: the panel's serialize, then the exit, no window kept.
mode_funclist() {
	local log=$LOGDIR/funclist.log json="$SRC_CPP.result.json"
	rm -f "$log" "$json"
	launch "$log" -export=functionList "$SRC_CPP"
	local pid=$!
	if ! wait_gone "$pid" 120; then
		bad "funclist: -export=functionList did not exit on its own"
		kill -9 "$pid" 2>/dev/null
	fi
	[[ -f $json ]] || bad "funclist: no $json was written"
	grep -q "p68PhaseSixtyEightCount" "$json" \
		|| bad "funclist: the JSON does not name the file's function — $(head -c 200 "$json")"
	say "    $(wc -c < "$json" 2>/dev/null | tr -d ' ') bytes of <source>.result.json, with the functions the parser found"
}

# -quickPrint, as shipped: declined, logged, and the exit still runs.
mode_quickprint() {
	local log=$LOGDIR/quickprint.log
	rm -f "$log"
	launch "$log" -quickPrint "$PRINT_TXT"
	local pid=$!
	if ! wait_gone "$pid" 120; then
		bad "quickprint: -quickPrint did not exit on its own"
		kill -9 "$pid" 2>/dev/null
	fi
	want_in_log quickprint "$log" "print step declined"
	say "    the print step was declined and logged; the exit still ran, and nothing reached the printer"
}

# -quickPrint with the seam redirected: the whole chain runs, into a PDF.
mode_quickprintpdf() {
	local log=$LOGDIR/quickprintpdf.log pdf=$WORK/p68-quickprint.pdf
	rm -f "$log" "$pdf"
	NPP_QA_PHASE68_PDF="$pdf" NPP_QA_PHASE68=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1 \
		NPP_QA_INSTANCE_DIR="$INSTANCE_DIR" \
		"$BIN" -settingsDir="$CFG" -quickPrint "$PRINT_TXT" > "$log" 2>&1 &
	local pid=$!
	if ! wait_gone "$pid" 120; then
		bad "quickprintpdf: -quickPrint with the seam installed did not exit on its own"
		kill -9 "$pid" 2>/dev/null
	fi
	want_in_log quickprintpdf "$log" "p68-qa-print:"
	[[ -f $pdf ]] || { bad "quickprintpdf: the seam wrote no $pdf"; return; }
	local bytes head
	bytes=$(wc -c < "$pdf" | tr -d ' ')
	head=$(head -c 5 "$pdf")
	[[ $head == "%PDF-" ]] || bad "quickprintpdf: $pdf is not a PDF (starts with '$head')"
	[[ $bytes -gt 900 ]] || bad "quickprintpdf: $pdf is only $bytes bytes — nothing was rendered"
	say "    the print step rendered $bytes bytes of PDF instead of putting paper through the default printer"
}

# -loadingTime: the reference's five-line box, on screen.
mode_loadingtime() {
	local log=$LOGDIR/loadingtime.log
	rm -f "$log"
	# A file goes with it so the window has something behind the box, and so the
	# "p68-qa-frame:" the crop wants is logged before the (blocking) box appears.
	launch "$log" -loadingTime "$FILE_A"
	wait_for "$log" "p68-qa-opened:" || bad "loadingtime: the launch did not reach its file list"
	wait_for "$log" "p68-qa-window:" 20 || bad "loadingtime: the box's window was never logged"
	shoot_dialog "$log" port-loadingtime.png
	kill_all
}

# --help: the Command line arguments dialog, and the launch continues.
mode_help() {
	local log=$LOGDIR/help.log
	rm -f "$log"
	launch "$log" --help "$FILE_A"
	wait_for "$log" "p68-qa-opened:" || bad "help: the launch did not continue past --help"
	wait_for "$log" "p68-qa-window:" 20 || bad "help: the dialog's window was never logged"
	shoot_dialog "$log" port-help.png
	kill_all
}

# -nosession: the command line's file is the ONLY document, whatever the session
# holds — and the exit does not write the session back.
mode_nosession() {
	local log=$LOGDIR/nosession.log log2=$LOGDIR/nosession-restore.log
	rm -f "$log" "$log2"

	# The assertion used to be weak, and the sandbox is the reason it can be fixed:
	# "current=<the file>" is what a launch shows WITH the session too (the command
	# line's file is opened after the session is restored, so it is current either
	# way), so nothing about the old check would notice a broken -nosession. On the
	# user's own config dir this was also untestable — seeding it means editing their
	# session.xml. In the sandbox it is two launches and a decoy:
	#
	#   A (-nosession <file>): the decoy must not come back, and the exit must leave
	#      session.xml byte-identical to the seed. That is the reference's own gate,
	#      NppBigSwitch.cpp:993-1005 (the port's twin is NppCommandDispatcher.mm:
	#      15488):
	#          if (nppGui._rememberLastSession && !nppGui._isCmdlineNosessionActivated)
	#              … writeSession(currentSession);
	#      so -nosession suppresses the exit-time write, not just the load.
	#   B (same seed, no -nosession): the decoy IS restored, and the exit writes a
	#      session that names both the decoy and the command line's file. Without B,
	#      A's silence would prove nothing: B is what shows the seed is a session the
	#      app really reads.
	local decoy=$WORK/'p68 session decoy.txt'
	print 'the document a -nosession launch must never restore\n' > "$decoy"
	printf '%s\n' '<?xml version="1.0" encoding="UTF-8" ?>' \
		'<NotepadPlus>' \
		'	<Session activeView="0">' \
		'		<mainView activeIndex="0">' \
		"			<File filename=\"$decoy\" firstVisibleLine=\"0\" xOffset=\"0\" xpos=\"0\" yOffset=\"0\" ypos=\"0\" scrollWidth=\"320\" startPos=\"0\" endPos=\"0\" caretLine=\"1\" caret=\"0\" />" \
		'		</mainView>' \
		'		<subView activeIndex="0" />' \
		'	</Session>' \
		'</NotepadPlus>' > "$CFG/session.xml"
	local seed_md5=$(md5 -q "$CFG/session.xml")
	say "    seeded a session.xml with one decoy document ($seed_md5)"

	# --- A: -nosession -----------------------------------------------------
	launch "$log" -nosession "$FILE_E"
	wait_for "$log" "p68-qa-opened:" || bad "nosession: no p68-qa-opened: line in $log"
	want_in_log nosession "$log" "current=$FILE_E"
	sleep 1.5
	shoot_from_log "$log" port-nosession.png
	kill_all

	if [[ ! -f $CFG/session.xml ]]; then
		bad "nosession: $CFG/session.xml is gone — the launch deleted the session it was told to ignore"
	elif [[ $seed_md5 == $(md5 -q "$CFG/session.xml") ]]; then
		say "    -nosession left session.xml byte-identical (the _isCmdlineNosessionActivated gate held)"
	else
		bad "nosession: -nosession rewrote session.xml — the exit-time write was supposed to be suppressed (NppBigSwitch.cpp:997)"
		grep -o 'filename="[^"]*"' "$CFG/session.xml" | sed 's/^/        /' >&2
	fi

	# --- B: the same seed without the flag ---------------------------------
	launch "$log2" "$FILE_A"
	wait_for "$log2" "p68-qa-opened:" || bad "nosession: the paired launch never reached its file"
	want_in_log nosession "$log2" "current=$FILE_A"
	kill_all

	if [[ ! -f $CFG/session.xml ]]; then
		bad "nosession: the paired launch wrote no session.xml — remember-last-session is off in the sandbox?"
	else
		want_in_log nosession "$CFG/session.xml" "$decoy"
		want_in_log nosession "$CFG/session.xml" "$FILE_A"
		say "    the same seed without -nosession: the decoy was restored and both documents were written back"
	fi
}

# CFBundleDocumentTypes, as built into the bundle, against the reference's
# defExtArray (regExtDlg.cpp:32-69) — the table the File Association page registers.
mode_assoc() {
	python3 - "$APP/Contents/Info.plist" "$PORT/Sources/App/NppPreferenceDialog.mm" <<'PY' 2>&1
import plistlib, re, sys

plist_path, src_path = sys.argv[1], sys.argv[2]

with open(plist_path, "rb") as f:
    info = plistlib.load(f)
declared = set()
owner = 0
for t in info.get("CFBundleDocumentTypes", []):
    for e in t.get("CFBundleTypeExtensions", []):
        declared.add(e.lower().lstrip("."))
    if t.get("LSHandlerRank") == "Owner":
        owner += 1

# The groups, straight out of the source table the page and the suite both read.
src = open(src_path, encoding="utf-8").read()
# The table's definition, found by shape rather than by its dimensions: Phase 70 grew the
# columns (10x4 could not hold defExtArray's 76 extensions) and named the constants, so a
# literal "[10][18]" is no longer in the source. What must not change is the shape —
# `kRegExtGroups[...][...] = {`, and the rows inside it.
m = re.search(r"kRegExtGroups\[[^\]]*\]\[[^\]]*\]\s*=\s*\{", src)
if not m:
    print("FAIL: kRegExtGroups' definition is not where the File Association page keeps it")
    sys.exit(1)
start = m.end() - 1
body = src[start:src.index("};", start)]
groups = re.findall(r"\{([^{}]*)\}", body)
wanted = []
for g in groups:
    entries = re.findall(r'L"([^"]*)"', g)
    wanted.extend(entries[1:])          # entry 0 is the group's own label

missing = sorted({e.lstrip(".").lower() for e in wanted} - declared)
print("    %d extensions in defExtArray, %d declared in the bundle, %d type(s) owned"
      % (len(wanted), len(declared), owner))
if missing:
    print("FAIL: CFBundleDocumentTypes is missing: %s" % ", ".join(missing))
    sys.exit(1)
if "npp" not in declared:
    print("FAIL: the bundle does not declare .npp at all")
    sys.exit(1)
if owner != 1:
    print("FAIL: %d type(s) claim Owner; only .npp may" % owner)
    sys.exit(1)
PY
	[[ $? -eq 0 ]] || bad "assoc: the bundle's document types do not cover defExtArray"
}

# ---------------------------------------------------------------------------
preflight() {
	[[ -x "$BIN" ]] || { say "no built app at $BIN"; exit 2; }

	if [[ -n $(pgrep -f "^[^ ]*/Contents/MacOS/Notepad") ]]; then
		say "a Notepad++ instance from this build tree is already running — quit it first,"
		say "or this harness would kill your session when it cleans up after a shot."
		exit 2
	fi

	mkdir -p "$OUT"
	seed_files
	snapshot_tree "$ROOT_REAL" "$TREE_REAL_BEFORE"
	snapshot_tree "$CFG" "$TREE_BEFORE"
	md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
	say "user's plugin tree (witness):"; sed 's/^/    /' "$TREE_REAL_BEFORE" >&2
	say "user's session.xml (witness): $(cat "$SESSION_BEFORE")"
	say "settings dir: $CFG (a first-run tree, the launches' every write lands here)"
	say "instance dir: $INSTANCE_DIR (the user's lock and socket are not touched)"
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
snapshot_tree "$ROOT_REAL" "$TREE_REAL_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

say ""
if diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" > /dev/null; then
	say "user's plugin tree: identical to before"
else
	bad "the USER's plugin tree changed:"
	diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — a mode escaped its sandbox"
fi
# The sandbox is the harness's own tree and the run legitimately fills it (config,
# session, the plugin root the host creates), so this is a note, not a failure.
say "sandbox tree after the run: $(find "$CFG" -type f | wc -l | tr -d ' ') file(s) under $CFG"

kill_all

if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving $WORK in place (logs, seeded files, sandbox, instance dir)"
else
	rm -rf "$WORK" "$FOREIGN"
fi

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 68 QA: all ${#MODES[@]} mode(s) passed, the user's tree and session are untouched"
else
	say "Phase 68 QA: $fail problem(s) — see above"
fi
exit $fail
