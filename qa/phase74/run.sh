#!/bin/zsh
# Phase-74 QA harness — the reference's icon tree, in the bundle and on screen.
#
# Phase 74 extracts all 327 files of PowerEditor/src/icons and wires the art the port was
# missing. The extraction is already gated outside the app, so this harness spends its
# effort on the parts nothing else can see:
#
#   verify  tools/extract_icons.py --verify — the whole-tree parity gate, run here so "the
#           assets are right" is one command rather than a promise in a README. It walks
#           every reference file, pixel-compares the ones the port ships, and refuses any
#           file it cannot give a disposition to
#   bundle  the .app the build produced, not the Resources/ dir it came from: both Fluent
#           variants of every glyph (the reference registers the same names in BOTH themes,
#           Notepad_plus.rc:75-127 and :177-229, and ImageListSet builds whichever list it
#           is told to build in full — ImageListSet.cpp:93-96), the four surfaces Phase 74
#           added, and no std-*-dark: the classic bitmaps have no _DM id
#           (Notepad_plus.rc:300-331), so one would be art the original does not have
#   shots   the five states the art is for, each asserted from the app's own log line and
#           then captured: the toolbar band in each appearance (the phase's defect was that
#           a dark band drew the light art), the Find strip with its tooltip glyph, the
#           Search Results docked tab, and the incremental band
#   suite   the startup suite, sandboxed. Its p74 block is the per-glyph pixel comparison
#           in BOTH appearances — the only place the two themes' pixels are compared
#           against each other, and against the bundle the app really loaded
#
# Every launch carries NPP_QA_NO_DOCK=1 (except the suite step, which asks for the suite by
# name), its own -settingsDir and its own NPP_QA_INSTANCE_DIR: AGENTS.md hard constraint 8
# says one launch owns exactly one Dock spot, and the measured way to own none is the
# accessory policy; hard constraint 6 says the harness ends every instance it starts. The
# user's settings tree, session.xml and Dock are witnessed before and after, and a run that
# moves any of them is a failing run even if every check above passed.
#
# Nothing here prints, and nothing here touches the network.
#
# Usage:  ./run.sh              every step, in the order the README lists (~4 min)
#         ./run.sh bundle shots only these steps
#         ./run.sh --list       the step names
#
# Env:    KEEP=1   leave /tmp/p74-qa in place (the sandboxes and every log)
#         SHOTS=0  skip the five captures (the three non-visual steps only)

set -u

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
EXTRACT=$PORT/tools/extract_icons.py

OUT="$PORT/qa/phase74"
WORK=/tmp/p74-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p74-tree-before.txt
TREE_AFTER=/tmp/p74-tree-after.txt
SESSION_BEFORE=/tmp/p74-session-before.md5
SESSION_AFTER=/tmp/p74-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. Two hazards, both measured on 2026-12-10:
#
#   * unanchored, the pattern matches any process that merely *mentions* the bundle in
#     its arguments. `pgrep -f "Contents/MacOS/Textoryx"` answered a
#     `python3 -c '...' --watch /Users/x/Textoryx.app/Contents/MacOS/Textoryx` beside
#     the real instance, so an unanchored `pkill -9` kills the user's editor, a
#     `tail -f`, or a build script that names the bundle.
#   * narrowed to the build tree, it misses a copy of this build that lives somewhere
#     else — a harness sandbox, or wherever Launch Services decides to start the
#     registered bundle. That is the one instance that must never survive: it carries no
#     `-settingsDir`, so it runs in the user's own settings tree.
#
# It still cannot reach the user's CrossOver reference: that container's processes are
# `winewrapper.exe`, `wineserver` and `Contents/MacOS/Menu Helper`, and none of their
# command lines begins with a path ending in `Contents/MacOS/Textoryx`.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

ALL_STEPS=(verify bundle shots suite)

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

# no_instances <what> — hard constraint 6, after every step rather than only at the end: a
# step that leaves its instance alive is a bug in that step, and the next step's own
# launch would just hide it.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

