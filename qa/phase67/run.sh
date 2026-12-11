#!/bin/zsh
# Phase-67 QA harness — the migrated Windows-style plugin, installed the way the
# migration guide tells an author to install it (TestFixtures/plugins-winstyle/,
# docs/PLUGIN_MIGRATION.md).
#
# The Phase-67 suite proves the fixture against a host it swaps in itself, on a
# throwaway plugin root and a redirected plugin Config dir. This script proves the
# same package against the host the *boot* builds, from the ordinary place:
#
#   1. snapshot the user's plugin tree and session.xml — as a *witness*, not a
#      target: nothing here writes into the user's config dir any more
#   2. build a throwaway userPath (/tmp/p67-qa/cfg) and copy
#      NppWinStylePlugin.bundle into <sandbox>/plugins
#   3. launch once per NPP_QA_PHASE67 mode with -settingsDir=<sandbox> (plus the
#      harness's own NPP_QA_INSTANCE_DIR), screenshot what the mode leaves on
#      screen, then end the instance with SIGTERM — the sandbox makes a clean exit
#      harmless, and one instance at a time plus a clean exit is what keeps the
#      user's Dock free of tiles (AGENTS.md hard constraint 8)
#   4. check the migrated plugin's own settings file round-trips across launches
#      and names the two folders the host answered
#   5. remove the package and the settings file
#   6. re-snapshot and refuse to call the run good unless both snapshots match
#
# The settings file is the interesting half of this phase: it is written by
# Windows-idiom code (two-call NPPM_GETPLUGINSCONFIGDIR, wchar_t -> UTF-8, `/`
# separators) and it has to land in the same folder, with the same contents, as a
# native plugin's would.
#
# Nothing here prints (the printer-safety rule) and nothing here touches the
# Windows reference — every shot is taken from the port.
#
# Usage:  ./run.sh              every mode, in the order the README lists
#         ./run.sh menu submenu only these modes (the install/uninstall dance
#                               still runs, so the tree ends up clean)
#
# Env:    KEEP=1   leave the plugin installed and the shots' logs in /tmp/p67-qa

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/DerivedData/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"
PKG="$(dirname "$APP")/NppWinStylePlugin.bundle"

# The user's own tree is a witness from Phase 73 on (see qa/phase66/run.sh for the
# full reason): the launches get -settingsDir=<sandbox>, so the plugin root, the
# plugin's Config file and the session live under /tmp/p67-qa, and the user's tree
# is only read — before and after, to prove it never moved.
USERDIR_REAL="$HOME/Library/Application Support/Notepad++"
USERDIR=/tmp/p67-qa/cfg
INSTDIR=/tmp/p67-qa/inst
ROOT="$USERDIR/plugins"
SETTINGS="$ROOT/Config/NppWinStylePlugin.ini"

OUT="$PORT/qa/phase67"
LOGDIR=/tmp/p67-qa
TREE_BEFORE=/tmp/p67-tree-before.txt
TREE_AFTER=/tmp/p67-tree-after.txt
TREE_REAL_BEFORE=/tmp/p67-tree-real-before.txt
TREE_REAL_AFTER=/tmp/p67-tree-real-after.txt
SESSION_BEFORE=/tmp/p67-session-before.md5
SESSION_AFTER=/tmp/p67-session-after.md5

# The main window's factory frame — the fallback crop when a mode's own
# p67-qa-frame: line is missing.
FALLBACK_FRAME=364,117,1000,672

# mode -> shot file, and mode -> which logged rect the crop comes from ("window"
# = the popup's own window, logged while the main thread is blocked in the menu
# tracking loop; "frame" = the main window).
typeset -A SHOT CROP
SHOT[menu]=port-plugins-menu.png        CROP[menu]=window
SHOT[submenu]=port-submenu.png          CROP[submenu]=window
SHOT[ready]=port-ready.png              CROP[ready]=frame
SHOT[hello]=port-hello.png              CROP[hello]=frame
SHOT[ping]=port-ping.png                CROP[ping]=frame
SHOT[config]=port-config.png            CROP[config]=frame
SHOT[config2]=port-config2.png          CROP[config2]=frame

# The order matters: the two config modes write the settings file the second one
# then reads back through setInfo, and the menu shots come first on a clean slate.
ALL_MODES=(menu submenu ready hello ping config config2)

fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }

# "config2" is the config mode again, in a new process: the point is that the
# plugin's constructor + setInfo read the file the previous run wrote.
mode_env() { [[ $1 == config2 ]] && print config || print $1; }

