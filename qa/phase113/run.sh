#!/bin/zsh
# qa/phase113/run.sh — dialog islands: a plugin's windows stay with the app.
#
# Phase 113's claim is contract item 6 for the plugin road: a bridged plugin's
# own windows (its dialogs) are islands — positioned inside the app's frame,
# closed when the app leaves the front, restored when it comes back, and never
# floating over other applications' windows. The measurement is of the window
# server's own list (qa/phase110/dialog_monitor's all_windows), from outside
# the process, against a real plugin dialog: Indent By Fold's "About..." is
# invoked through the bridge, which opens a wine-owned window; everything
# after that is read from the window server.
#
# The specimen's commands all carry _cmdID 0, so the invoke is by INDEX — the
# protocol the stub speaks since phase 113 (an id-based lookup cannot tell
# such a plugin's commands apart; measured).
set -u
HERE=${0:a:h}
PORT=${HERE:h:h}
WORK=${NPP_QA_P113_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/p113.XXXXXX")}
WINE_ROOT=${NPP_QA_P109_WINE:-/nonexistent}
BIN="$PORT/build/Products/Debug/Textoryx.app/Contents/MacOS/Textoryx"
STUB="$PORT/qa/phase109/build/stubhost.exe"
CFG="$WORK/cfg"; INST="$WORK/inst"; LOG="$WORK/app.log"
ROWS="$WORK/claims.rows"
mkdir -p "$CFG" "$INST"
export PYTHONPATH="$HERE${PYTHONPATH:+:$PYTHONPATH}:$PORT/qa/phase110"

say() { print -- "$*"; }
bad() { print -- "FAIL: $*" >&2; FAILURES=$((FAILURES + 1)); }
FAILURES=0

DLLDIR="$WORK/dll"
mkdir -p "$DLLDIR"
ZIP="$WORK/indentbyfold.zip"
[[ -f $DLLDIR/IndentByFold.dll ]] || {
	curl -sL -o "$ZIP" https://github.com/ffes/indentbyfold/releases/download/v0.7.3/IndentByFold-073-x64.zip || bad "fetch"
	got=$(shasum -a 256 "$ZIP" | awk '{print $1}')
	[[ $got == a37aec05fc51433495462768ac572f30519ea8119db558ba3d4608eba32cd957 ]] || bad "sha256 mismatch"
	python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" "$ZIP" "$DLLDIR"
}
IBF="$DLLDIR/IndentByFold.dll"

python3 - "$CFG" "$IBF" <<'PY'
import json, sys
cfg, ibf = sys.argv[1:3]
json.dump({"plugins": [{"name": "Indent By Fold", "path": ibf, "enabled": True}]},
          open(cfg + "/bridge.json", "w"), indent=1)
PY

if [[ ! -x "$WINE_ROOT/bin/wine" ]]; then
	say "--- no Wine at $WINE_ROOT — set NPP_QA_P109_WINE (the dev copy)"
	exit 2
fi
if [[ ! -d "$CFG/wine-prefix/drive_c" ]]; then
	WINEPREFIX="$CFG/wine-prefix" WINEDEBUG=-all timeout 300 "$WINE_ROOT/bin/wine" wineboot \
		> "$WORK/wineboot.log" 2>&1 || bad "wineboot"
	sleep 3
fi

say "--- app launch; the island road is driven over the control channel"
rm -f "$LOG"
( cd /private/tmp && exec env PWD=/private/tmp NPP_QA_NO_DOCK=1 \
	NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$INST" \
	NPP_QA_P110_WINE="$WINE_ROOT/bin/wine" NPP_QA_P110_STUB="$STUB" \
	"$BIN" "-settingsDir=$CFG" -nosession ) < /dev/null >> "$LOG" 2>&1 &
APP=$!
sleep 3

python3 - "$LOG" "$ROWS" <<'PY'
import os, re, socket, subprocess, sys, time
import dialog_monitor as dm
log, rows = sys.argv[1], sys.argv[2]

def lines():
    try:
        return open(log, errors="replace").read().splitlines()
    except OSError:
        return []

def wait(pat, secs):
    rx = re.compile(pat)
    end = time.time() + secs
    while time.time() < end:
        for l in lines():
            m = rx.search(l)
            if m:
                return m
        time.sleep(0.2)
    return None

def wine_windows():
    return [w for w in dm.all_windows() if w["owner"].lower().startswith("wine")]

def app_window():
    best = None
    for w in dm.all_windows():
        if "textoryx" in w["owner"].lower():
            b = w["bounds"]
            area = b[2] * b[3]
            if best is None or area > best[2] * best[3]:
                best = b
    return best

def inside(isl, app, tol=2):
    x, y, w, h = isl
    ax, ay, aw, ah = app
    return (x >= ax - tol and y >= ay - tol and
            x + w <= ax + aw + tol and y + h <= ay + ah + tol)

mc = wait(r"bridge: start: bridge up, \d+ slot\(s\), data port \d+ ctrl port (\d+)", 30)
if not mc:
    print("P113: no-bridge")
    sys.exit(1)
c = socket.create_connection(("127.0.0.1", int(mc.group(1))), timeout=15)

def cmd(line, wait_s=1.0):
    c.sendall((line + "\n").encode())
    time.sleep(wait_s)

ibf = wait(r"bridge: stub=(\d+) loaded name=&Indent By Fold", 90)
if not ibf:
    print("P113: no-load")
    sys.exit(1)
slot = ibf.group(1)

# open the plugin's dialog: index 4 is "About..." in its FuncItem list
cmd("INVOKE %s 4" % slot, 2.0)
isl = wait(r"bridge: isl stub=\d+ hwnd=\d+ title=(.+)", 30)
out = ["P113: island reported=%d" % int(bool(isl))]
if not isl:
    print("\n".join(out))
    sys.exit(1)
time.sleep(1.0)

ww = wine_windows()
aw = app_window()
contained = bool(ww and aw and all(inside(w["bounds"], aw) for w in ww))
out.append("P113: island contained=%d (windows=%d)" % (int(contained), len(ww)))

# the app window moves; the island must follow into the new frame
before = ww[0]["bounds"] if ww else None
cmd("PROV", 0.5)          # is the control channel still alive after INVOKE?
cmd("MOVEFRAME 600 -300", 1.5)
time.sleep(2.5)
ww2 = wine_windows()
aw2 = app_window()
moved = bool(ww2 and before and ww2[0]["bounds"] != before)
still = bool(ww2 and aw2 and all(inside(w["bounds"], aw2) for w in ww2))
out.append("P113: island followed=%d still-contained=%d" % (int(moved), int(still)))

# the app leaves the front: the islands hide with it
subprocess.run(["osascript", "-e", 'tell application "Finder" to activate'],
               capture_output=True)
time.sleep(6.0)
hidden = len(wine_windows()) == 0
out.append("P113: island hidden-on-deactivate=%d" % int(hidden))

# and comes back: the islands return with it
pid = None
for l in lines():
    m = re.search(r"bridge: start: stub=\d+ pid=(\d+)", l)
    if m:
        pid = m.group(1)
if pid:
    subprocess.run(["osascript", "-e",
                    'tell application "System Events" to set frontmost of '
                    'first process whose unix id is %s to true' % pid],
                   capture_output=True)
    time.sleep(2.0)
restored = len(wine_windows()) >= 1
out.append("P113: island restored-on-reactivate=%d" % int(restored))

err = [w for w in dm.all_windows()
       if w["owner"].lower().startswith("wine") and "program error" in w["title"].lower()]
out.append("P113: wine-program-error-windows=%d" % len(err))
c.close()
with open(rows, "w", encoding="utf-8") as fh:
    fh.write("\n".join(out) + "\n")
PY
cat "$ROWS"

pkill -f "^$BIN" 2>/dev/null
sleep 2
for p in $(grep -a -o "bridge: start: stub=[0-9]* pid=[0-9]*" "$LOG" 2>/dev/null | grep -a -o "pid=[0-9]*" | cut -d= -f2); do
	kill -9 "$p" 2>/dev/null
done
sleep 1
for p in $(pgrep -f "^$WINE_ROOT/lib/wine" 2>/dev/null); do kill -9 "$p" 2>/dev/null; done
sleep 1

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
    print("all %d rows: the plugin's dialogs stay with the app" % len(want))
sys.exit(bad)
PY
[[ $? == 0 ]] || bad "the claims do not match expected.txt"

say ""
if [[ $FAILURES == 0 ]]; then
	say "Phase 113 QA: OK — the islands stay with the app"
else
	say "Phase 113 QA: $FAILURES failure(s)"
fi
exit $FAILURES