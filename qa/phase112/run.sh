#!/bin/zsh
# qa/phase112/run.sh — the install road, measured end to end.
#
# The owner's decision replaced the standing deviation ("the port does not
# fetch and run third-party machine code"): the port fetches INTO THE BRIDGE
# SANDBOX ONLY, verified, and only on the plugin road. This harness drives that
# road headlessly through the bridge's control channel — the same method the
# Admin dialog's Install button calls — and reads every claim from outside: the
# bridge's log, bridge.json on disk, and the stub that loads when the road
# finishes.
#
# The claims:
#   install ok            the catalog entry downloaded, its package extracted
#                         under bridge-installed/, registered, stub spawned.
#   pin recorded          the SHA-256 the road recorded at first install.
#   stub loaded           the registered plugin's stub came up under Wine.
#   pin refusal           the same version downloaded again with a different
#                         hash is REFUSED — the tamper road.
#   remove                the road kills the stub, drops the registration and
#                         the pin, and deletes the directory.
set -u
HERE=${0:a:h}
PORT=${HERE:h:h}
WORK=${NPP_QA_P112_WORK:-$(mktemp -d "${TMPDIR:-/tmp}/p112.XXXXXX")}
WINE_ROOT=${NPP_QA_P109_WINE:-/nonexistent}
BIN="$PORT/build/Products/Debug/Textoryx.app/Contents/MacOS/Textoryx"
STUB="$PORT/qa/phase109/build/stubhost.exe"
CFG="$WORK/cfg"; INST="$WORK/inst"; LOG="$WORK/app.log"
ROWS="$WORK/claims.rows"
mkdir -p "$CFG" "$INST"

say() { print -- "$*"; }
bad() { print -- "FAIL: $*" >&2; FAILURES=$((FAILURES + 1)); }
FAILURES=0

# The catalog entry the road installs: read from the repository's own catalog,
# the same record the Admin dialog's Available tab lists.
CATALOG="$PORT/Resources/plugins/Config/nppPluginList.json"
read -r CNAME CREPO CVER <<EOF
$(python3 - "$CATALOG" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for p in d.get("npp-plugins", []):
    nm = p.get("display-name") or p.get("name") or ""
    if "Auto Detect" in nm:
        repo = p.get("repository") or ""
        if repo.startswith("http"):
            print("AutoDetectIndent", repo, p.get("version") or "0")
            break
PY
)
EOF
[[ -n $CREPO && $CREPO == http* ]] || { say "no catalog entry found"; exit 2; }
say "--- catalog entry: $CNAME $CVER"

# An empty bridge.json: the bridge comes up with no stubs and its control
# channel alive; the install road is what puts the first plugin in.
printf '{"plugins": []}\n' > "$CFG/bridge.json"

if [[ ! -x "$WINE_ROOT/bin/wine" ]]; then
	say "--- no Wine at $WINE_ROOT — set NPP_QA_P109_WINE (the dev copy)"
	exit 2
fi
if [[ ! -d "$CFG/wine-prefix/drive_c" ]]; then
	WINEPREFIX="$CFG/wine-prefix" WINEDEBUG=-all timeout 300 "$WINE_ROOT/bin/wine" wineboot \
		> "$WORK/wineboot.log" 2>&1 || bad "wineboot"
	sleep 3
fi

say "--- app launch; the install road is driven over the control channel"
rm -f "$LOG"
( cd /private/tmp && exec env PWD=/private/tmp NPP_QA_NO_DOCK=1 \
	NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$INST" \
	NPP_QA_P110_WINE="$WINE_ROOT/bin/wine" NPP_QA_P110_STUB="$STUB" \
	"$BIN" "-settingsDir=$CFG" -nosession ) < /dev/null >> "$LOG" 2>&1 &
APP=$!
sleep 3

python3 - "$LOG" "$ROWS" "$CFG/bridge.json" "$CNAME" "$CREPO" "$CVER" <<'PY'
import json, re, socket, sys, time
log, rows, bridge, cname, repo, ver = sys.argv[1:7]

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

mc = wait(r"bridge: start: bridge up, \d+ slot\(s\), data port \d+ ctrl port (\d+)", 30)
if not mc:
    print("P112: no-bridge")
    sys.exit(1)
c = socket.create_connection(("127.0.0.1", int(mc.group(1))), timeout=15)

def cmd(line, wait_s=1.0):
    c.sendall((line + "\n").encode())
    time.sleep(wait_s)

out = []
cmd("INSTALL %s %s %s" % (cname, repo, ver), 2.0)
ok = wait(r"bridge: install: ok name=%s" % re.escape(cname), 120)
out.append("P112: install ok=%d" % int(bool(ok)))

bj = json.load(open(bridge))
inst = (bj.get("installs") or {}).get(cname) or {}
out.append("P112: pin recorded=%d" % int(bool(inst.get("sha256"))))
pl = [p for p in bj.get("plugins", []) if p.get("name") == cname]
sandboxed = bool(pl) and "bridge-installed" in (pl[0].get("path") or "")
out.append("P112: registered sandboxed=%d" % int(sandboxed))

loaded = wait(r"bridge: stub=\d+ loaded name=", 90)
out.append("P112: stub loaded=%d" % int(bool(loaded)))

# the tamper road: the same version, a different hash, refused.
bj["installs"][cname]["sha256"] = "0" * 64
json.dump(bj, open(bridge, "w"), indent=1)
cmd("INSTALL %s %s %s" % (cname, repo, ver), 2.0)
ref = wait(r"bridge: install: refused pin-mismatch name=%s" % re.escape(cname), 120)
out.append("P112: pin refusal=%d" % int(bool(ref)))

# the removal road: stub down, registration and pin gone, directory deleted.
cmd("REMOVE %s" % cname, 1.5)
rm = wait(r"bridge: install: removed name=%s" % re.escape(cname), 30)
bj = json.load(open(bridge))
clean = (not [p for p in bj.get("plugins", []) if p.get("name") == cname]
         and cname not in (bj.get("installs") or {}))
out.append("P112: remove ok=%d clean=%d" % (int(bool(rm)), int(clean)))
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
    print("all %d rows: the install road fetches, pins, registers, loads, refuses and removes" % len(want))
sys.exit(bad)
PY
[[ $? == 0 ]] || bad "the claims do not match expected.txt"

say ""
if [[ $FAILURES == 0 ]]; then
	say "Phase 112 QA: OK — the install road is honest in both directions"
else
	say "Phase 112 QA: $FAILURES failure(s)"
fi
exit $FAILURES