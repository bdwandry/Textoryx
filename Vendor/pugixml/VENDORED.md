# Vendored: pugixml

Copied **verbatim** from the reference repository (read-only host):

- Source: `notepad-plus-plus/PowerEditor/src/pugixml/` (`pugixml.hpp`,
  `pugiconfig.hpp`, `pugixml.cpp`, `LICENSE.md`) — pugixml **1.16** (MIT).

Why vendored instead of a system package: Notepad++ for Windows compiles this exact
tree (`PowerEditor/src/CMakeLists.txt:175,331-332`), and the ported `NppXml` wrapper
(`NppCore/include/NppXml.h`, copied verbatim from `PowerEditor/src/NppXml.h`) is
written against it. Same parser ⇒ byte-identical XML load/save semantics for the
config-file formats (`config.xml`, later `shortcuts.xml`, `session.xml`, …).

Build notes:

- **One documented patch** (the only deviation from the reference copy):
  `pugiconfig.hpp` — `#define PUGIXML_CHARCONV_FLOAT` is commented out with an
  `NPP-MACOS-PORT` marker. The flag (a Windows-libc convenience) routes
  float/double attribute parsing through `std::from_chars`, which libc++ marks
  available only on macOS 26 — this port targets macOS 15. The `#else` branch
  (`strtod`) is pugixml's own default configuration; the ported code paths
  read no float attributes today (config.xml `History` is int/bool/string).
  `diff PowerEditor/src/pugixml/pugiconfig.hpp Vendor/pugixml/pugiconfig.hpp`
  shows exactly this hunk and nothing else.
- The reference `pugiconfig.hpp` defines **`PUGIXML_HEADER_ONLY`** (plus
  `PUGIXML_NO_XPATH`), so `pugixml.cpp` is **not** compiled as its own object —
  `pugixml.hpp` pulls the body into every translation unit that includes
  `NppXml.h` (`PUGIXML_SOURCE` guard keeps it single-compiled); `pugixml.cpp`
  is kept for tree fidelity and excluded from the `NppCore` target
  (project.yml). All translation units that `#include <NppXml.h>` compile the
  header inline (`NppCore` builds with `-std=c++20`; `NppXml.h` needs
  `<concepts>`).
- Notepad++ vendors pugixml in **UTF-8 char mode** (`PUGIXML_WCHAR_MODE` is off:
  `pugi::string_t` = `std::string`, attributes are stored UTF-8). Wide paths work
  through pugixml 1.14+ `load_file/save_file(const wchar_t*)` overloads — on
  POSIX these convert the `wchar_t` path with pugixml's own locale-independent
  UTF-8 codec (`open_file_wide`/`convert_path_heap`), so non-ASCII user
  directories round-trip (our UTF-32 `wchar_t` is handled by the same codec).
- `save_file(..., pugi::format_save_file_text)` ("text mode") writes the platform
  native EOL — CRLF on Windows, LF on macOS. Same mechanism, platform-native
  output; documented in `docs/PLATFORM_MAPPING.md` (config.xml content stays
  schema-identical).
