#!/usr/bin/env python3
"""Phase 77 — the performance matrix: measure the Release build, then hold it to budgets.

What is measured, and why it is the Release bundle
--------------------------------------------------
Startup, file open, session restore and memory, on fixtures whose digests are pinned in
golden/fixtures.tsv. Everything here runs against the Release bundle in `build/DerivedData`
— the one directory the project pins as its product location, so the Xcode build button,
`xcodebuild` and this harness all read the same tree — because the Debug bundle the suite
family uses is built `-O0`: its numbers describe the absence of optimization, not the
product. `perf.py` refuses a non-Release bundle.

Wine is deliberately not measured. The reference on this machine is the user's own running
CrossOver `notepad++.exe`; launching a second copy to time it would steal focus and add
windows to their screen, and a Wine number would not be the authority anyway — the
reference's SOURCE is (see `largefile.py contract` and `hotpaths.py`). Where this phase
needs to know what the original costs, it asks what the original *does*; where a cost lives
inside the vendored engine it says so, and says which file.

Absolute times are not pinned
-----------------------------
Wall-clock numbers on a laptop move by tens of percent with thermals and whatever else is
running, so a golden that says "opening mid.txt takes 0.041 s" would fail for reasons that
have nothing to do with the code. The budgets in golden/budget.tsv are therefore mostly
*shape* invariants, derived from the raw measurements by `derive_metrics()`:

    open.linear_ratio_16_64     4x the bytes may cost at most ~6x the time
                                (a quadratic loader would cost 16x — this is the budget
                                that catches a loader regression, and machine load barely
                                moves a ratio)
    open.throughput_mbps        the bytes-per-second floor for the ordinary sweep
    rss.factor_normal           RSS per file byte, for ordinary files
    rss.longest_line_factor     the one cost this phase found that is NOT linear in the
                                file — Scintilla's layout of a single very long line
    session.per_file_ms         restoring one more tab must stay cheap
    startup.phases_vs_total_s   the four reported loading phases must add up to the
                                reported total — an exact invariant of the same code the
                                -loadingTime box shows

Each row records the measured value the budget was derived from and the margin, so a budget
can be re-derived honestly instead of being argued about.

Usage:  perf.py measure [--rounds N] [OUT]   run the matrix, write the raw TSV
        perf.py budget  [OUT]                assert a raw TSV against the budgets
        perf.py baseline [OUT]               rewrite golden/budget.tsv from a raw TSV
        perf.py report  [--rounds N] [OUT]   measure, then budget
"""

import os
import re
import shutil
import statistics
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
GOLDEN = os.path.join(HERE, "golden")
FX = os.environ.get("NPP_QA_P77_FX", "/tmp/p77-fx")
WORK = os.environ.get("NPP_QA_P77_WORK", "/tmp/p77-perf")
BIN = os.environ.get(
    "NPP_QA_P77_BIN",
    os.path.join(ROOT, "build/DerivedData/Build/Products/Release/Notepad++.app/Contents/MacOS/Notepad++"))
CGWINLIST = os.path.join(ROOT, "tools/cgwinlist")
# Anchored at argv[0] for the reason run.sh's comment gives: unanchored, `pkill -f`
# matches any command line that mentions the bundle path, and this must never kill the
# user's editor or a `tail -f` for making a performance measurement.
PATTERN = "^[^ ]*/Contents/MacOS/Notepad"

READY_TIMEOUT = 240.0
SETTLE = 1.5

# the file shapes the matrix measures; "-" is the empty launch (startup itself)
SHAPES = ["-", "tiny.txt", "small.txt", "mid.txt", "big.txt", "manylines.txt",
          "oneline.txt", "longlines.txt", "utf8.txt", "ansi.txt"]
SESSION_COUNTS = [25, 200, 400]

LOADING_KEYS = [
    ("init", "Notepad++ initialization"),
    ("plugins", "Plugins loading"),
    ("session", "Last session loading"),
    ("cmdline", "Command line params handling"),
    ("total", "Total loading time"),
]


# ---------------------------------------------------------------------------
# machinery
# ---------------------------------------------------------------------------

def fail(msg):
    print(f"  ERROR   {msg}")
    sys.exit(2)


def require_clean_start():
    """Never measure next to a live instance: it would be counted, and killed."""
    out = subprocess.run(["pgrep", "-f", PATTERN], capture_output=True, text=True).stdout.split()
    if out:
        fail(f"{len(out)} Notepad++ port instance(s) already running ({' '.join(out)}). "
             "Quit them first — this harness would neither trust nor leave its own numbers.")


