#!/bin/zsh
# Phase-103 QA harness — the automatic update's app-side and helper-side
# mechanics, headlessly: the request watcher (never / quit), and the helper's
# feed fetch + compare on the no-update path. Every launch is sandboxed
# (-settingsDir + NPP_QA_INSTANCE_DIR) and killed on every exit path, and no
# step touches the owner's real settings tree.
#
# Usage:  ./run.sh          every step
#         ./run.sh never    only these steps
set -u
PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
SRC_APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$SRC_APP/Contents/MacOS/Textoryx"
HELPER="$SRC_APP/Contents/Resources/updater/gup"
WORK=/tmp/p103-qa
fail=0
say() { print -u2 -- "$@"; }
bad() { fail=$((fail + 1)); print -u2 -- "FAIL: $*"; }
kill_all() {
	pkill -9 -f "^[^ ]*/Contents/MacOS/Textoryx" 2>/dev/null
	pkill -9 -f "updater/gup" 2>/dev/null
	sleep 1
}
trap 'kill_all' EXIT INT TERM HUP

mkdir -p "$WORK"

want() { [[ $# == 0 ]] || { for a in "$@"; do [[ $a == "$1" ]] && return 0; done; return 1; }; }

# ---------------------------------------------------------------------------
# never — the watcher applies update-never.request: the mode goes off and is
# saved (NPPM_DISABLEAUTOUPDATE in file form).
# ---------------------------------------------------------------------------
if want "$@" never; then
	kill_all
	cfg=$WORK/cfg-never; rm -rf "$cfg"; mkdir -p "$cfg"
	log=$WORK/never.log; rm -f "$log"
	NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR=$WORK/inst-never \
		"$BIN" -settingsDir="$cfg" -nosession > "$log" 2>&1 &
	pid=$!
	for i in {1..40}; do grep -q "p103-qa: watching" "$log" && break; sleep 0.5; done
	echo 1 > "$cfg/update-never.request"
	for i in {1..20}; do grep -q "never-applied" "$log" && break; sleep 0.5; done
	grep -q "never-applied" "$log" || bad "never: the watcher never applied the request"
	grep -q 'autoUpdateMode="0"' "$cfg/config.xml" 2>/dev/null \
		|| bad "never: config.xml did not record the disabled mode"
	kill -9 $pid 2>/dev/null; kill_all
	say "never: ok"
fi

# ---------------------------------------------------------------------------
# quit — the watcher applies update-quit.request: the session ends gracefully
# and the exit-time updater is skipped for the handoff.
# ---------------------------------------------------------------------------
if want "$@" quit; then
	kill_all
	cfg=$WORK/cfg-quit; rm -rf "$cfg"; mkdir -p "$cfg"
	log=$WORK/quit.log; rm -f "$log"
	NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR=$WORK/inst-quit \
		"$BIN" -settingsDir="$cfg" -nosession > "$log" 2>&1 &
	pid=$!
	for i in {1..40}; do grep -q "p103-qa: watching" "$log" && break; sleep 0.5; done
	echo 1 > "$cfg/update-quit.request"
	for i in {1..40}; do ! kill -0 $pid 2>/dev/null && break; sleep 0.5; done
	kill -0 $pid 2>/dev/null && bad "quit: the app did not end on the request"
	grep -q "quit-requested" "$log" || bad "quit: no quit-requested log line"
	grep -q "exit-road skipped" "$log" || bad "quit: the exit road did not skip for the handoff"
	kill_all
	say "quit: ok"
fi

# ---------------------------------------------------------------------------
# feed — the helper fetches the feed and compares on the no-update path (a stub
# reporting an older tag => nothing newer => silent, logged to winup.log).
# ---------------------------------------------------------------------------
if want "$@" feed; then
	kill_all
	stub=$WORK/feed.json; rm -f "$stub"
	printf '{"tag_name":"v0.0.1","assets":[{"name":"textoryx.0.0.1.portable.arm64.zip","browser_download_url":"https://example.invalid/x.zip","digest":"sha256:0"}]}' > "$stub"
	python3 -m http.server 8791 --directory "$WORK" > /dev/null 2>&1 &
	srv=$!
	sleep 1
	rm -f "${TMPDIR:-/tmp}/winup.log"
	"$HELPER" -v1.0.9 -infoUrl=http://127.0.0.1:8791/feed.json \
		-errLogPath="$WORK/cfg-never/log/securityError.log" > /dev/null 2>&1
	kill $srv 2>/dev/null
	tail -3 "${TMPDIR:-/tmp}/winup.log" 2>/dev/null | grep -q "nothing newer than 1.0.9" \
		|| bad "feed: the helper did not report the no-update verdict"
	kill_all
	say "feed: ok"
fi

kill_all
[[ $fail == 0 ]] && { say "Phase 103: OK"; exit 0; }
say "Phase 103: $fail failure(s)"
exit 1
