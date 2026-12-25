#!/bin/zsh
# Phase-58 QA capture — the port side of the parity sweep.
#
# Revived 2026-12-25 as a thin wrapper over tools/nppshot.py's port mode,
# because that mode already is this script's job, done to the family's
# standard: a sandboxed launch (-settingsDir, NPP_QA_INSTANCE_DIR,
# NPP_QA_NO_DOCK, NPP_QA_SKIP_SELFTEST), the hook's own log line as the
# readiness marker, the photograph by window id, and the instance ended by the
# tool. The wrapper adds the one thing nppshot does not know: Phase 58's state
# names — NPP_QA_PHASE58=<mode> — and the repository's capture folder.
#
# The old version of this script launched the port bare (no settings dir at
# all — the phase-70 hazard: a bare launch writes the user's real tree), read
# the FRONTMOST window's bounds through System Events (an activation the Dock
# rule forbids, and a region is whatever happens to be on top), and wrote
# into /var/folders — where the machine's cleanup ate the captures between
# 2026-12-15 and 2026-12-24, which is why parity.py had nothing to compare
# when the sweep came back around. Evidence that vanishes is evidence that
# stops gating; these land in qa/phase58/captures/port/, committed under the
# .gitignore keep-list.
#
# Usage:  ./shoot.sh <idx> <mode> <name>
#         e.g. ./shoot.sh 01 searching searching
# The ten modes are the hook's own (NPP_QA_PHASE58 in AppDelegate's _qa58Act):
# searching, searchfill, multiinst, multiinstfmt, cloud, linkoff, perf,
# perfoff, misc, miscmru. The dialog is photographed by title — "Preferences"
# — and nppshot's capture_window carries the phase-107 lesson: on macOS
# 27.3.1 a child window's id returns the parent's surface, so the dialog is
# verified and, when the surface is not its own, cropped to its measured rect.
set -u
PORT=/Users/bwandrych/Desktop/notepad-plus-plus-macos
OUT="$PORT/qa/phase58/captures/port"

idx="$1"; mode="$2"; name="$3"
mkdir -p "$OUT"

exec python3 "$PORT/tools/nppshot.py" port "$OUT/${idx}-${name}.png" \
	--env "NPP_QA_PHASE58=$mode" \
	--wait "p58-qa: $mode " \
	--title "Preferences"
