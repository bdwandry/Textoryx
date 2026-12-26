#!/bin/zsh
# qa/phase109/run.sh — the prototype harness: build, Wine, three plugins, claims.
#
# One phase, one measurement: the mirror-host bridge against three real PE
# plugins from the catalog, judged against the seven-item contract in
# docs/PLUGIN_BRIDGE_PLAN.md. Everything is measured from outside: the harness
# reads the daemon's log and the window server, never the prototype's opinion
# of itself.
#
# The three plugins are downloaded and SHA-256-pinned here, not committed:
# third-party binaries with third-party licenses do not live in this repo, and
# a pin that fails is a stop, not a shrug.
set -u
HERE=${0:a:h}
PORT=${HERE:h:h}
WORK=${NPP_QA_P109_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/p109.XXXXXX")}
WINE_ROOT=${NPP_QA_P109_WINE:-$WORK/wine}
# A stable prefix across runs: the first run pays wineboot's settling window
# (a plugin's dependency looks missing for a while after wineserver restarts —
# err 0x7e, measured), and every later run starts on a settled prefix instead
# of racing it again. Overridable for a clean-room run.
WINEPREFIX=${NPP_QA_P109_PREFIX:-${TMPDIR:-/tmp}/p109-prefix}
DATA_PORT=${NPP_QA_P109_DATA_PORT:-45711}
CTRL_PORT=${NPP_QA_P109_CTRL_PORT:-45712}
LOG=$WORK/daemon.log
ROWS=$WORK/claims.rows

say() { print -- "$*"; }
bad() { print -- "FAIL: $*" >&2; FAILURES=$((FAILURES + 1)); }
FAILURES=0

# ---- the three plugins, pinned -----------------------------------------------
#   nppAutoDetectIndent 2.3        Chocobo1/nppAutoDetectIndent   (MIT)
#   IndentByFold 0.7.3             ffes/indentbyfold              (GPL-3.0)
#   ElasticTabstops 1.5.0          mariusv-github/ElasticTabstops (MIT)
# They are the prototype's specimens: dialog-free text manipulators whose
# behaviour crosses the bridge, not endorsements of any of them.
declare -A URL SHA
URL[nppAutoDetectIndent.dll]=https://github.com/Chocobo1/nppAutoDetectIndent/releases/download/2.3/x64.zip
SHA[nppAutoDetectIndent.dll]=5d1982a3fb4609d74dde0deaf631526646d393fc26e6d7a11c72f9d0456d69f1
URL[IndentByFold.dll]=https://github.com/ffes/indentbyfold/releases/download/v0.7.3/IndentByFold-073-x64.zip
SHA[IndentByFold.dll]=a37aec05fc51433495462768ac572f30519ea8119db558ba3d4608eba32cd957
URL[ElasticTabstops.dll]=https://github.com/mariusv-github/ElasticTabstops/releases/download/v1.5.0/ElasticTabstops_x64_1.5.0.zip
SHA[ElasticTabstops.dll]=48f94a2691d0926ab0c6ac10e23d4a4cdc79b7fa468ed6b0b172fa8de79166fd

mkdir -p "$WORK/dlls"
DLLS=()
for dll in nppAutoDetectIndent.dll IndentByFold.dll ElasticTabstops.dll; do
	if [[ ! -f "$WORK/dlls/$dll" ]]; then
		say "--- fetching $dll"
		curl -sL -o "$WORK/$dll.zip" "${URL[$dll]}" || bad "fetch $dll"
		got=$(shasum -a 256 "$WORK/$dll.zip" | awk '{print $1}')
		[[ $got == ${SHA[$dll]} ]] || bad "$dll: sha256 $got is not the pinned ${SHA[$dll]}"
		python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" \
			"$WORK/$dll.zip" "$WORK/dlls" || bad "unzip $dll"
	fi
	DLLS+=("$WORK/dlls/$dll")
done

# ---- Wine: the dev copy of the bundle that phase 110 will ship inside --------
if [[ ! -x "$WINE_ROOT/bin/wine" ]]; then
	say "--- Wine: no copy at $WINE_ROOT — set NPP_QA_P109_WINE (the prototype does not ship Wine yet)"
	exit 2
fi
if [[ ! -d "$WINEPREFIX/drive_c" ]]; then
	say "--- Wine: initialising the prefix (once)"
	WINEPREFIX="$WINEPREFIX" WINEDEBUG=-all timeout 300 "$WINE_ROOT/bin/wine" wineboot \
		> "$WORK/wineboot.log" 2>&1 || bad "wineboot"
	sleep 5          # wineserver's restart settles; the stub retries cover the rest
fi

# ---- build --------------------------------------------------------------------
if [[ ! -x "$HERE/build/bridgedaemon" || ! -f "$HERE/build/stubhost.exe" ]]; then
	say "--- build"
	zsh "$HERE/build.sh" | tail -1
fi

# ---- run ----------------------------------------------------------------------
say "--- daemon + three plugins under Wine"
# A wineserver left behind by a previous run's killed wine process blocks every
# later wine launch with "a wine server seems to be running, but I cannot
# connect to it" — measured, and the reason every daemon-spawned stub failed
# while some manual ones slipped through between cleanups. Kill it by exact
# pid: pkill -f against this pattern was measured killing the harness's own
# shell, mechanism unknown, and an exact pid from a path-anchored pgrep cannot.
for p in $(pgrep -f "^${WINE_ROOT}/lib/wine" 2>/dev/null); do
	kill -9 "$p" 2>/dev/null
done
sleep 1
rm -f "$LOG"
WINEPREFIX="$WINEPREFIX" NPP_QA_WINEPREFIX="$WINEPREFIX" WINEDEBUG=err+all \
	"$HERE/build/bridgedaemon" --port "$DATA_PORT" --control "$CTRL_PORT" \
	--log "$LOG" --wine "$WINE_ROOT/bin/wine" \
	--stubexe "$HERE/build/stubhost.exe" > "$WORK/daemon-stdout.log" 2>&1 &
DAEMON=$!
sleep 2
python3 "$HERE/claims.py" "$CTRL_PORT" "$LOG" "$WINE_ROOT/bin/wine" \
	"$HERE/build/stubhost.exe" "$DATA_PORT" "$WINEPREFIX" "${DLLS[@]}" \
	> "$ROWS" 2> "$WORK/claims.err"
RC=$?
kill -9 "$DAEMON" 2>/dev/null
wait "$DAEMON" 2>/dev/null
pkill -f "Resources/wine/bin/wine" 2>/dev/null
for p in $(pgrep -f "^${WINE_ROOT}/lib/wine" 2>/dev/null); do
	kill -9 "$p" 2>/dev/null
done
sleep 1
[[ -s "$WORK/claims.err" ]] && sed 's/^/        /' "$WORK/claims.err" >&2
cat "$ROWS"

# ---- the claims, compared ------------------------------------------------------
python3 - "$HERE/expected.txt" "$ROWS" <<'PY'
import io, sys
want = [l.rstrip("\n") for l in io.open(sys.argv[1], encoding="utf-8")
        if l.strip() and not l.startswith("#")]
got = [l.rstrip("\n") for l in io.open(sys.argv[2], encoding="utf-8") if l.strip()]
bad = 0
if len(want) != len(got):
    print("FAIL: the run wrote %d row(s), the expected table has %d" % (len(got), len(want)))
    bad += 1
for i in range(min(len(want), len(got))):
    if want[i] != got[i]:
        print("FAIL: row %d\n  expected %s\n  got      %s" % (i + 1, want[i], got[i]))
        bad += 1
if bad == 0:
    print("all %d rows: the three plugins loaded, called the native editor, edited it, and died alone when killed" % len(want))
sys.exit(bad)
PY
[[ $? == 0 ]] || bad "the claims do not match expected.txt"

say ""
if [[ $FAILURES == 0 && $RC == 0 ]]; then
	say "Phase 109 QA: OK — the mirror host carries real PE plugins against the native editor"
else
	say "Phase 109 QA: $FAILURES failure(s), claims rc=$RC"
fi
exit $((FAILURES + RC))