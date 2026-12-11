#!/bin/zsh
# Phase-59 QA capture: the print engine rendered OFFSCREEN only (the hard
# printer-safety rule — NPP_QA_PHASE59 never builds an NSPrintOperation, every
# page goes into a CGBitmapContext PNG / CGPDFContext PDF owned by this
# script). Launch the port with NPP_QA_PHASE59=<mode>, wait for the p59-qa:
# log line, SIGKILL the instance.
#
# Usage: shoot.sh <mode> <out-dir>      mode = bands | ff | sel
set -u
APP="/Users/bwandrych/Desktop/notepad-plus-plus-macos/build/DerivedData/Build/Products/Debug/Notepad++.app"
BIN="$APP/Contents/MacOS/Notepad++"

mode="${1:-bands}"
out="${2:-/tmp/p59-$mode}"
log="/tmp/p59_$mode.log"

rm -rf "$out" "$log"; mkdir -p "$out"
pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null
sleep 1

NPP_QA_PHASE59="$mode" NPP_QA_PHASE59_OUT="$out" "$BIN" > "$log" 2>&1 &

# Wait for the QA hook's log line.
for i in {1..40}; do
  grep -q "p59-qa: $mode " "$log" && break
  sleep 0.5
done
sleep 1

pkill -9 -f "^[^ ]*/Contents/MacOS/Notepad" 2>/dev/null

echo "log:  $log"
echo "out:  $out"
grep "p59-qa:" "$log"