def require_release_bundle(path):
    if "Release" not in os.path.realpath(path):
        fail(f"{path} is not a Release bundle; a -O0 Debug build measures the wrong thing. "
             "Build it first:\n"
             "  xcodebuild -project NotepadPlusPlus.xcodeproj -scheme 'Notepad++' "
             "-configuration Release -destination 'platform=macOS' build")
    if not os.path.exists(path):
        fail(f"{path} does not exist — build the Release bundle first")


def kill_instances():
    subprocess.run(["pkill", "-9", "-f", PATTERN], capture_output=True)
    time.sleep(0.5)


def titles_of(pid):
    out = subprocess.run([CGWINLIST], capture_output=True, text=True).stdout
    return [f[3] for line in out.splitlines()
            for f in [line.split("\t")] if len(f) >= 4 and f[1] == str(pid)]


def rss_kb(pid):
    r = subprocess.run(["ps", "-o", "rss=", "-p", str(pid)], capture_output=True, text=True)
    try:
        return int(r.stdout.strip())
    except ValueError:
        return 0


def cpu_seconds(pid):
    """ps -o time=, which is HH:MM:SS.SS or MM:SS.SS."""
    r = subprocess.run(["ps", "-o", "time=", "-p", str(pid)], capture_output=True, text=True)
    parts = r.stdout.strip().split(":")
    try:
        return sum(float(p) * 60 ** (len(parts) - 1 - i) for i, p in enumerate(parts))
    except ValueError:
        return 0.0


def parse_loading_times(log_path):
    """The five values of nppLoadingTimesText(), from the log the QA seam wrote."""
    if not os.path.exists(log_path):
        return {}
    text = open(log_path, encoding="utf-8", errors="replace").read()
    blocks = text.split("p77:loading-time")
    if len(blocks) < 2:
        return {}
    out = {}
    for key, label in LOADING_KEYS:
        m = re.search(re.escape(label) + r":\s*(\d+):(\d+):(\d+)\.(\d+)", blocks[-1])
        if m:
            h, mn, s, frac = m.groups()
            # hhmmss() prints "%02u:%02u:%02u.%03u" — the fraction is milliseconds, and the
            # width is read from the text rather than assumed, so a formatting change on
            # either side cannot silently scale every time in the matrix by 10.
            out[key] = int(h) * 3600 + int(mn) * 60 + int(s) + int(frac) / 10 ** len(frac)
    return out


# ---------------------------------------------------------------------------
# one launch
# ---------------------------------------------------------------------------

def launch(args, cfg, inst, mark, fresh_cfg=True):
    """Boot the bundle, wait for the window that names `mark`, measure that launch."""
    if fresh_cfg:
        shutil.rmtree(cfg, ignore_errors=True)
    shutil.rmtree(inst, ignore_errors=True)
    os.makedirs(cfg, exist_ok=True)
    os.makedirs(inst)
    env = dict(os.environ, NPP_QA_NO_DOCK="1", NPP_QA_INSTANCE_DIR=inst, NPP_QA_P77_LOADING_TIME="1")
    env.pop("NPP_QA_SELFTEST", None)
    log_path = os.path.join(WORK, "run.log")
    with open(log_path, "w") as log:
        t0 = time.perf_counter()
        p = subprocess.Popen([BIN] + args + [f"-settingsDir={cfg}"],
                             stdout=log, stderr=log, env=env, stdin=subprocess.DEVNULL)
        ready, peak = None, 0
        while time.perf_counter() - t0 < READY_TIMEOUT:
            if p.poll() is not None:
                break
            peak = max(peak, rss_kb(p.pid))
            if any(mark in t for t in titles_of(p.pid)):
                ready = time.perf_counter() - t0
                break
            time.sleep(0.02)
        until = time.perf_counter() + SETTLE
        while time.perf_counter() < until and p.poll() is None:
            peak = max(peak, rss_kb(p.pid))
            time.sleep(0.05)
        final = rss_kb(p.pid)
        cpu = cpu_seconds(p.pid)
    kill_instances()
    if ready is None:
        return None
    return {"ready": ready, "peak_kb": max(peak, final), "rss_kb": final, "cpu_s": cpu,
            "loading": parse_loading_times(log_path)}


