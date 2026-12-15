#!/bin/zsh
# Phase-91 QA harness — the launch console says nothing but the port's own lines.
#
# The user's report of 2026-12-13: "when I launch Xcode and run build the app I
# get all of these warnings and errors when the application launches. These
# should not exist." The paste was ~250 lines: two AppIntents failures, two
# cursor failures, a wall of `CoreUI: -[CUICatalog initWithName:fromBundle:error:]
# unable to find a bundle … 'org.textoryx.macos'` (about 120 copies), and the
# tail of the AppIntents retries.
#
# Three causes, three fixes, all of them the port's own:
#
#   * the 222 CoreUI records — the bundle shipped NO asset catalog. AppKit
#     resolves a bundle's named art through CoreUI, and
#     +[CUICatalog defaultUICatalogForBundle:] opens the bundle's `Assets`
#     catalog, i.e. Contents/Resources/Assets.car; with none present every open
#     failed and logged two records (one E, one F), six to seven per distinct
#     name. The port names its art through +[NSImage imageNamed:] — the
#     toolbar's ~40 buttons, the tab bar, the docking captions, the panel
#     toolbars — and dark-mode resolution asks for the `-dark` and `-light`
#     variants before the base name (NppDarkModeSupport.mm:177-198), so it
#     names misses deliberately, hundreds of times per launch. The fix is
#     Resources/Assets.xcassets (tools/make_app_icon_catalog.py), which also
#     completes the ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon XcodeGen
#     already emits for the app target.
#
#   * the two cursor records — +[ScintillaView initialize]
#     (Vendor/scintilla/cocoa/ScintillaView.mm:1250-1271) reads
#     mac_cursor_busy.tiff and mac_cursor_flipped.tiff out of the bundle and,
#     when the lookup fails, logs `Wait cursor is invalid.` / `Reverse arrow
#     cursor is invalid.` and falls back to [NSCursor arrowCursor]. Phase 71
#     vendored the art as PNGs into the ScintillaLib target's resources phase —
#     a static library, so its resources never reach the app bundle, and the
#     code asks for a TIFF, so even the right name in the wrong form would not
#     have been found. `Vendor/` is never edited, so the fix ships what the
#     code asks for: Resources/mac_cursor_busy.tiff and
#     Resources/mac_cursor_flipped.tiff (tools/convert_scintilla_cursors.py).
#     This was not only noise: SCI_SETCURSOR's wait and reverse-arrow shapes
#     drew the arrow cursor.
#
#   * the 36 menu-item records (18 distinct items, written twice) — the
#     accelerator table's F-key rows carry
#     NSEventModifierFlagFunction, and -setKeyEquivalentModifierMask: honours
#     that bit only on items AppKit owns: for ours it logs "… is only supported
#     for system-provided menu items; will not be used" and drops it. The bit
#     is already implicit in the U+F70x character the rows carry, so dropping
#     it at the menu boundary (menuItemKeyMask, NppCommandDispatcher.mm) is
#     what the platform delta in docs/PLATFORM_MAPPING.md always said the item
#     reads back as. The dispatch side keeps the bit: real key events are the
#     caller's own.
#
# Why nobody saw this from a terminal: the CoreUI and AppIntents records are
# os_log-only, so stderr never carried them and every harness that read stderr
# saw a clean launch. Xcode's console subscribes to the debugged process's
# os_log stream, which is why the user saw them and `qa/` never did. This
# harness therefore reads BOTH: the process's stderr and its own os_log stream,
# attributed to its pid. A fix that only tidies stderr fails here.
#
# What is deliberately NOT asserted to zero:
#
#   * `com.apple.linkd.autoShortcut` / `Error registering app with AppIntents
#     framework` (12 records). linkd's own line names the reason — `Failed to
#     generate bundleIdentity: -Unable to get teamId from org.textoryx.macos`,
#     then `Rejecting invalid client due to requiresValidatedBundle` — so the
#     app is refused App Shortcuts registration because it is ad-hoc signed
#     (CODE_SIGN_IDENTITY "-", TeamIdentifier not set). Every ad-hoc-signed app
#     on this machine gets these records, including a 60-line control app with
#     no menu and no intents. The fix is a real signing identity, not code;
#     qa/phase81 tests the signing variants, so this harness reports the count
#     rather than hide it.
#   * `Unable to obtain a task name port right for pid 174` (1 record). pid 174
#     is WindowServer, and the record comes from [com.apple.BaseBoard:Common] in
#     both directions: WindowServer logs the same line about the other process,
#     and com.apple.SafariPlatformSupport.Helper logs it too, in the same
#     second. It is not the port's to fix.
#
# The steps:
#
#   console   the measurement above, per configuration: no record in any of the
#             three fixed families, and every stderr line one the port prints
#             on purpose. Debug always; Release too when it is built.
#
#   art       the three files the fixes added, and what they must be: a
#             compiled catalog assetutil reads, and two cursors that are the
#             vendor's own @2x pixels, 64 px tagged 144 dpi so NSImage sizes
#             them at the 32 pt the code's hot spots assume. Plus the claim
#             that the bundle's two icon artifacts are one artifact: the ten
#             PNGs the catalog is built from are the ten tiles AppIcon.icns
#             carries, byte for byte, and the .icns in the bundle is the file in
#             the repository (Assets.car cannot be read back out on this macOS —
#             `assetutil --extract` does not exist — so the claim is proven at
#             its source). Ten, not the seven this step pinned until Phase 97:
#             seven was the Windows ICO's ceiling, which stopped at 256 px, and
#             the art the owner supplied is a 1170 px master, so the full macOS
#             set down to 1024 exists now. What the step proves is not which art
#             it is — that is the icon generators' and `qa/phase97`'s business —
#             but that Finder's copy and the Dock's copy cannot disagree, being
#             the same pixels twice.
#
#   suite     the three suites, totals pinned at 199 / 159 / 3460. Phase 91
#             changes a mask the menu cannot hold, so a total that moved would
#             mean the accelerators changed behaviour while getting quiet.
#
# Every launch is a sandbox: its own -settingsDir, its own NPP_QA_INSTANCE_DIR,
# -nosession, and no seam beyond the self-test in the suite step. The user's
# settings tree, config.xml and session.xml are witnessed before and after, and
# a run that moves any of them is a failing run even if every row compared.
# Nothing here sends anything to the network, and nothing here touches the
# CrossOver reference: the only processes any step kills are ones whose
# executable path is this build tree's own.
#
# Usage:  ./run.sh                    all three steps (~3 min)
#         ./run.sh console            just the console
#         ./run.sh --list             the step names
# Env:    KEEP=1   leave /tmp/p91-qa in place

PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
APP="$PORT/build/Products/Debug/Textoryx.app"
APP_REL="$PORT/build/Products/Release/Textoryx.app"
BIN="$APP/Contents/MacOS/Textoryx"
OUT="$PORT/qa/phase91"
EXPECTED="$OUT/expected.txt"

WORK=/tmp/p91-qa

USERDIR_REAL="$HOME/Library/Application Support/Textoryx"
TREE_BEFORE=/tmp/p91-tree-before.txt
TREE_AFTER=/tmp/p91-tree-after.txt
SESSION_BEFORE=/tmp/p91-session-before.md5
SESSION_AFTER=/tmp/p91-session-after.md5

# The only pattern anything here may kill by: an instance's own executable path,
# anchored at argv[0]. It cannot reach the CrossOver reference — those processes
# are `winewrapper.exe`, `wineserver` and `Menu Helper`. See AGENTS.md.
PORT_PATTERN="^[^ ]*/Contents/MacOS/Textoryx"

# The three families Phase 91 fixed, plus the two it documents. The stream
# filter is deliberately wider than the assertions so a regression in a fixed
# family is visible in the log the harness keeps.
NOISE_FILTER='eventMessage CONTAINS "CUICatalog" OR eventMessage CONTAINS "cursor is invalid" OR eventMessage CONTAINS "system-provided menu items" OR eventMessage CONTAINS "autoShortcut" OR eventMessage CONTAINS "task name port"'

