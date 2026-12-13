#!/bin/zsh
# Phase-72 QA harness — the two context-menu XML files (contextMenu.xml +
# tabContextMenu.xml).
#
# The Phase-72 suite proves the two halves inside one process: the two name
# walkers over a hand-built menu, the file → item-list resolver over synthetic
# files, the builder's separator/folder/copyLink quirks, the language gate on
# both sides, and the shipped file resolved against the port's own menus. What
# a single process cannot prove is the part that lives on disk, between two
# launches, in the file the user edits:
#
#   1. snapshot the user's plugin tree and session.xml
#   2. run the modes below against throwaway -settingsDir trees and read the
#      generated file, the user's file and the two popups back from OUTSIDE
#      the process — including a byte-for-byte comparison of the generated
#      contextMenu.xml against CONTEXTMENU_XML_CONTENT, taken from the
#      reference source at run time (not from a copy kept here, which could
#      drift)
#   3. end every instance — SIGTERM where the launch has a throwaway settings
#      dir (a clean exit is what keeps the app's own state honest), SIGKILL only
#      where a clean exit could write the user's files
#
# Every launch also carries NPP_QA_NO_DOCK=1, and that is the thing that keeps
# the user's Dock clean (AGENTS.md hard constraint 8): it makes the instance an
# accessory app, which is the one activation policy with no Dock tile at all. A
# tile is not taken back by any teardown — not by SIGTERM, not by a clean
# applicationShouldTerminate — so "quit politely instead of killing" is the wrong
# fix; the right one is never to have the tile. Measured both ways: a Regular
# launch added a Dock item that survived every kind of exit, an accessory launch
# adds none and still answers the QA seam, shows its window and draws its popups.
#   4. re-snapshot and refuse to call the run good unless both snapshots match
#
# Nothing here prints and nothing here touches the network.
#
# Every launch gets its own -settingsDir and its own NPP_QA_INSTANCE_DIR, so
# these instances can neither hand a file to the user's running instance nor
# take the lock the user's instance holds. Every launch runs with
# NPP_QA_SKIP_SELFTEST=1, except "selftest", which is the suite. That one used
# to be the single launch here with no -settingsDir — the config-chapter tests
# redirect _userPath themselves, and NppParameters::load() re-applies the
# command-line settings dir (Parameters.cpp:347-362), which pointed them at the
# harness's tree instead of their own, so the suite had to run on the USER's
# config dir and be SIGKILLed to keep its session out of it. Phase 73 fixed that
# where it belongs: the suite now neutralizes the command-line dir for its own
# duration and restores it with the rest of the pinned state (see
# -[AppDelegate _runEditorSelfTests]), so selftest is sandboxed like every other
# mode here and is ended with SIGTERM like them too.
#
# Usage:  ./run.sh                    every mode, in the order the README lists
#         ./run.sh generate dump      only these modes
#
# Env:    KEEP=1   leave /tmp/p72-qa (the logs and the config dirs) in place
#         REF=<path>  the reference checkout (default below)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
SRC_APP="$PORT/build/Products/Debug/Notepad++.app"
REF=${REF:-/Users/bwandrych/Desktop/notepad-plus-plus}

USERDIR="$HOME/Library/Application Support/Notepad++"

OUT="$PORT/qa/phase72"
HERE="$PORT/qa/phase72"
WORK=/tmp/p72-qa
BIN=$SRC_APP/Contents/MacOS/Notepad++
LOGDIR=$WORK/logs
INSTDIR=$WORK/inst
CFGROOT=$WORK/cfg

TREE_BEFORE=/tmp/p72-tree-before.txt
TREE_AFTER=/tmp/p72-tree-after.txt
SESSION_BEFORE=/tmp/p72-session-before.md5
SESSION_AFTER=/tmp/p72-session-after.md5

ALL_MODES=(selftest generate useredit broken dump tabctx editxml)

fail=0

# Hard constraint 6 of AGENTS.md — one instance at a time, zero when this
# script is done. The pattern can never match the CrossOver bottle's
# notepad++.exe.
PORT_PATTERNS=('^[^ ]*/Contents/MacOS/Notepad')

count_instances() {
	local n=0 p
	for p in "${PORT_PATTERNS[@]}"; do
		n=$(( n + $(pgrep -f "$p" | wc -l | tr -d ' ') ))
	done
	print "$n"
}