snapshot_tree() {
	( cd "$1" && find . -type f | sort | xargs md5 ) > "$2" 2>/dev/null
}

preflight() {
	[[ -x "$BIN" ]] || { say "no built app at $BIN"; exit 2; }
	[[ -d "$PKG" ]] || { say "no built plugin at $PKG — build the NppWinStylePlugin target first"; exit 2; }
	# The sandbox is built, not borrowed (see the header).
	mkdir -p "$ROOT" "$INSTDIR"

	if [[ -n $(pgrep -f "^[^ ]*/Contents/MacOS/Notepad") ]]; then
		say "a Notepad++ instance from this build tree is already running — quit it first,"
		say "or this harness would kill your session when it cleans up after a shot."
		exit 2
	fi

	mkdir -p "$OUT" "$LOGDIR"
	snapshot_tree "$ROOT" "$TREE_BEFORE"
	snapshot_tree "$USERDIR_REAL/plugins" "$TREE_REAL_BEFORE"
	md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
	say "plugin tree before:"; sed 's/^/    /' "$TREE_BEFORE" >&2
	say "session.xml before: $(cat "$SESSION_BEFORE")"

	# A stale package or settings file from an interrupted run would make the
	# shots lie, so both are cleared before the baseline is taken.
	if [[ -e "$SETTINGS" ]]; then
		say "note: removing a stale $SETTINGS from an earlier run"
		rm -f "$SETTINGS"
	fi
}

install_plugin() {
	rm -rf "$ROOT/NppWinStylePlugin.bundle"
	cp -R "$PKG" "$ROOT/"
	[[ -x "$ROOT/NppWinStylePlugin.bundle/Contents/MacOS/NppWinStylePlugin" ]] \
		|| { say "the copy into $ROOT did not produce a loadable bundle"; exit 2; }
	say "installed: $ROOT/NppWinStylePlugin.bundle"
}

# shoot <mode> — launch, wait for the hook, capture the mode's crop, SIGKILL.
shoot() {
	local mode=$1 png=${SHOT[$1]} log="$LOGDIR/$1.log"
	rm -f "$log"
	# NPP_QA_SKIP_SELFTEST: the shots have to come from a process with a live
	# plugin host. The suite tests the exit path, and NPPN_SHUTDOWN latches the
	# host for the rest of the process (PluginsManager.cpp:726-730), so a suite run
	# in the same process leaves every later plugin reaction deaf.
	NPP_QA_PHASE67="$(mode_env $mode)" NPP_QA_SKIP_SELFTEST=1 \
		NPP_QA_INSTANCE_DIR="$INSTDIR" "$BIN" -settingsDir="$USERDIR" -nosession > "$log" 2>&1 &
	local pid=$!

	# With the suite out of the way the hook's own 0.8 s delay is the only wait.
	# Window modes also wait for the popup's rect, logged 0.9 s into a loop that
	# never returns.
	local want="p67-qa: "
	[[ ${CROP[$mode]} == window ]] && want="p67-qa-window:"
	local i
	for i in {1..80}; do
		grep -q "$want" "$log" && break
		sleep 0.5
	done
	grep -q "$want" "$log" || bad "$mode: no '$want' in $log (the plugin did not load, or the hook did not run)"
	sleep 1.5

	local region
	if [[ ${CROP[$mode]} == window ]]; then
		region=$(grep "p67-qa-window:" "$log" | tail -1 \
			| sed -nE 's/.*rect=(-?[0-9]+),(-?[0-9]+),(-?[0-9]+),(-?[0-9]+).*/\1,\2,\3,\4/p')
	else
		region=$(grep "p67-qa-frame:" "$log" | tail -1 \
			| sed -nE 's/.*p67-qa-frame: (-?[0-9]+),(-?[0-9]+),(-?[0-9]+),(-?[0-9]+).*/\1,\2,\3,\4/p')
	fi
	[[ -z $region ]] && region=$FALLBACK_FRAME

	screencapture -x -o -R"$region" "$OUT/$png"
	# SIGTERM (the instance is sandboxed, so its clean exit writes the sandbox);
	# SIGKILL only what ignores it. See the header and AGENTS.md hard constraint 8.
	kill -TERM "$pid" 2>/dev/null
	for i in {1..20}; do
		[[ -z $(pgrep -f "^[^ ]*/Contents/MacOS/Notepad") ]] && break
		sleep 0.5
	done
	pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
	sleep 1

	say "--- $mode  crop=$region  shot=$png"
	grep "p67-qa" "$log" | sed 's/^.*Notepad++\[[0-9]*:[0-9]*\] //' | sed 's/^/    /' >&2
	[[ -s "$OUT/$png" ]] || bad "$mode: $png is empty"
}