def measure_shape(shape, rounds):
    """The median of `rounds` launches of one fixture shape."""
    cfg, inst = os.path.join(WORK, "cfg"), os.path.join(WORK, "inst")
    path = None if shape == "-" else os.path.join(FX, shape)
    if path and not os.path.exists(path):
        fail(f"{path} is missing — run fixtures.py generate {FX} first")
    rows = []
    for _ in range(rounds):
        # -loadingTime is part of every measurement launch: the QA seam logs the five values
        # instead of showing the box, so the same run that says how long the window took also
        # says which of the four boot phases that time went into.
        r = launch(["-loadingTime", "-nosession"] + ([path] if path else []), cfg, inst,
                   os.path.basename(shape) if path else "Notepad++")
        if r is None:
            print(f"  TIMEOUT {shape}")
            return None
        rows.append(r)
    size = 0 if not path else os.path.getsize(path)
    subject = "(empty)" if shape == "-" else shape
    med = lambda key: statistics.median(r[key] for r in rows)      # noqa: E731
    out = [f"file_bytes\t{subject}\t{size}\tbytes",
           f"open_s\t{subject}\t{med('ready'):.3f}\tseconds",
           f"open_cpu_s\t{subject}\t{med('cpu_s'):.3f}\tseconds",
           f"rss_kb\t{subject}\t{int(med('rss_kb'))}\tKB",
           f"peak_kb\t{subject}\t{int(med('peak_kb'))}\tKB"]
    for key, _label in LOADING_KEYS:
        vals = [r["loading"][key] for r in rows if r["loading"].get(key) is not None]
        if vals:
            out.append(f"loading_{key}_s\t{subject}\t{statistics.median(vals):.3f}\tseconds")
    return out


def measure_session(n, rounds):
    """Restoring a session of n tabs — the reference's own loadLastSession() path."""
    cfg, inst, files = (os.path.join(WORK, "scfg"), os.path.join(WORK, "sinst"),
                        os.path.join(WORK, "sfiles"))
    shutil.rmtree(files, ignore_errors=True)
    os.makedirs(files)
    for i in range(n):
        with open(os.path.join(files, f"f{i:04d}.txt"), "w", newline="\n") as f:
            f.write("x\n" * 50)
    shutil.rmtree(cfg, ignore_errors=True)
    os.makedirs(cfg)
    lines = ['<?xml version="1.0" encoding="UTF-8"?>', "<NotepadPlus>",
             '    <Session activeView="0">', '        <mainView activeIndex="0">']
    for i in range(n):
        lines.append('            <File firstVisibleLine="0" xOffset="0" scrollWidth="1" '
                     f'startPos="0" endPos="0" selMode="0" offset="0" wrapCount="0" '
                     f'lang="Normal Text" encoding="-1" userReadOnly="no" '
                     f'filename="{files}/f{i:04d}.txt" backupFilePath="" '
                     'originalFileName="" defaultSaveMode="0" untitleTabRenamedUndoStage="0" />')
    lines += ["        </mainView>", '        <subView activeIndex="0" />',
              "    </Session>", "</NotepadPlus>"]
    with open(os.path.join(cfg, "session.xml"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines))

    runs = []
    for _ in range(rounds):
        # the session.xml lives in cfg, so the cfg directory must survive the launch
        r = launch(["-loadingTime"], cfg, inst, "Notepad++", fresh_cfg=False)
        if r is None or "session" not in r["loading"]:
            print(f"  TIMEOUT session({n})")
            return None
        runs.append(r)
    med = lambda key: statistics.median(r["loading"][key] for r in runs)   # noqa: E731
    return [f"session_files\t{n}\t{n}\tfiles",
            f"loading_session_s\tsession({n})\t{med('session'):.3f}\tseconds",
            f"loading_total_s\tsession({n})\t{med('total'):.3f}\tseconds",
            f"rss_kb\tsession({n})\t{int(statistics.median(r['rss_kb'] for r in runs))}\tKB"]


# ---------------------------------------------------------------------------
# measure
# ---------------------------------------------------------------------------

TSV_HEADER = ("# Phase 77 raw measurements: one row per metric and subject, from the Release\n"
              "# bundle. A run record, not a contract — golden/budget.tsv is the contract, and\n"
              "# `perf.py budget` derives that contract's metrics from these rows.\n"
              "# Columns: metric, subject, value, unit.\n")


def one(rows, prefix):
    return float(next(r for r in rows if r.startswith(prefix + "\t")).split("\t")[2])


