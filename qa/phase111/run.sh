#!/bin/zsh
# qa/phase111/run.sh — the routing phase: bridged commands in the menu, dispatched,
# editing the live buffer, with their check state landing on their own rows.
#
# The measurement is of the LIVE menu model: with NPP_QA_MENU_DUMP=Plugins the
# dispatcher builds the Plugins popup once the bridge has loaded and dumps its
# rows (the same model the owner-drawn popup draws from), and the control
# channel drives SET / DOC / INVOKE / PROV so every claim is read from outside
# the process: the rows in the model, the indent before and after a bridged
# command, the check state a plugin sets on itself, and the window server for
# Wine's dialog (which must stay at zero, as phase 110 pinned it).
set -u
HERE=${0:a:h}
PORT=${HERE:h:h}
WORK=${NPP_QA_P111_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/p111.XXXXXX")}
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

# ---- the two catalog plugins, pinned (the same pins phase 110 uses) ----------
declare -A URL SHA
URL[indentbyfold]=https://github.com/ffes/indentbyfold/releases/download/v0.7.3/IndentByFold-073-x64.zip
SHA[indentbyfold]=a37aec05fc51433495462768ac572f30519ea8119db558ba3d4608eba32cd957
URL[autodetect]=https://github.com/Chocobo1/nppAutoDetectIndent/releases/download/2.3/x64.zip
SHA[autodetect]=5d1982a3fb4609d74dde0deaf631526646d393fc26e6d7a11c72f9d0456d69f1
mkdir -p "$WORK/dlls"
for k in indentbyfold autodetect; do
	[[ -f "$WORK/dlls/$k.zip" ]] || {
		curl -sL -o "$WORK/dlls/$k.zip" "${URL[$k]}" || bad "fetch $k"
		got=$(shasum -a 256 "$WORK/dlls/$k.zip" | awk '{print $1}')
		[[ $got == ${SHA[$k]} ]] || bad "$k: sha256 $got is not the pin"
		python3 -c "import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" \
			"$WORK/dlls/$k.zip" "$WORK/dlls" || bad "unzip $k"
	}
done
IBF="$WORK/dlls/IndentByFold.dll"
ADI="$WORK/dlls/nppAutoDetectIndent.dll"
[[ -f $IBF && -f $ADI ]] || { say "missing plugin dlls"; exit 2; }

python3 - "$CFG" "$IBF" "$ADI" <<'PY'
import json, sys
cfg, ibf, adi = sys.argv[1:4]
json.dump({"plugins": [
    {"name": "Indent By Fold", "path": ibf, "enabled": True},
    {"name": "Auto Detect Indention", "path": adi, "enabled": True},
]}, open(cfg + "/bridge.json", "w"), indent=1)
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

say "--- app launch with the bridge and the menu-dump seam"
rm -f "$LOG"
( cd /private/tmp && exec env PWD=/private/tmp NPP_QA_NO_DOCK=1 \
	NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$INST" \
	NPP_QA_P110_WINE="$WINE_ROOT/bin/wine" NPP_QA_P110_STUB="$STUB" \
	NPP_QA_MENU_DUMP=Plugins \
	"$BIN" "-settingsDir=$CFG" -nosession ) < /dev/null >> "$LOG" 2>&1 &
APP=$!
sleep 3

python3 - "$LOG" "$ROWS" <<'PY'
import re, socket, sys, time
import dialog_monitor as _dm
log, rows = sys.argv[1], sys.argv[2]
baseline = _dm.baseline()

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

out = []
ibf = wait(r"bridge: stub=(\d+) loaded name=&Indent By Fold", 90)
adi = wait(r"bridge: stub=(\d+) loaded name=Auto Detect Indention", 60)
if not ibf or not adi:
    print("P111: no-load")
    sys.exit(1)
ibf_slot, adi_slot = ibf.group(1), adi.group(1)

# the menu model: the bridge's rows, in it
end = time.time() + 60
sub_rows = []
while time.time() < end and not sub_rows:
    sub_rows = [l for l in lines() if "p111 row:" in l and "menu=&Indent By Fold" in l]
    if not sub_rows:
        time.sleep(0.5)
out.append("P111: menu-bridge-submenu rows=%d" % len(sub_rows))
auto_rows = [l for l in lines() if "p111 row:" in l and "menu=Auto Detect Indention" in l]
out.append("P111: menu-autosubmenu rows=%d" % len(auto_rows))

# the control channel: text in, command in, buffer changed
mc = wait(r"bridge: start: bridge up, \d+ slot\(s\), data port \d+ ctrl port (\d+)", 10)
ctrl = int(mc.group(1)) if mc else None
if ctrl is None:
    print("\n".join(out)); sys.exit(1)
c = socket.create_connection(("127.0.0.1", ctrl), timeout=10)

def cmd(line, wait_s=1.0):
    c.sendall((line + "\n").encode())
    time.sleep(wait_s)

cmd("PROV", 0.8)
cmd("SET   alpha\\n\\t\\tbeta\\n\\ngamma\\n", 1.0)
cmd("DOC", 1.0)
m = wait(r"bridge: ctrl doc len=(\d+) lines=(\d+) indent0=(\d+) indent1=(\d+)", 10)
before = (m.group(3), m.group(4)) if m else ("?", "?")
cmd("INVOKE %s 0" % ibf_slot, 2.0)
md = wait(r"bridge: stub=%s done cmd=" % ibf_slot, 12)
cmd("DOC", 1.0)
m = wait(r"bridge: ctrl doc len=\d+ lines=\d+ indent0=(\d+) indent1=(\d+)", 10)
after = (m.group(1), m.group(2)) if m else ("?", "?")
out.append("P111: edit indent0 %s->%s indent1 %s->%s done=%d"
           % (before[0], after[0], before[1], after[1], int(bool(md))))

# the check state a plugin sets on itself, landing on its own row's machinery
cmd("INVOKE %s 0" % adi_slot, 1.5)
mk = wait(r"bridge: stub=%s nppm=2064 cmd=\d+ checked=\d+" % adi_slot, 10)
cmd("PROV", 1.0)
# The plugin disables itself, so the check it sends is 0: the claim is that the
# message arrived and the bridge recorded the state the plugin set, whatever
# it is — not that it is 1.
mp = wait(r"prov2: name=Auto Detect Indention.*checks=\[", 10)
out.append("P111: check msg=%d prov-recorded=%d" % (int(bool(mk)), int(bool(mp))))

dlg = [n for n in _dm.wine_dialog_windows() if n not in baseline]
out.append("P111: wine-dialog-windows=%d" % len(dlg))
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
    print("all %d rows: the bridge's commands are in the menu, dispatched, and they edit" % len(want))
sys.exit(bad)
PY
[[ $? == 0 ]] || bad "the claims do not match expected.txt"

say ""
if [[ $FAILURES == 0 ]]; then
	say "Phase 111 QA: OK — routing carries bridged commands into the surface"
else
	say "Phase 111 QA: $FAILURES failure(s)"
fi
exit $FAILURES