check_log() {
	local mode=$1 want=$2
	grep -q "$want" "$LOGDIR/$mode.log" \
		|| bad "$mode: '$want' is not in the log — $(grep 'p67-qa' "$LOGDIR/$mode.log" | head -2)"
}

# The settings file, read from the file the migrated plugin wrote in the sandbox's
# plugin Config dir. $2 is the runs= the file must carry at that point.
check_settings_file() {
	local what=$1 want_runs=$2
	if [[ ! -f $SETTINGS ]]; then
		bad "$what: the plugin wrote no $SETTINGS"
		return
	fi
	grep -q "^runs=$want_runs\$" "$SETTINGS" \
		|| bad "$what: $SETTINGS does not say runs=$want_runs — $(grep '^runs=' "$SETTINGS")"
	# The two folders the host answered, in the exact shape the plugin wrote them:
	# this is NPPM_GETPLUGINSCONFIGDIR and NPPM_GETPLUGINHOMEPATH surviving the
	# wchar_t -> UTF-8 conversion, over the real paths the host answered.
	grep -q "^# config dir : $ROOT/Config\$" "$SETTINGS" \
		|| bad "$what: the config dir line is not the real one — $(grep '^# config dir' "$SETTINGS")"
	grep -q "^# plugin home: $ROOT\$" "$SETTINGS" \
		|| bad "$what: the plugin home line is not the real one — $(grep '^# plugin home' "$SETTINGS")"
	say "$what: NppWinStylePlugin.ini says runs=$want_runs, with both host paths intact"
}

# ---------------------------------------------------------------------------
preflight

MODES=("$@")
[[ ${#MODES[@]} -eq 0 ]] && MODES=($ALL_MODES)
for m in $MODES; do
	[[ -n ${SHOT[$m]:-} ]] || { say "unknown mode '$m' — known: ${ALL_MODES[*]}"; exit 2; }
done

install_plugin
say ""

for m in $MODES; do
	shoot $m

	# What each mode owes the run, in the order the modes run.
	if [[ $m == menu ]]; then
		check_log menu "winstyle=1"
		check_log menu "Migrated Hello"
		check_log menu "Ping Peer"
		check_log menu "Write Config File"
	fi
	if [[ $m == submenu ]]; then
		# §9 of the guide: Windows' Ctrl+Alt+Shift + K/Q renders as ⌥⇧⌘K / ⌥⇧⌘Q.
		check_log submenu "⌥⇧⌘K"
		check_log submenu "⌥⇧⌘Q"
	fi
	if [[ $m == ready ]]; then
		check_log ready "NppWinStylePlugin 2.0.0 is ready"
	fi
	if [[ $m == hello ]]; then
		check_log hello "doc='NppWinStylePlugin 2.0.0: the Windows source, unchanged'"
	fi
	if [[ $m == ping ]]; then
		check_log ping "delivered=1 answer=2.0.0"
	fi
	if [[ $m == config ]]; then
		check_log config "(run 1)"
		check_settings_file "after config" 1
	fi
	if [[ $m == config2 ]]; then
		check_log config2 "(run 2)"
		check_settings_file "after config2" 2
	fi
done

say ""
if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving the plugin installed and $SETTINGS in place"
	say "remove both with:  rm -rf '$ROOT/NppWinStylePlugin.bundle' '$SETTINGS'"
else
	rm -rf "$ROOT/NppWinStylePlugin.bundle"
	rm -f "$SETTINGS"
	say "uninstalled: the package and the plugin's settings file are gone"
fi

snapshot_tree "$ROOT" "$TREE_AFTER"
snapshot_tree "$USERDIR_REAL/plugins" "$TREE_REAL_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

say ""
if diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" > /dev/null; then
	say "user's plugin tree: identical to before"
else
	bad "the USER's plugin tree changed:"
	diff -u "$TREE_REAL_BEFORE" "$TREE_REAL_AFTER" | sed 's/^/    /' >&2
fi
if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "sandbox plugin tree: identical to before"
else
	# the harness's own tree — its plugin Config dir is what the run writes, so this
	# is a note; the user's tree above is the one that must not move
	say "sandbox plugin tree changed (its own doing — the Config dir it wrote):"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "session.xml after: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — a snapshot tick wrote a shot's document"
fi

pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 67 QA: all ${#MODES[@]} mode(s) captured, the user's tree and session are untouched"
else
	say "Phase 67 QA: $fail problem(s) — see above"
fi
exit $fail
