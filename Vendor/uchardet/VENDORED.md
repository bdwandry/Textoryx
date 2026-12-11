# Vendored: uchardet

Copied **verbatim** from the reference repository (read-only host):

- Source: `notepad-plus-plus/PowerEditor/src/uchardet/*.{cpp,h}` (26 `.cpp` + 22 `.h`)
- Notepad++ vendors the uchardet fork (https://github.com/BYVoid/uchardet) — Mozilla
  universalchardet with a C API (`uchardet.h`).

Why vendored instead of a system package: Notepad++ for Windows compiles this exact
source tree into the app (`FileManager::detectCodepage`, Buffer.cpp:2022, calls the
`uchardet_*` C API). Using the same sources keeps charset-detection results identical
between the Windows reference and the macOS port — same models, same thresholds,
same tie-breaking.

The `.tab` frequency tables ARE copied: `CharDistribution.cpp` `#include`s them
as compile-time source (`#include "JISFreq.tab"` …), so they are part of the build.

Build notes: all 26 translation units compile clean with Apple clang (`-std=c++17`),
no platform patches were needed. Linked into the app as the static `UchardetLib`
target (project.yml).

License: the library carries its own MPL/GPL/LGPL triple license (see the file
headers); Notepad++ itself is GPL-3.0 — same combination as the Windows build.