# The user's own tree, as a witness: everything the port writes, minus the CrossOver
# fixtures that are not ours (the walk qa/phase73 uses, for the same reason — a suite
# run's `<History />` is invisible unless the file it landed in is being watched).
snapshot_real_tree() {
	# The whole pipeline inside the subshell: xargs in the outer shell would resolve the
	# relative names against the harness's cwd and answer "No such file or directory" for
	# every one of them — printed as "0 file(s)" and then "identical", which is the most
	# dangerous kind of broken check.
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# qa_launch <name> <phase-env-name> — one sandboxed, accessory, suite-less launch of one
# screenshot mode. Echoes "<pid> <log>" so the caller can both read the log and end the
# exact process it started.
qa_launch() {
	local name=$1 envname=$2
	local log=$WORK/$name.log cfg=$WORK/cfg-$name inst=$WORK/inst-$name
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	env NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$envname" "$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$log" 2>&1 &
	print -r -- "$! $log"
}

# qa_wait <pid> <log> <marker> — wait for the hook's own line, or for the process to die.
qa_wait() {
	local pid=$1 log=$2 marker=$3 i
	for i in $(seq 1 60); do
		kill -0 "$pid" 2>/dev/null || return 1
		grep -q -- "$marker" "$log" 2>/dev/null && return 0
		sleep 1
	done
	return 1
}

# qa_end <pid> — SIGTERM first (a clean exit tells LaunchServices the app is done),
# SIGKILL only for a process that ignores it.
qa_end() {
	local pid=$1 i
	[[ -n $pid ]] || return 0
	kill -TERM "$pid" 2>/dev/null
	for i in $(seq 1 20); do
		kill -0 "$pid" 2>/dev/null || break
		[[ $(ps -o state= -p "$pid" 2>/dev/null | tr -d ' ') == Z* ]] && break
		sleep 0.5
	done
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	sleep 1
}

# ---------------------------------------------------------------------------
# the steps
# ---------------------------------------------------------------------------

step_verify() {
	say "--- verify: tools/extract_icons.py --verify (the whole reference tree)"
	[[ -f $EXTRACT ]] || { bad "verify: $EXTRACT is missing"; return; }
	local out rc
	out=$(python3 "$EXTRACT" --verify 2>&1); rc=$?
	print -r -- "$out" | sed 's/^/    /' >&2
	[[ $rc == 0 ]] || { bad "verify: --verify exited $rc"; return; }
	# The gate's own headline number, re-checked here: a --verify that stopped comparing
	# anything would otherwise pass by printing nothing at all.
	local n
	n=$(print -r -- "$out" | sed -nE 's/^[^0-9]*([0-9]+) asset.*pixel-identical.*/\1/p' | head -1)
	[[ -n $n && $n -ge 300 ]] \
		|| bad "verify: --verify reported '$n' pixel-identical assets, not the 300+ the port ships"
	say "    $n assets pixel-identical, exit 0"
}

step_bundle() {
	say "--- bundle: the art the application actually carries"
	local res="$APP/Contents/Resources"
	[[ -d $res ]] || { bad "bundle: no $res — build the Textoryx scheme first"; return; }

	# Art reaches the bundle two ways: a lone foo.png stays a png, and foo.png +
	# foo@2x.png are merged into one multi-rep foo.tiff. So "present" is a question about
	# NAMES, and the walk below collects names.
	typeset -A have=()
	local f
	for f in "$res"/*.png(N) "$res"/*.tiff(N); do
		have[${${f:t}%.*}]=1
	done

	# 1. both Fluent lists, complete: every reg-/fil- name must have its -dark twin and
	#    vice versa. A one-sided name is a glyph the reference's .rc registers in one
	#    theme only — which it does not do — so the port could not draw it there.
	local n light=0 dark=0 orphan=() one_sided=()
	for n in ${(ku)have}; do
		case $n in
			reg-*|fil-*)
				if [[ $n == *-dark ]]; then
					dark=$((dark + 1))
					[[ -n ${have[${n%-dark}]+x} ]] || orphan+=($n)
				else
					light=$((light + 1))
					[[ -n ${have[$n-dark]+x} ]] || one_sided+=($n)
				fi ;;
		esac
	done
	(( light > 0 )) || bad "bundle: no Fluent glyphs in the bundle at all"
	say "    Fluent glyphs: $light names, $dark -dark twins"
	(( ${#one_sided[@]} == 0 )) \
		|| bad "bundle: ${#one_sided[@]} Fluent name(s) without a dark twin — the reference registers both lists in full: ${one_sided[1,6]}"
	(( ${#orphan[@]} == 0 )) \
		|| bad "bundle: ${#orphan[@]} -dark file(s) with no light twin (a dark-only glyph exists nowhere in the reference): ${orphan[1,6]}"

	# 2. TB_STANDARD stays one-set. The reference has no _DM id for the classic bitmaps
	#    (Notepad_plus.rc:300-331), because ToolBar.cpp:531-540 hands them to
	#    TB_ADDBITMAP outside the image-list machinery the DM lists replace.
	local std_dark=()
	for n in ${(ku)have}; do
		[[ $n == std-*-dark ]] && std_dark+=($n)
	done
	(( ${#std_dark[@]} == 0 )) \
		|| bad "bundle: ${#std_dark[@]} std-*-dark asset(s) exist — TB_STANDARD has no _DM variant: ${std_dark[1,6]}"

	# 3. the surfaces Phase 74 added: the three it wires now, plus the two chameleons it
	#    ships for the About-dialog phase to wire.
	for n in icon-absent more-on-tooltip findresult-panel about-chameleon about-chameleon-dark; do
		[[ -n ${have[$n]+x} ]] || bad "bundle: $n is not in the bundle"
	done
	say "    icon-absent, more-on-tooltip, findresult-panel, about-chameleon(+dark): present"

	# 4. the two themes' art really is two files, not one file twice: the Fluent glyphs'
	#    dominant colour IS the theme's secondary (#0078D4 vs #4CC2FF, the pair
	#    ImageListSet.cpp:229-231 colourises from), so this is the pixel that tells the
	#    two trees apart. Read from the extractor's own output, which is what the build
	#    copies verbatim.
	local src="$PORT/Resources/toolbar"
	local pair rc
	pair=$(python3 - "$src" <<'PY'
import struct, sys, zlib, pathlib

def rows(path):
    """Decode an 8-bit RGBA PNG the extractor wrote (no filtering surprises beyond the
    five standard filters). Only used here to read one colour back."""
    data = path.read_bytes()
    pos, idat, w, h, depth, colour = 8, b"", 0, 0, 0, 0
    while pos + 8 <= len(data):
        (ln,) = struct.unpack(">I", data[pos:pos + 4])
        kind, chunk = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + ln]
        if kind == b"IHDR":
            w, h, depth, colour = struct.unpack(">IIBB", chunk[:10])
        elif kind == b"IDAT":
            idat += chunk
        pos += 12 + ln
    if depth != 8 or colour != 6:
        return None
    raw, stride, out, prev = zlib.decompress(idat), w * 4, [], bytearray(w * 4)
    for y in range(h):
        line = bytearray(raw[y * (stride + 1):y * (stride + 1) + stride + 1])
        ft, row = line[0], bytearray(line[1:])
        for i in range(stride):
            a = row[i - 3] if i >= 3 else 0
            b, c = prev[i], (prev[i - 3] if i >= 3 else 0)
            p = a + b - c
            pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
            if ft == 1:
                row[i] = (row[i] + a) & 0xFF
            elif ft == 2:
                row[i] = (row[i] + b) & 0xFF
            elif ft == 3:
                row[i] = (row[i] + ((a + b) >> 1)) & 0xFF
            elif ft == 4:
                row[i] = (row[i] + (a if pa <= pb and pa <= pc else (b if pb <= pc else c))) & 0xFF
        out.append(bytes(row))
        prev = row
    return out, w

def dominant(path):
    got = rows(path)
    if not got:
        return None
    px_rows, w = got
    seen = {}
    for row in px_rows:
        for x in range(w):
            px = row[x * 4:x * 4 + 4]
            if px[3]:
                key = (px[0], px[1], px[2])
                seen[key] = seen.get(key, 0) + 1
    return max(seen.items(), key=lambda kv: kv[1])[0] if seen else None

src = pathlib.Path(sys.argv[1])
got = {}
for name, want in (("reg-copy_off.png", (0x00, 0x78, 0xD4)),
                   ("reg-copy_off-dark.png", (0x4C, 0xC2, 0xFF))):
    p = src / name
    c = dominant(p) if p.is_file() else None
    got[name] = c
    if c != want:
        print(f"FAIL {name}: dominant #{c[0]:02X}{c[1]:02X}{c[2]:02X}" if c else f"FAIL {name}: unreadable")
        sys.exit(1)
print(f"    dominant pixels: light #0078D4 (g_cDefaultSecondaryLight), dark #4CC2FF (g_cDefaultSecondaryDark)")
PY
)
	rc=$?
	if [[ $rc -ne 0 ]]; then
		bad "bundle: the two themes' art is not the two colours the reference ships — $pair"
	else
		print -u2 -- "$pair"
	fi
	no_instances "bundle"
}

step_shots() {
	say "--- shots: the five states the art is for"
	local m
	local out pid log line frame region bandrect want bl
	for m in light dark strip finder incbar; do
		out=$(qa_launch "shot-$m" "NPP_QA_PHASE74=$m")
		pid=${out%% *}
		log=${out#* }
		qa_wait "$pid" "$log" "p74-qa-frame:" || bad "shots/$m: the hook never answered"
		line=$(grep -o 'p74-qa: .*' "$log" 2>/dev/null | tail -1)
		[[ -n $line ]] || bad "shots/$m: no p74-qa: line in $log"
		say "    $line"

		# The log line is the assertion; the png is the record. Each mode answers a
		# different question about the same phase, so each gets its own check instead of
		# a shared "it launched" one.
		case $m in
			light)  [[ $line == *"dark=0"* && $line == *"first=reg-new_off" && $line != *"-dark"* ]] \
				|| bad "shots/light: the band must draw the light art (want first=reg-new_off, got '$line')" ;;
			dark)   [[ $line == *"dark=1"* && $line == *"first=reg-new_off-dark"* ]] \
				|| bad "shots/dark: the band must draw the dark art (want first=reg-new_off-dark, got '$line')" ;;
			strip)  [[ $line == *"reason="* && $line != *"reason= "* ]] \
				|| bad "shots/strip: no reason means no glyph — the strip draws the tooltip icon only when one exists" ;;
			finder) [[ $line == *"panel=1"* && $line == *"tab=findresult-panel"* ]] \
				|| bad "shots/finder: the Search Results panel did not draw IDI_FIND_RESULT_ICON (got '$line')" ;;
			incbar) [[ $line == *"visible=1"* ]] \
				|| bad "shots/incbar: the incremental band is not visible (got '$line')" ;;
		esac

		frame=$(grep -o 'p74-qa-frame: [0-9-]*,[0-9-]*,[0-9-]*,[0-9-]*' "$log" 2>/dev/null | tail -1)
		bandrect=$(grep -o 'p74-qa-band: [0-9-]*,[0-9-]*,[0-9-]*,[0-9-]*' "$log" 2>/dev/null | tail -1)
		region=${frame#p74-qa-frame: }
		[[ $region == [0-9]* ]] || bad "shots/$m: the frame line is malformed ('$frame')"
		if [[ $region == *","* ]]; then
			# The frame line is written after orderFrontRegardless:, but AppKit composites
			# on the next run-loop pass — capturing at that instant can still catch the
			# old stacking. One settle is what makes the shot reproducible.
			sleep 2
			screencapture -x -o -R"$region" "$OUT/$m.png"
			[[ -s "$OUT/$m.png" ]] || bad "shots/$m: $OUT/$m.png is empty"
			say "      crop=$region shot=$m.png"
		else
			bad "shots/$m: no p74-qa-frame: in $log — nothing to crop to"
		fi

		# The two appearance shots carry the phase's actual claim, and a png is the only
		# place it can be checked from outside the process: the band must be a light band
		# with dark glyphs in the light theme and a dark band with light glyphs in the
		# dark one. Exact hexes are useless across a display colour space, so the check
		# is the contrast sign — the thing that cannot survive drawing the wrong theme's
		# art on the wrong band.
		if [[ -n $bandrect && ( $m == light || $m == dark ) ]]; then
			want=dark-glyphs
			[[ $m == dark ]] && want=light-glyphs
			bl=$("$PORT/qa/phase74/pngband.py" "$OUT/$m.png" "$region" "${bandrect#p74-qa-band: }" \
				--expect "$want")
			[[ $? -eq 0 ]] || bad "shots/$m: the band is not drawn the way the phase claims — $bl"
			say "      $bl"
		elif [[ $m == light || $m == dark ]]; then
			bad "shots/$m: no p74-qa-band: in $log — the shot cannot be judged"
		fi

		qa_end "$pid"
		no_instances "shots/$m"
	done
}

step_suite() {
	say "--- suite: the p74 checks, in both appearances, in one process"
	local log=$WORK/suite.log cfg=$WORK/cfg-suite inst=$WORK/inst-suite
	rm -rf "$cfg" "$inst"; mkdir -p "$cfg" "$inst"
	rm -f "$log"
	NPP_QA_SELFTEST=1 NPP_QA_NO_DOCK=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$BIN" "-settingsDir=$cfg" -nosession < /dev/null > "$log" 2>&1 &
	local pid=$! i ok=0
	for i in $(seq 1 400); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppEditorView self-test:" "$log" 2>/dev/null && { ok=1; break; }
		sleep 1
	done
	# A suite that dies mid-run is the worst shape of failure, because the missing line
	# is the only symptom and the log that explains it is normally deleted with the work
	# dir. So the log is kept wherever the run went wrong, and its tail is printed.
	qa_end "$pid"
	if [[ $ok != 1 ]]; then
		bad "suite: the suite never finished — the process was gone before the third summary"
		cp "$log" "$OUT/suite-died.log" 2>/dev/null
		say "    kept $(basename "$log") at $OUT/suite-died.log; its last lines:"
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
	fi

	local line got total
	for line in "NppCore self-test" "NppBuffer self-test" "NppEditorView self-test"; do
		got=$(grep "$line:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "suite: no '$line:' line in $log"; continue; }
		[[ $got == *"ALL"* ]] || bad "suite: $got"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "suite: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }

	# The phase's own checks have to be IN the run, not merely consistent with it: 3407
	# is the pre-74 editor-suite count, so an answer at or below it would mean the p74
	# block never ran — or ran and checked nothing.
	total=$(grep "NppEditorView self-test:" "$log" | tail -1 | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
	[[ -n $total && $total -gt 3407 ]] \
		|| bad "suite: the editor suite answered '$total' — the p74 block's checks are not in that count"
	say "    editor suite: $total checks (the 3407 baseline + the p74 block)"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# the sweep
# ---------------------------------------------------------------------------

if [[ ${1:-} == --list ]]; then
	print "steps: ${ALL_STEPS[*]}"
	exit 0
fi

[[ -x "$BIN" ]] || { say "no built app at $BIN — build the Textoryx scheme first"; exit 2; }
# The suite's own working directory is part of its contract: NppSelfTest.cpp:1009 opens the
# shipped Resources/localization/english.xml through a path RELATIVE TO THE CWD and skips the
# 4 checks inside it when the open fails, so a launch from anywhere but the port root prints
# a green "ALL 195 checks passed" instead of 199. cd here, so this harness says the same
# thing wherever it was invoked from (qa/phase76/run.sh also pins the totals themselves).
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }
[[ -z $(pgrep -f "$PORT_PATTERN") ]] || {
	say "an instance of this build tree is already running — quit it first:"
	say "this sweep ends instances as part of its checks, and it must not end yours."
	exit 2
}

mkdir -p "$OUT" "$WORK"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
DOCK_BEFORE=$(dock_count)

say "user's settings tree (witness): $(wc -l < "$TREE_BEFORE" | tr -d ' ') file(s)"
say "user's session.xml (witness): $(cat "$SESSION_BEFORE")"
say "user's Dock (witness): $DOCK_BEFORE of our tiles"
say "work dir: $WORK"
say ""

STEPS=("$@")
[[ ${#STEPS[@]} -eq 0 ]] && STEPS=($ALL_STEPS)
for s in $STEPS; do
	[[ ${ALL_STEPS[(r)$s]} == $s ]] || { say "unknown step '$s' — known: ${ALL_STEPS[*]}"; exit 2; }
done
[[ ${SHOTS:-1} == 1 ]] || STEPS=(${STEPS:#shots})

for s in $STEPS; do
	case $s in
		verify) step_verify ;;
		bundle) step_bundle ;;
		shots)  step_shots ;;
		suite)  step_suite ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
done

# ---------------------------------------------------------------------------
# the invariants
# ---------------------------------------------------------------------------
say ""
snapshot_real_tree "$TREE_AFTER"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_AFTER" 2>/dev/null || echo none > "$SESSION_AFTER"

if diff -u "$TREE_BEFORE" "$TREE_AFTER" > /dev/null; then
	say "user's settings tree: identical to before"
else
	bad "the USER's settings tree changed:"
	diff -u "$TREE_BEFORE" "$TREE_AFTER" | sed 's/^/    /' >&2
fi
if [[ $(cat "$SESSION_BEFORE") == $(cat "$SESSION_AFTER") ]]; then
	say "user's session.xml: unchanged ($(cat "$SESSION_AFTER"))"
else
	bad "the user's session.xml changed ($(cat "$SESSION_BEFORE") -> $(cat "$SESSION_AFTER")) — something escaped its sandbox"
fi

# The Dock gets time to catch up before it is judged: the count is not a synchronous
# answer, and a release in flight looks like a leftover for ~10 s. A real leftover (the
# SIGKILL-while-visible kind) never goes back by itself, so waiting costs nothing on a
# good run and still catches the bad one.
for i in $(seq 1 90); do
	[[ $(dock_count) == $DOCK_BEFORE ]] && break
	sleep 1
done
if [[ $(dock_count) == $DOCK_BEFORE ]]; then
	say "Dock: $(dock_count) of our tiles, exactly the $DOCK_BEFORE it started with ($(dock_total) in the Dock)"
else
	bad "the Dock holds $(dock_count) of our tiles where it started with $DOCK_BEFORE, and did not settle in 90 s — a run left a tile behind (a tile named $(product_tile), or a blank one a killed instance left)."
	say "    A tile is never taken back by killing the app that made it; the repair is"
	say "    'killall Dock'. See AGENTS.md hard constraint 8."
fi
no_instances "the sweep"

if [[ ${KEEP:-0} == 1 ]]; then
	say "KEEP=1 — leaving $WORK in place"
else
	rm -rf "$WORK"
fi

say ""
if [[ $fail -eq 0 ]]; then
	say "Phase 74 QA: all ${#STEPS[@]} step(s) passed, the user's tree, session and Dock are untouched"
else
	say "Phase 74 QA: $fail problem(s) — see above"
fi
exit $fail