# stderr the port prints on purpose. Anything else the app writes at launch is
# noise, fixed or new, and fails the step.
#
# The last row is the quit path, not the launch: this step ends its instance
# with SIGTERM (the reference's ENDSESSION road, Phase 71), and
# applicationWillTerminate: logs its seam marker. It is the port's own line and
# it is not launch noise — the paste the user reported has no shutdown lines.
# Removing it would be a Phase-21 seam change, which is not this phase's to make.
STDERR_OK=(
	'^Textoryx v[0-9.]+ \(port of Notepad\+\+ [0-9.]+\) — NppCore linked, C\+\+ ABI OK$'
	'^NppPluginsManager: [0-9]+ plugin\(s\) loaded from .*index record\(s\).*'
	'^NppInstance: receiver listening \(.*\)$'
	'^ApplePersistenceIgnoreState: .*'
	'^p21: applicationWillTerminate$'
)

ALL_STEPS=(console art suite)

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

# no_instances <what> — hard constraint: leave no instance of this build tree.
no_instances() {
	local what=$1 n
	n=$(count_instances)
	[[ $n == 0 ]] && return 0
	bad "$what: $n instance(s) of this build tree still running — the step must leave none"
	pkill -9 -f "$PORT_PATTERN" 2>/dev/null
	sleep 1
}

snapshot_real_tree() {
	( cd "$USERDIR_REAL" && { find plugins -type f -print
		ls config.xml session.xml shortcuts.xml contextMenu.xml langs.xml stylers.xml \
		   workspace.xml themes.xml borrowing.xml 2>/dev/null
	} | sort | xargs md5 ) > "$1" 2>/dev/null
}

# expect <key> — the pinned value for <key> from expected.txt.
expect() { awk -v k="$1" '$1 == k { print $2 }' "$EXPECTED"; }

# report <key> <got> — one measured row, compared with expected.txt.
report() {
	local key=$1 got=$2 want
	want=$(expect "$key")
	[[ -n $want ]] || { bad "no '$key' row in expected.txt"; return; }
	if [[ $got == $want ]]; then
		say "    $key = $got"
	else
		bad "$key = $got, expected $want"
	fi
}

# ---------------------------------------------------------------------------
# step: console — the launch console, stderr and os_log both read
# ---------------------------------------------------------------------------