def cmd_measure(out_path, rounds):
    require_clean_start()
    require_release_bundle(BIN)
    verify = subprocess.run(["python3", os.path.join(HERE, "fixtures.py"), "verify", FX],
                            capture_output=True, text=True)
    if verify.returncode != 0:
        print(verify.stdout + verify.stderr, end="")
        fail("the fixtures do not match golden/fixtures.tsv — regenerate before measuring")
    os.makedirs(WORK, exist_ok=True)
    print(f"--- measuring {os.path.relpath(BIN, ROOT)} ({rounds} launches per subject)")
    rows = []
    for shape in SHAPES:
        r = measure_shape(shape, rounds)
        if r is None:
            return 1
        print(f"  {shape if shape != '-' else '(empty)':<14} ready={one(r, 'open_s'):6.3f}s  "
              f"rss={one(r, 'rss_kb') / 1024:6.0f}MB  init={one(r, 'loading_init_s'):6.3f}s  "
              f"cmdline={one(r, 'loading_cmdline_s'):6.3f}s")
        rows += r
    for n in SESSION_COUNTS:
        r = measure_session(n, rounds)
        if r is None:
            return 1
        print(f"  session({n})   restore={one(r, 'loading_session_s'):6.3f}s  "
              f"rss={one(r, 'rss_kb') / 1024:6.0f}MB")
        rows += r
    kill_instances()
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(TSV_HEADER)
        f.writelines(line + "\n" for line in rows)
    print(f"  wrote    {out_path} ({len(rows)} measurements)")
    return 0


# ---------------------------------------------------------------------------
# the derived metrics, and the budgets they are held to
# ---------------------------------------------------------------------------

def read_tsv(path):
    """{(metric, subject): float}."""
    vals = {}
    for line in open(path, encoding="utf-8"):
        if line.startswith("#") or not line.strip():
            continue
        metric, subject, value, _unit = line.rstrip("\n").split("\t")
        try:
            vals[(metric, subject)] = float(value)
        except ValueError:
            continue
    return vals


def g(vals, metric, subject):
    if (metric, subject) not in vals:
        raise KeyError(f"{metric}/{subject} is not in the measurement file")
    return vals[(metric, subject)]


def derive_metrics(vals):
    """Every budget is computed here, from the raw rows. A budget that cannot be computed
    from a measurement is not a budget, it is an opinion.

    Two rules keep these metrics honest on a machine that is not this one. First, the work
    of opening a file is `loading_cmdline_s` — the phase the reference itself measures —
    rather than the wall time until the window appears, which carries the launch floor.
    Second, memory is always the MARGINAL cost over the empty launch: an idle window already
    holds ~150 MB of AppKit and two IOSurface back buffers, and a factor that counts them
    would report that a 1 MB file costs 159x its own size."""
    m = {}
    idle_rss = g(vals, "rss_kb", "(empty)")
    m["startup.init_s"] = g(vals, "loading_init_s", "(empty)")
    m["startup.total_s"] = g(vals, "loading_total_s", "(empty)")
    parts = sum(g(vals, f"loading_{k}_s", "(empty)") for k in ("init", "plugins", "session", "cmdline"))
    m["startup.phases_vs_total_s"] = abs(parts - m["startup.total_s"])
    m["rss.idle_mb"] = idle_rss / 1024.0

    def work(shape):
        return g(vals, "loading_cmdline_s", shape)

    mid = work("mid.txt")
    m["open.linear_ratio_16_64"] = work("big.txt") / mid if mid > 0 else float("inf")
    m["open.throughput_mbps"] = min(
        g(vals, "file_bytes", s) / 1048576.0 / work(s)
        for s in ("small.txt", "mid.txt", "big.txt") if work(s) > 0)
    m["open.work_2m_lines_s"] = work("manylines.txt")
    m["open.utf8_vs_ascii_ratio"] = work("utf8.txt") / mid
    m["open.ansi_vs_utf8_ratio"] = work("ansi.txt") / mid

    # the first frame, after the reported phases are over: what the window needed beyond them
    def layout(shape):
        return g(vals, "open_s", shape) - g(vals, "loading_total_s", shape)

    m["open.layout_ratio_oneline_vs_longlines"] = layout("oneline.txt") / layout("longlines.txt")

    def marginal_factor(shape):
        return (g(vals, "rss_kb", shape) - idle_rss) * 1024.0 / g(vals, "file_bytes", shape)

    m["rss.marginal_factor_normal"] = max(marginal_factor(s) for s in
                                          ("mid.txt", "big.txt", "manylines.txt", "utf8.txt", "ansi.txt"))
    m["rss.longest_line_factor"] = marginal_factor("oneline.txt")
    m["rss.long_line_control_factor"] = marginal_factor("longlines.txt")
    lo, hi = min(SESSION_COUNTS), max(SESSION_COUNTS)
    m["session.per_file_ms"] = ((g(vals, "loading_session_s", f"session({hi})")
                                 - g(vals, "loading_session_s", f"session({lo})"))
                                * 1000.0 / (hi - lo))
    return m