kill_all() {
	local p
	for p in "${PORT_PATTERNS[@]}"; do pkill -9 -f "$p" 2>/dev/null; done
	sleep 1
}

# kill_graceful <pid> — SIGTERM, then SIGKILL only what survives it. The port's
# SIGTERM path quits on its own (Phase 71: no prompt, nothing unsaved written), so
# an instance whose settings dir is a throwaway tree can be asked politely — and
# since Phase 73 every launch here has one, including the suite, which used to be
# the exception: a clean exit of a *bare* launch writes the user's session.xml
# (measured twice: 9ddb06b8 -> 517ab4e1, undone from the port's own
# session.xml.inCaseOfCorruption.bak), which is precisely why nothing launches bare
# any more. The Dock is not a reason for either choice: NPP_QA_NO_DOCK=1 means no
# launch has a tile to lose.
kill_graceful() {
	local pid=$1 i
	# The guard is the point: a process is allowed to quit cleanly only when its
	# own command line carries -settingsDir, because that is what keeps its exit
	# writes inside the harness's tree. Asked to quit without it, an instance
	# writes the user's session.xml — measured once, and the harness's own md5
	# check is what caught it (9ddb06b8 -> 517ab4e1; the port's
	# session.xml.inCaseOfCorruption.bak made the damage reversible). Anything the
	# guard does not vouch for is killed instead.
	if [[ -n $pid ]] && ps -o command= -p "$pid" 2>/dev/null | grep -q -- "-settingsDir="; then
		kill -TERM "$pid" 2>/dev/null
		for i in $(seq 1 20); do
			[[ $(count_instances) == 0 ]] && return 0
			sleep 0.5
		done
		say "    an instance ignored SIGTERM — killing it"
	fi
	kill_all
}

cleanup_on_exit() {
	kill_all
}
trap 'cleanup_on_exit; print -u2 -- "interrupted — every port instance is gone"; exit 130' INT TERM HUP
trap 'cleanup_on_exit' EXIT

say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

snapshot_tree() {
	( cd "$USERDIR/plugins" && find . -type f | sort | xargs md5 ) > "$1" 2>/dev/null
}

one_at_a_time() {
	local left
	left=$(count_instances)
	[[ $left == 0 ]] && return 0
	say "    $left port instance(s) still alive — killing them before launching another"
	kill_all
	left=$(count_instances)
	[[ $left == 0 ]] || bad "one_at_a_time: $left instance(s) survived SIGKILL"
}

# ---------------------------------------------------------------------------
# the config dirs and the launches
# ---------------------------------------------------------------------------

# new_cfg <dir> — an empty settings dir (the boot's chapter then writes its
# own contextMenu.xml into it, which is the state a fresh install ships in).
new_cfg() {
	rm -rf "$1"
	mkdir -p "$1"
}

# launch <log> <qa-mode|-> <cfg-dir> — one instance against the given tree.
# The pid lands in LAUNCH_PID; the caller kills it (SIGKILL: no session save,
# no prompt, nothing written back on the way out).
LAUNCH_PID=0
launch() {
	local log=$1 qa=$2 cfg=$3
	one_at_a_time
	rm -f "$log"
	local envs=(NPP_QA_INSTANCE_DIR="$INSTDIR" NPP_QA_SKIP_SELFTEST=1 NPP_QA_NO_DOCK=1)
	[[ $qa != "-" ]] && envs+=(NPP_QA_PHASE72="$qa")
	env "${envs[@]}" "$BIN" -settingsDir="$cfg" -nosession < /dev/null > "$log" 2>&1 &
	LAUNCH_PID=$!
}

# wait_log <log> <pattern> <tries> — 0.5 s per try.
wait_log() {
	local log=$1 want=$2 tries=${3:-60} i
	for i in $(seq 1 "$tries"); do
		grep -q -- "$want" "$log" 2>/dev/null && return 0
		sleep 0.5
	done
	return 1
}

# qa_run <name> <qa-mode> <cfg-dir> — launch, wait for the mode's first line,
# take the whole "p72-qa:" block out of the log and kill the instance. The
# answer lands in QA_LINES.
QA_LINES=()
qa_run() {
	local name=$1 qa=$2 cfg=$3
	local log=$LOGDIR/$name.log
	launch "$log" "$qa" "$cfg"
	if ! wait_log "$log" "p72-qa: " 90; then
		bad "$name: the QA seam never answered (no 'p72-qa:' line in $log)"
		kill_graceful "$LAUNCH_PID"
		QA_LINES=()
		return 1
	fi
	# a beat more, so a mode that prints several lines has printed them all
	sleep 1
	QA_LINES=("${(@f)$(grep -o 'p72-qa: .*' "$log" | sed 's/^p72-qa: //')}")
	kill_graceful "$LAUNCH_PID"
	return 0
}