# console_of <label> <app> — boot one bundle, watch its stderr and its own
# os_log stream, and print the measured rows. The stream is started before the
# launch and filtered afterwards by the pid the launch reported, because the
# records we are looking for are what the process says while it starts.
console_of() {
	local label=$1 app=$2
	local bin="$app/Contents/MacOS/Textoryx"
	local cfg=$WORK/cfg-$label inst=$WORK/inst-$label
	local log=$WORK/$label.log stream=$WORK/$label.stream
	mkdir -p "$cfg" "$inst"
	rm -f "$log" "$stream"

	/usr/bin/log stream --style compact --predicate "$NOISE_FILTER" > "$stream" 2>&1 &
	local logpid=$!
	sleep 2

	# NPP_QA_NO_DOCK=1 keeps the user's Dock out of it (AGENTS.md hard
	# constraint 8). It does not make the measurement less faithful: the menu
	# bar is still built under it — the suite's own p13/p45 checks read the
	# F-key items' key equivalents under NO_DOCK=1 and pass — and the three
	# families come from image lookups and -setKeyEquivalentModifierMask:,
	# neither of which consults the activation policy. The positive control in
	# README.md ran this step's own measurement with the fix neutered and
	# counted all 36 menu records under NO_DOCK=1.
	env NPP_QA_NO_DOCK=1 NPP_QA_SKIP_SELFTEST=1 NPP_QA_INSTANCE_DIR="$inst" \
		"$bin" "-settingsDir=$cfg" -nosession \
		< /dev/null > "$log" 2>&1 &
	local pid=$! i
	for i in $(seq 1 30); do
		kill -0 "$pid" 2>/dev/null || break
		grep -q "NppInstance: receiver listening" "$log" 2>/dev/null && break
		sleep 1
	done
	if ! grep -q "NppInstance: receiver listening" "$log"; then
		bad "console/$label: the instance never finished booting — nothing was measured"
	fi
	sleep 5
	kill -TERM "$pid" 2>/dev/null
	sleep 2
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	kill "$logpid" 2>/dev/null
	wait "$logpid" 2>/dev/null
	sleep 1

	# only this instance's records: the stream prints Process[pid:tid]
	local ours=$WORK/$label.ours
	grep -E "Textoryx\[$pid:" "$stream" > "$ours" 2>/dev/null
	local n_cuic n_cursor n_keymask n_intents n_taskport
	n_cuic=$(grep -c "CUICatalog" "$ours")
	n_cursor=$(grep -c "cursor is invalid" "$ours")
	n_keymask=$(grep -c "system-provided menu items" "$ours")
	n_intents=$(grep -cE "autoShortcut|AppIntents" "$ours")
	n_taskport=$(grep -c "task name port" "$ours")

	say "  $label ($(basename "$app")):"
	report "noise-cuicatalog-$label" "$n_cuic"
	report "noise-cursor-$label" "$n_cursor"
	report "noise-keymask-$label" "$n_keymask"

	# the two families Phase 91 does not claim, reported not asserted
	say "    reported, not asserted: AppIntents/linkd $n_intents · task-name-port $n_taskport"
	say "    (linkd: 'Unable to get teamId from org.textoryx.macos' — ad-hoc signature;"
	say "     task-name-port: [com.apple.BaseBoard:Common], WindowServer pid 174, both ways)"

	# stderr: every line one the port prints on purpose. The console prefix
	# (timestamp + Process[pid:tid] + space) is stripped through the first `] `
	# only on lines that carry it — an unguarded ${line#…} would eat into a
	# message that contains "] " of its own.
	local n_bad=0 n_ok=0 line p ok
	while IFS= read -r line; do
		[[ $line == *"Textoryx["* ]] && line=${line#*"] "}
		ok=0
		for p in "${STDERR_OK[@]}"; do
			[[ $line =~ $p ]] && { ok=1; break; }
		done
		if (( ok )); then n_ok=$((n_ok + 1)); else
			n_bad=$((n_bad + 1))
			say "      unexpected stderr: $line"
		fi
	done < "$log"
	report "stderr-unexpected-$label" "$n_bad"
	say "    stderr: $n_ok line(s), all of them the port's own"
	no_instances "console/$label"
}

step_console() {
	say "--- console: the launch console, stderr and the process's own os_log"
	[[ -x "$BIN" ]] || { bad "console: no Debug build at $BIN — run xcodebuild first"; return; }
	console_of debug "$APP"
	if [[ -x "$APP_REL/Contents/MacOS/Textoryx" ]]; then
		console_of release "$APP_REL"
	else
		say "    Release bundle not built — its rows are not measured"
	fi
}

# ---------------------------------------------------------------------------
# step: art — what the two fixes put in the bundle
# ---------------------------------------------------------------------------

step_art() {
	say "--- art: the catalog and the two cursors the code asks for"
	local res="$APP/Contents/Resources"

	# the catalog must be a real compiled one, not a file that happens to exist:
	# assetutil reads its renditions back, and they are the 10 sizes the macOS
	# icon set has (16 through 512, each at 1x and 2x). Until Phase 97 this was
	# 7, because the Windows ICO the icon came from stopped at 256 px and there
	# was no 512/1024 to name; the owner's art is a 1170 px master, so now there
	# is. Counted through the icon_ names: actool adds two ZZZZPackedAsset
	# records of its own to every catalog, and the pattern does not match them.
	local n_assets
	n_assets=$(assetutil --info "$res/Assets.car" 2>/dev/null | grep -cE '"RenditionName" : "icon_[0-9]+x[0-9]+(@2x)?\.png"')
	report "assets-car-icon-renditions" "$n_assets"

	# both cursors the code names, in the bundle root it searches
	local n_tiff
	n_tiff=$(ls "$res"/mac_cursor_busy.tiff "$res"/mac_cursor_flipped.tiff 2>/dev/null | wc -l | tr -d ' ')
	report "cursor-tiff-count" "$n_tiff"

	# the vendor's pixels, at the size the code's hot spots assume
	local n_ident
	n_ident=$(python3 - "$res" "$PORT/Vendor/scintilla/cocoa/res" <<'PY'
import sys, os
from PIL import Image
res, vendor = sys.argv[1], sys.argv[2]
ok = 0
for name in ("mac_cursor_busy", "mac_cursor_flipped"):
    tiff, png = os.path.join(res, name + ".tiff"), os.path.join(vendor, name + "@2x.png")
    try:
        a, b = Image.open(tiff).convert("RGBA"), Image.open(png).convert("RGBA")
    except Exception as e:
        print("error", name, e); continue
    if a.size == b.size and a.tobytes() == b.tobytes():
        ok += 1
    else:
        print("differs", name, a.size, b.size)
print(ok)
PY
)
	report "cursor-pixel-identity" "${n_ident:-0}"

	# 64 px tagged 144 dpi is what makes NSImage hand back the 32 pt the
	# hot spots (2,2) and (15,2) are written against
	local n_size
	n_size=0
	local f dpi px
	for f in mac_cursor_busy mac_cursor_flipped; do
		dpi=$(sips -g dpiWidth "$res/$f.tiff" 2>/dev/null | awk -F': ' '/dpiWidth/{print $2}')
		px=$(sips -g pixelWidth "$res/$f.tiff" 2>/dev/null | awk -F': ' '/pixelWidth/{print $2}')
		[[ $dpi == 144.000 && $px == 64 ]] && n_size=$((n_size + 1))
	done
	report "cursor-pointsize" "$n_size"
	say "    each cursor is the vendor @2x bitmap, 64 px at 144 dpi = 32 pt"

	# The catalog must not have changed the application's icon. It cannot be
	# read back out of Assets.car (`assetutil --extract` does not exist on this
	# macOS), so the claim is proven at its source instead: the ten files the
	# catalog is built from are the ten tiles AppIcon.icns carries, byte for
	# byte, and the .icns in the bundle is the file in the repository. So the icon
	# Finder shows and the icon the Dock shows are the same pixels, not two
	# renderings of one design — through CFBundleIconName, and through
	# CFBundleIconFile too, both of which the Info.plist still carries.
	local n_icon
	rm -rf "$WORK/iconset"; mkdir -p "$WORK/iconset"
	iconutil -c iconset "$res/AppIcon.icns" -o "$WORK/iconset/AppIcon.iconset" >/dev/null 2>&1
	n_icon=$(python3 - "$PORT/Resources/Assets.xcassets/AppIcon.appiconset" \
	                "$WORK/iconset/AppIcon.iconset" <<'PY'
import sys, os
cat, icns = sys.argv[1], sys.argv[2]
ok = 0
names = sorted(n for n in os.listdir(cat) if n.endswith(".png"))
for n in names:
    p, q = os.path.join(cat, n), os.path.join(icns, n)
    if os.path.exists(q) and open(p, "rb").read() == open(q, "rb").read():
        ok += 1
    else:
        print("differs or missing", n)
print(ok if ok == len(names) == 10 else 0)
PY
)
	report "icon-renditions-from-icns" "${n_icon:-0}"
	local n_icns
	n_icns=0
	[[ $(md5 -q "$res/AppIcon.icns") == $(md5 -q "$PORT/Resources/AppIcon.icns") ]] && n_icns=1
	report "icns-unchanged-in-bundle" "$n_icns"
	say "    the catalog is the .icns's own tiles: the icon Finder shows and the"
	say "    icon the Dock shows are the same pixels, not two renderings of a design"
}

# ---------------------------------------------------------------------------
# step: suite — the accelerators still do their job
# ---------------------------------------------------------------------------

step_suite() {
	say "--- suite: the three suites, unchanged totals"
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
	kill -TERM "$pid" 2>/dev/null
	sleep 2
	kill -9 "$pid" 2>/dev/null
	wait "$pid" 2>/dev/null
	if [[ $ok != 1 ]]; then
		bad "suite: the suite never finished — the process was gone before the third summary"
		cp "$log" "$WORK/suite-died.log" 2>/dev/null
		tail -6 "$log" 2>/dev/null | sed 's/^/        /' >&2
	fi

	local line got
	for line in "NppCore self-test" "NppBuffer self-test" "NppEditorView self-test"; do
		got=$(grep "$line:" "$log" | tail -1 | sed 's/^.*Textoryx\[[0-9]*:[0-9]*\] //')
		[[ -n $got ]] || { bad "suite: no '$line:' line in $log"; continue; }
		[[ $got == *"ALL"* ]] || bad "suite: $got"
		say "    $got"
	done
	local n=$(grep -c "FAIL:" "$log")
	[[ ${n:-0} == 0 ]] || { bad "suite: $n FAIL line(s)"; grep "FAIL:" "$log" | head -4 | sed 's/^/        /' >&2; }

	# Pinned. Phase 91 strips a bit from a menu mask; the F-key rows still carry
	# their U+F70x chord and the dispatch table keeps the Function bit, so the
	# totals must not move. The three p45 key-window checks can fail a run in
	# which the app never became active — that is the run's fault, not the
	# phase's; re-run rather than re-pin.
	local got_n
	# 3460, not 3457: Phase 96's three plugin-unload checks run on every launch, so
	# they belong to the baseline rather than to a corpus, and every harness here took
	# the same +3 (3502 -> 3505, 3511 -> 3514, 3556 -> 3559).
	local -a want=(199 159 3460)
	for i in 1 2 3; do
		got_n=$(grep "self-test:" "$log" | sed -n "${i}p" | sed -nE 's/.*ALL ([0-9]+) checks.*/\1/p')
		[[ $got_n == ${want[$i]} ]] \
			|| bad "suite: suite $i reported '$got_n', expected ${want[$i]} — Phase 91 must not move the totals"
	done
	say "    totals pinned: 199 / 159 / 3460"
	no_instances "suite"
}

# ---------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------

[[ -f "$EXPECTED" ]] || { say "no expected table at $EXPECTED"; exit 2; }
# The suite's cwd is part of its contract (NppSelfTest.cpp opens
# Resources/localization/english.xml through a path relative to the cwd and skips
# its four english.xml checks when that open fails, so a suite run from anywhere
# else reports 195, not 199 — which is a wrong harness, not a smaller suite).
cd "$PORT" || { say "cannot cd to $PORT"; exit 2; }

STEPS=("$@")
if [[ ${STEPS[1]} == --list ]]; then
	print ${ALL_STEPS[*]}
	exit 0
fi
[[ ${#STEPS[@]} == 0 ]] && STEPS=($ALL_STEPS)
for s in $STEPS; do
	[[ ${ALL_STEPS[(r)$s]} == $s ]] || { say "unknown step '$s' — known: ${ALL_STEPS[*]}"; exit 2; }
done

if [[ -n $(pgrep -f "$PORT_PATTERN") ]]; then
	say "a Textoryx instance from this build tree is already running — quit it first,"
	say "or this harness would kill your session when it cleans up after a step."
	exit 2
fi

DOCK_BEFORE=$(dock_count)
say "Dock before: $DOCK_BEFORE of our tiles"

mkdir -p "$OUT"
snapshot_real_tree "$TREE_BEFORE"
md5 -q "$USERDIR_REAL/session.xml" > "$SESSION_BEFORE" 2>/dev/null || echo none > "$SESSION_BEFORE"
say "user's config.xml: $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null)"
say "user's session.xml: $(cat "$SESSION_BEFORE")"

for s in $STEPS; do
	case $s in
		console) step_console ;;
		art)     step_art ;;
		suite)   step_suite ;;
	esac
	say "    (Dock ours after $s: $(dock_count), started at $DOCK_BEFORE · user's config.xml $(md5 -q "$USERDIR_REAL/config.xml" 2>/dev/null))"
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

no_instances "the end of the run"

if (( fail == 0 )); then
	say ""
	say "Phase 91 QA: all ${#STEPS[@]} step(s) green — the launch console carries no"
	say "CoreUI, cursor or menu-key-equivalent record, and the suites are unmoved."
else
	say ""
	say "Phase 91 QA: $fail check(s) failed"
fi
exit $(( fail > 0 ))