# kind, metric, relation, budget, from, margin, why
BUDGET_HEADER = (
    "# Phase 77 golden: the performance budgets. `perf.py budget` recomputes every metric\n"
    "# from a measured run (perf.py, derive_metrics) and compares it with `budget`.\n"
    "# relation=max means measured must be <= budget, relation=min means >= budget.\n"
    "# `from` and `margin` record how each budget was derived from a measured value, so a\n"
    "# budget is a documented decision rather than a number that happened to work once.\n"
    "# Absolute times carry a wide margin on purpose: they move with the machine. The shape\n"
    "# metrics (ratios, factors, per-file costs) barely move, and those are what catch a\n"
    "# defect.\n"
    "#\n"
    "# kind=documented rows are not assertions about the port's own code: they pin a cost\n"
    "# that lives inside the vendored engine (hotpaths.py engine proves those trees are\n"
    "# byte-identical to the reference's, and the project rules forbid changing them). They\n"
    "# are reported, never failed, with a ceiling high enough to ignore noise and low enough\n"
    "# to notice if the engine is ever swapped for one that behaves differently.\n"
    "# Columns: kind, metric, relation, budget, from, margin, note.\n")

BUDGETS = [
    ("budget", "startup.init_s", "max", 1.5, 0.175, 8.5,
     "the boot before a file is touched; generous, because it is the number a cold dyld "
     "cache and a busy disk move the most"),
    ("budget", "startup.total_s", "max", 1.5, 0.175, 8.5,
     "the whole loading time -loadingTime reports, which is the four phases summed"),
    ("budget", "startup.phases_vs_total_s", "max", 0.01, 0.0, 1,
     "the four phases must add up to the total nppLoadingTimesText() reports — an exact "
     "invariant of the same code the -loadingTime box shows, not a tolerance on speed"),
    ("budget", "rss.idle_mb", "max", 260.0, 156.0, 1.6,
     "an empty window; vmmap shows the bulk is two 1854x1084 IOSurface back buffers plus "
     "AppKit and the dyld shared cache, none of which the port allocates"),
    ("budget", "open.linear_ratio_16_64", "max", 6.0, 3.78, 1.6,
     "the load path must stay linear: 4x the bytes may cost at most ~6x the time"),
    ("budget", "open.throughput_mbps", "min", 80.0, 333.0, 4,
     "the floor below which the chunked reader is clearly broken"),
    ("budget", "open.work_2m_lines_s", "max", 0.5, 0.077, 6.5,
     "2 000 000 lines: Scintilla's per-line index cost, the shape a log file has"),
    ("budget", "open.utf8_vs_ascii_ratio", "max", 3.5, 1.93, 1.8,
     "16 MB of multibyte text must not cost more than 3.5x the same size in ASCII"),
    ("budget", "open.ansi_vs_utf8_ratio", "max", 4.0, 0.85, 4.7,
     "the CP1252 path converts every block through iconv (Phase 76 pinned which table); "
     "this is the budget that notices if that conversion ever gets worse"),
    ("budget", "rss.marginal_factor_normal", "max", 6.0, 4.12, 1.45,
     "RSS per file byte over the empty launch, for ordinary files — Scintilla's document, "
     "its line index and the read buffer"),
    ("budget", "rss.long_line_control_factor", "max", 4.5, 2.16, 2.1,
     "32 MB in 32 KB lines: the control for the row below"),
    ("documented", "rss.longest_line_factor", "max", 26.0, 18.0, 1.45,
     "the same 32 MB in ONE line costs this much, 8x the control above. The cost is "
     "Scintilla's LineLayout/Positions for a single very long line: identical engine bytes, "
     "identical in the Windows original (hotpaths.py engine), unmodifiable by project rule. "
     "Pinned so a future engine bump says so loudly"),
    ("documented", "open.layout_ratio_oneline_vs_longlines", "max", 10.0, 4.76, 2.1,
     "and the same shape shows up in the first frame, not in the load: one long line costs "
     "this much more to lay out than the same bytes in 32 KB lines. Engine-side again"),
    ("budget", "session.per_file_ms", "max", 4.0, 1.1, 3.6,
     "restoring one more tab, measured from 25 to 400 files"),
]