# qa_want <name> <line-substring> — one of the QA lines carries this text?
qa_want() {
	local name=$1 want=$2 l
	for l in "${QA_LINES[@]}"; do
		[[ $l == *"$want"* ]] && return 0
	done
	bad "$name: no QA line carries '$want' — got: ${QA_LINES[*]}"
	return 1
}

# ---------------------------------------------------------------------------
# the reference's own shipped text, taken from the reference source now
# ---------------------------------------------------------------------------

# ref_context — CONTEXTMENU_XML_CONTENT (NppConstants.h:470-550) as the bytes
# the reference writes: the C++ escapes resolved, the line continuations gone.
# The harness compares against this rather than against a file kept here, so
# the two trees cannot drift apart silently.
ref_context() {
	python3 - "$REF/PowerEditor/src/MISC/Common/NppConstants.h" <<'PY'
import re, sys
src = open(sys.argv[1], encoding="utf-8", errors="surrogateescape").read()
i = src.index("CONTEXTMENU_XML_CONTENT")
i = src.index('"', i)
j = src.index('";', i)
raw = src[i + 1:j].replace("\\\n", "")
sys.stdout.buffer.write(raw.encode().decode("unicode_escape").encode("latin-1"))
PY
}

# ---------------------------------------------------------------------------
# the modes
# ---------------------------------------------------------------------------

