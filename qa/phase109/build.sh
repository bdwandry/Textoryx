#!/bin/zsh
# qa/phase109/build.sh — build the two prototype binaries.
#
#   stubhost.exe       the Wine-side mirror host (mingw cross, PE)
#   bridgedaemon       the native half: links the port's OWN prebuilt Scintilla
#                      static libraries, so the daemon's editor is byte-for-byte
#                      the engine the app ships, not a second copy of it
set -e
HERE=${0:a:h}
PORT=${HERE:h:h}
BUILD="$HERE/build"
mkdir -p "$BUILD"

x86_64-w64-mingw32-gcc -O1 -Wall -o "$BUILD/stubhost.exe" "$HERE/stubhost.c" \
	-lws2_32 -I"$HERE"

clang++ -O0 -g -std=c++17 -fobjc-arc -x objective-c++ \
	-o "$BUILD/bridgedaemon" "$HERE/bridgedaemon.mm" -x none \
	-I"$PORT/Vendor/scintilla/include" -I"$PORT/Vendor/scintilla/cocoa" \
	-I"$PORT/Vendor/scintilla/src" \
	"$PORT/build/Products/Debug/libscintilla.a" \
	"$PORT/build/Products/Debug/libboostregex.a" \
	"$PORT/build/Products/Debug/liblexilla.a" \
	-framework Cocoa -framework QuartzCore -framework CoreGraphics \
	-framework CoreText -framework ApplicationServices \
	2> "$BUILD/daemon-link.log" || {
		tail -25 "$BUILD/daemon-link.log"
		echo "BUILD: daemon link failed — unresolved symbols above"
		exit 1
	}
echo "BUILD: ok"