def read_budgets(path):
    """golden/budget.tsv -> [(kind, metric, relation, budget, from, margin, note)]."""
    rows = []
    for line in open(path, encoding="utf-8"):
        if line.startswith("#") or not line.strip():
            continue
        f = line.rstrip("\n").split("\t")
        kind, metric, relation, budget, from_, margin = f[0], f[1], f[2], float(f[3]), f[4], f[5]
        note = f[6] if len(f) > 6 else ""
        if relation not in ("max", "min"):
            fail(f"{path}: relation for {metric} is '{relation}', which asserts nothing")
        rows.append((kind, metric, relation, budget, from_, margin, note))
    return rows


def cmd_budget(tsv_path):
    if not os.path.exists(tsv_path):
        fail(f"{tsv_path} is missing — run perf.py measure first")
    golden = os.path.join(GOLDEN, "budget.tsv")
    if not os.path.exists(golden):
        fail(f"{golden} is missing — run perf.py baseline once to create it")
    budgets = read_budgets(golden)
    # The table and the code must describe the same thing. A budget that is silently dropped
    # because a metric was renamed is worse than a failing one: it looks like a pass.
    want = {b[1] for b in budgets}
    vals = read_tsv(tsv_path)
    try:
        metrics = derive_metrics(vals)
    except KeyError as e:
        fail(f"the measurement file is incomplete: {e}")
    have = set(metrics)
    if want != have:
        fail(f"golden/budget.tsv and derive_metrics() disagree: "
             f"budgeted but not computed {sorted(want - have)}, "
             f"computed but not budgeted {sorted(have - want)}")
    print(f"--- this run against golden/budget.tsv ({os.path.basename(tsv_path)})")
    bad = notes = n_budgets = 0
    for kind, name, relation, budget, _from, _margin, _why in budgets:
        got = metrics[name]
        holds = got <= budget if relation == "max" else got >= budget
        if kind == "documented":
            notes += 1
            print(f"  NOTE\t{name:<38} {got:9.3f} {relation} {budget:<9.3f}"
                  "   (engine cost: reported, not asserted)" + ("" if holds else "  <- and it moved"))
            continue
        n_budgets += 1
        if not holds:
            bad += 1
        print(f"  {'OK  ' if holds else 'OVER'}\t{name:<38} {got:9.3f} {relation} {budget:<9.3f}"
              + ("" if holds else "   <- this run does not hold the budget"))
    print(f"  {'OK' if bad == 0 else 'FAIL'}\t{n_budgets - bad} of {n_budgets} budgets hold; "
          f"{notes} engine cost(s) reported")
    return 1 if bad else 0


def cmd_baseline(tsv_path):
    if not os.path.exists(tsv_path):
        fail(f"{tsv_path} is missing — run perf.py measure first")
    metrics = derive_metrics(read_tsv(tsv_path))
    if {b[1] for b in BUDGETS} != set(metrics):
        fail("the BUDGETS table and derive_metrics() disagree — fix the table before writing a golden")
    os.makedirs(GOLDEN, exist_ok=True)
    path = os.path.join(GOLDEN, "budget.tsv")
    with open(path, "w", encoding="utf-8") as f:
        f.write(BUDGET_HEADER)
        for row in BUDGETS:
            f.write("\t".join(str(x) for x in row) + "\n")
    print(f"  wrote    {path} ({len(BUDGETS)} budgets)")
    print("  the run those budgets came from:")
    for name in sorted(metrics):
        print(f"            {name:<38} {metrics[name]:9.3f}")
    return 0


def cmd_report(rounds, tsv_path):
    rc = cmd_measure(tsv_path, rounds)
    if rc:
        return rc
    print()
    return cmd_budget(tsv_path)


def main(argv):
    args = list(argv)
    cmd = args[0] if args else "report"
    if cmd not in ("measure", "budget", "baseline", "report"):
        print(__doc__)
        return 2
    args = args[1:]
    rounds = 3
    if "--rounds" in args:
        i = args.index("--rounds")
        rounds = int(args[i + 1])
        del args[i:i + 2]
    out = args[0] if args else os.path.join(WORK, "measured.tsv")
    if cmd in ("measure", "report"):
        os.makedirs(WORK, exist_ok=True)
    if cmd == "measure":
        return cmd_measure(out, rounds)
    if cmd == "budget":
        return cmd_budget(out)
    if cmd == "baseline":
        return cmd_baseline(out)
    return cmd_report(rounds, out)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
