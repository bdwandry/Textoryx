#!/usr/bin/env python3
"""make_app_icon_catalog.py — the app's asset catalog (Tier: pixel-verbatim).

Source: Resources/AppIcon.icns (itself tools/convert_app_icon.py output, the
        original PowerEditor/src/icons/npp.ico, pixel-verbatim, Phase 18).
Output: Resources/Assets.xcassets/AppIcon.appiconset/ — the icon PNGs the
        .icns already carries, plus Contents.json.

Why a catalog exists at all: AppKit resolves a bundle's named art through
CoreUI, and `+[CUICatalog defaultUICatalogForBundle:]` opens the bundle's
`Assets` catalog — the compiled `Contents/Resources/Assets.car`. The bundle
shipped none, so every such open failed and CoreUI logged

    CoreUI: -[CUICatalog initWithName:fromBundle:error:] unable to find a
    bundle 'NSBundle </…/Notepad++.app> (loaded)' with identifier
    'org.notepadpp.macos'

twice per attempt (one `E`, one `F` record), six to seven records per distinct
name. The port names its art through +[NSImage imageNamed:] — the toolbar's
~40 buttons (NppToolbarView.mm:182-200,775), the tab bar, the docking captions
(NppDockingContainerView.mm:191), the panel toolbars, the Find glyph — and it
names *deliberate* misses at the same time, because dark-mode resolution asks
for `<name>-dark` and `<name>-light` before falling back to `<name>`
(NppDarkModeSupport.mm:177-198). Measured on a launch: 222 records. They are
os_log-only, so a terminal run hides them and Xcode's console shows every one.

The catalog is the fix at the root: with a compiled `Assets.car` in the bundle
the open succeeds and the records stop. It also completes what the build
already asks for — XcodeGen emits `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`
for the app target, which until now named a catalog that did not exist.

Nothing is re-drawn or resampled: `iconutil -c iconset` unpacks the bitmaps
the .icns holds (16, 32, 64, 128 and 256 px — the Windows ICO's sizes), and
each becomes the slot of the same name. Slots the ICO never had (512, 1024)
are left unassigned, which actool accepts without a warning; the shipped
AppIcon.icns stays the icon, and actool's partial plist writes the same
CFBundleIconFile=AppIcon the Info.plist already carries, plus
CFBundleIconName=AppIcon for the catalog copy.

Usage: python3 tools/make_app_icon_catalog.py
"""
import json
import os
import shutil
import subprocess
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
ICNS = os.path.join(REPO, "Resources", "AppIcon.icns")
CATALOG = os.path.join(REPO, "Resources", "Assets.xcassets")
SET = os.path.join(CATALOG, "AppIcon.appiconset")

# The macOS app-icon slots, in the order actool wants them: the file name
# iconutil writes, and the "size"/"scale" pair that names it in the set.
SLOTS = (
    ("icon_16x16.png", "16x16", "1x"),
    ("icon_16x16@2x.png", "16x16", "2x"),
    ("icon_32x32.png", "32x32", "1x"),
    ("icon_32x32@2x.png", "32x32", "2x"),
    ("icon_128x128.png", "128x128", "1x"),
    ("icon_128x128@2x.png", "128x128", "2x"),
    ("icon_256x256.png", "256x256", "1x"),
    ("icon_256x256@2x.png", "256x256", "2x"),
    ("icon_512x512.png", "512x512", "1x"),
    ("icon_512x512@2x.png", "512x512", "2x"),
)


def main():
    if not os.path.exists(ICNS):
        raise SystemExit("missing %s — run tools/convert_app_icon.py first" % ICNS)

    tmp = tempfile.mkdtemp(prefix="npp-iconset-")
    try:
        iconset = os.path.join(tmp, "AppIcon.iconset")
        subprocess.run(["iconutil", "-c", "iconset", ICNS, "-o", iconset],
                       check=True)
        unpacked = {name: os.path.join(iconset, name)
                    for name in os.listdir(iconset) if name.endswith(".png")}
        if os.path.isdir(SET):
            shutil.rmtree(SET)
        os.makedirs(SET)

        images = []
        for name, size, scale in SLOTS:
            src = unpacked.get(name)
            if src is None:
                continue            # a size the Windows ICO never had
            shutil.copyfile(src, os.path.join(SET, name))
            images.append({"size": size, "idiom": "mac", "filename": name,
                           "scale": scale})

        with open(os.path.join(CATALOG, "Contents.json"), "w") as f:
            json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)
            f.write("\n")
        with open(os.path.join(SET, "Contents.json"), "w") as f:
            json.dump({"images": images,
                       "info": {"author": "xcode", "version": 1}}, f, indent=2)
            f.write("\n")
    finally:
        shutil.rmtree(tmp)

    print("%s: %d slot(s) from %s (%s)"
          % (os.path.relpath(SET, REPO), len(images), os.path.relpath(ICNS, REPO),
             ", ".join(i["filename"] for i in images)))
    print("actool compiles it to Contents/Resources/Assets.car, which is what "
          "CoreUI needs to resolve the bundle's named art.")


if __name__ == "__main__":
    main()