# selftest — the whole suite (NppCore 199 + NppBuffer 159 + the editor suite,
# of which Phase 72 adds 49 checks). Sandboxed like every other mode here.
mode_selftest() {
	local log=$LOGDIR/selftest.log
	rm -f "$log"
	one_at_a_time
	local cfg=$CFGROOT/selftest
	rm -rf "$cfg"; mkdir -p "$cfg"
	# The cwd is part of the suite's contract — see qa/phase92's step_suite: the four
	# english.xml checks are skipped when the relative open fails, so a suite run
	# elsewhere reports 195.
	( cd "$PORT" && exec env PWD="$PORT" NPP_QA_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$INSTDIR" NPP_QA_NO_DOCK=1 "$BIN" -settingsDir="$cfg" -nosession ) \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i ok=0
	for i in $(seq 1 240); do
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	[[ $ok == 1 ]] || bad "selftest: the suite never finished"
	# Polite, like every other launch in this file: the sandbox is where its exit
	# writes belong, and a clean exit is also what tells the Dock the app is done.
	kill_graceful "$pid"
	local line
	line=$(grep "NppEditorView self-test:" "$log" | tail -1 | sed 's/^.*Notepad++\[[0-9]*:[0-9]*\] //')
	say "    $line"
	[[ $line == *"ALL"* ]] || bad "selftest: the editor suite did not pass — $line"
	local nbad
	nbad=$(grep -c "FAIL: p72:" "$log" 2>/dev/null)
	[[ ${nbad:-0} == 0 ]] || bad "selftest: $nbad failing p72 check(s) in $log"
	grep "self-test:" "$log" | sed 's/^.*Notepad++\[[0-9]*:[0-9]*\] /    /' >&2
}

# generate — a fresh settings dir: the boot writes the shipped file, byte for
# byte what CONTEXTMENU_XML_CONTENT says, and nothing for the tab file.
mode_generate() {
	local cfg=$CFGROOT/generate
	new_cfg "$cfg"
	qa_run generate state "$cfg" || return 0

	qa_want generate "state custom=1 tabcustom=0 items=37 tabitems=0" || true
	[[ -f "$cfg/contextMenu.xml" ]] || { bad "generate: the boot wrote no contextMenu.xml into $cfg"; return 0; }
	[[ -e "$cfg/tabContextMenu.xml" ]] && bad "generate: tabContextMenu.xml was created — it is optional, the reference generates nothing (Parameters.cpp:1758-1768)"

	ref_context > "$WORK/contextMenu.reference.xml"
	if cmp -s "$WORK/contextMenu.reference.xml" "$cfg/contextMenu.xml"; then
		say "    the generated contextMenu.xml is byte-identical to CONTEXTMENU_XML_CONTENT ($(wc -c < "$cfg/contextMenu.xml" | tr -d ' ') bytes)"
	else
		bad "generate: the generated file differs from the reference's CONTEXTMENU_XML_CONTENT"
		diff -u "$WORK/contextMenu.reference.xml" "$cfg/contextMenu.xml" | head -20 | sed 's/^/    /' >&2
	fi

	# CRLF, like the reference's literal: the file is a Windows file that the
	# user may open in any editor.
	grep -q $'\r' "$cfg/contextMenu.xml" || bad "generate: the generated file has no CRLF line endings"
}

# useredit — the file is the user's, once written: a second launch reads it
# and never rewrites it (the warning box the Settings road shows says exactly
# this, and the whole feature depends on it being true).
mode_useredit() {
	local cfg=$CFGROOT/useredit
	new_cfg "$cfg"
	cat > "$cfg/contextMenu.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8" ?>
<NotepadPlus>
	<ScintillaContextMenu>
		<Item MenuEntryName="Edit" MenuItemName="Undo"/>
		<Item MenuEntryName="Edit" MenuItemName="Redo"/>
		<Item id="0"/>
		<Item MenuEntryName="Edit" MenuItemName="Cut"/>
	</ScintillaContextMenu>
</NotepadPlus>
XML
	local before=$(md5 -q "$cfg/contextMenu.xml")

	qa_run useredit state "$cfg" || return 0
	qa_want useredit "state custom=1 tabcustom=0 items=4 tabitems=0" || true

	qa_run useredit2 dump "$cfg" || return 0
	qa_want useredit2 "edit popup=4: Undo#42003;Redo#42004;-;Cut#42001" || true

	local after=$(md5 -q "$cfg/contextMenu.xml")
	[[ $before == $after ]] || bad "useredit: the program rewrote the user's contextMenu.xml"
	say "    the user's file reads row for row and is left alone"
}

# broken — an unparseable file: no document, no custom menu, no box, and the
# process stays up (the reference sets no isAllLoaded flag the user would
# ever see for this file; the port keeps that Tier-4 note).
mode_broken() {
	local cfg=$CFGROOT/broken
	new_cfg "$cfg"
	print -r -- '<NotepadPlus><ScintillaContextMenu>' > "$cfg/contextMenu.xml"

	qa_run broken state "$cfg" || return 0
	qa_want broken "state custom=0 tabcustom=0 items=0 tabitems=0" || true

	# and the file is untouched: the bootstrap only writes when it is missing
	grep -q 'ScintillaContextMenu' "$cfg/contextMenu.xml" \
		|| bad "broken: the corrupt file was replaced — the chapter must leave an existing file alone"
	say "    a corrupt contextMenu.xml costs the custom popup and nothing else"
}

# dump — the shipped file, drawn: the two popups as the lines the reference's
# own create() would produce. 23 top-level rows with the three style folders
# (5/5/6), the Copy link rewrite on the Copy row, and the 17-row default tab
# popup with its 5/6/3/7/6 folders.
mode_dump() {
	local cfg=$CFGROOT/dump
	new_cfg "$cfg"
	qa_run dump dump "$cfg" || return 0

	qa_want dump "edit popup=23: Cut#42001;Copy#42002;Paste#42005;Delete#42006;Select All#42007;Begin/End Select#42020;Begin/End Select in Column Mode#42089;-;Style all occurrences of token[5];Style one token[5];Clear style[6];-;UPPERCASE#42016;lowercase#42017;-;Open File#42073;Search on Internet#42075;-;Toggle Single Line Comment#42022;Block Comment#42023;Block Uncomment#42047;-;Hide Lines#44042" || true
	qa_want dump "copylink popup=23: Cut#42001;Copy link#42082;" || true
	qa_want dump "edit folder[8]=Using 1st Style#43022;Using 2nd Style#43024;Using 3rd Style#43026;Using 4th Style#43028;Using 5th Style#43030" || true
	qa_want dump "edit folder[9]=Using 1st Style#43062;Using 2nd Style#43063;Using 3rd Style#43064;Using 4th Style#43065;Using 5th Style#43066" || true
	qa_want dump "edit folder[10]=Clear 1st Style#43023;Clear 2nd Style#43025;Clear 3rd Style#43027;Clear 4th Style#43029;Clear 5th Style#43031;Clear all Styles#43032" || true
	qa_want dump "tab popup=17: Close#41003;Close Multiple Tabs[5];Pin Tab#44048;Save#41006;Save As...#41008;Open into[6];Rename#41017;Move to Recycle Bin#41016;Reload#41014;Print#41010;-;Read-Only in Notepad++#42028;Read-Only Attribute in Windows#42033;-;Copy to Clipboard[3];Move Document[7];Apply Color to Tab[6]" || true
	say "    the two popups read row for row as the shipped file asks"
}

# tabctx — the optional file, on both roads: the boot (dump) and the resolve
# seam re-run inside one live process (tabctx). The fixture adds a folder of
# the user's own name to rows the reference's default tab popup also carries:
# the plugin row drops (no plugins here), the folder head keeps "My Close"
# (the positional rename is skipped for a custom file, localization.cpp:521-526),
# and the rows take the MAIN MENU's labels. The names below are the File
# menu's own words ("Close All but Active Document", Notepad_plus.rc:469), not
# the tab popup's shorter ones ("Close All BUT This") — the shipped file's
# comment says exactly that: "The values should be in English but not in
# translated language", and a name the menu does not have costs its row.
mode_tabctx() {
	local cfg=$CFGROOT/tabctx
	new_cfg "$cfg"
	cat > "$cfg/tabContextMenu.xml" <<'XML'
<?xml version="1.0" encoding="UTF-8" ?>
<NotepadPlus>
	<TabContextMenu>
		<Item MenuEntryName="File" MenuItemName="Close"/>
		<Item id="0"/>
		<Item FolderName="My Close" MenuEntryName="File" MenuItemName="Close All but Active Document"/>
		<Item FolderName="My Close" MenuEntryName="File" MenuItemName="Close All to the Right"/>
		<Item FolderName="My Close" id="0"/>
		<Item MenuEntryName="File" MenuItemName="Save"/>
		<Item PluginEntryName="MIME Tools" PluginCommandItemName="Base64 Encode"/>
	</TabContextMenu>
</NotepadPlus>
XML

	qa_run tabctx dump "$cfg" || return 0
	qa_want tabctx "state custom=1 tabcustom=1 items=37 tabitems=6" || true
	qa_want tabctx "tab popup=4: Close#41003;-;My Close[3];Save#41006" || true

	qa_run tabctx2 tabctx "$cfg" || return 0
	qa_want tabctx2 "state custom=1 tabcustom=1 items=37 tabitems=6" || true
	qa_want tabctx2 "tab popup=4: Close#41003;-;My Close[3];Save#41006" || true
	say "    the user's tabContextMenu.xml drives the tab popup, boot and re-run"
}

# editxml — Settings ▸ Editing Popup ContextMenu… (NppCommands.cpp:3526-3539):
# the pack's warning box, then the file itself opened in a new tab. The box is
# taken through the suite seam, so the run needs no click.
mode_editxml() {
	local cfg=$CFGROOT/editxml
	new_cfg "$cfg"
	qa_run editxml editxml "$cfg" || return 0

	qa_want editxml "editxml title=Editing contextMenu" || true
	qa_want editxml "text=Editing contextMenu.xml allows you to modify" || true
	qa_want editxml "opened=contextMenu.xml" || true
	say "    the road shows the pack's ContextMenuXmlEditWarning and opens the file"
}

# ---------------------------------------------------------------------------
# the run
# ---------------------------------------------------------------------------

mkdir -p "$LOGDIR" "$INSTDIR" "$CFGROOT"

snapshot_tree "$TREE_BEFORE"
md5 -q "$USERDIR/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"

MODES=("$@")
[[ ${#MODES[@]} == 0 ]] && MODES=("${ALL_MODES[@]}")

for m in "${MODES[@]}"; do
	one_at_a_time
	say "== $m"
	if ! typeset -f "mode_$m" > /dev/null; then
		bad "unknown mode '$m'"
		continue
	fi
	"mode_$m"
done

if [[ ${KEEP:-0} != 1 ]]; then
	rm -rf "$WORK"
else
	say "KEEP=1 — leaving $WORK in place (the logs and the config dirs)"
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

kill_all
[[ $(count_instances) == 0 ]] || bad "instances survived the final kill"

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 72 QA: all ${#MODES[@]} mode(s) passed, the user's tree and session are untouched"
else
	say "Phase 72 QA: $fail problem(s) — see above"
fi
exit $fail
