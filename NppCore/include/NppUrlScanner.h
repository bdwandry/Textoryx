// NppUrlScanner.h — the clickable-link URL scanner (Phase 58).
//
// Windows: Notepad_plus.cpp:3325-3672 — the free-function family behind
// Notepad_plus::addHotSpot (the URL_INDIC hot-spot painting) and the
// SCN_DOUBLECLICK URL branch (NppNotification.cpp:383-437). Ported verbatim,
// the state machines included; the one Windows-API call in the family,
// InternetCrackUrl (isUrl :3645), becomes nppInternetCrackUrlApprox below
// (Tier-2, docs/PLATFORM_MAPPING.md).
//
// The port's documents are always SC_CP_UTF8 (NppCommon.h), so the callers
// hand these functions the UTF-32 wide copy of the visible text — the same
// shape the reference feeds after its MultiByteToWideChar(cp) hop.
//
// ---------------------------------------------------------------------------
// Notepad_plus.cpp:3325-3330 isUrlSchemeStartChar — "scheme may start here".
bool nppIsUrlSchemeStartChar(wchar_t c);

// Notepad_plus.cpp:3331-3337 isUrlSchemeDelimiter — characters allowed
// immediately before the scheme.
bool nppIsUrlSchemeDelimiter(wchar_t c);

// Notepad_plus.cpp:3345-3386 isUrlTextChar — a character that is part of the
// URL text proper (no whitespace — the unicode space family included — and no
// query-special character).
bool nppIsUrlTextChar(wchar_t c);

// Notepad_plus.cpp:3388-3398 isUrlQueryDelimiter — the query key separators.
bool nppIsUrlQueryDelimiter(wchar_t c);

// Notepad_plus.cpp:3401-3416 isUrlSchemeSupported — the six built-in schemes
// plus the user's list (the Cloud & Link page's uriCustomizedSchemes edit,
// NppGUI::_uriSchemes). The reference's i == 0 early-return (an empty token
// in the list aborts the whole scan) is kept verbatim.
bool nppIsUrlSchemeSupported(const wchar_t* url, int remainingLength);

// Notepad_plus.cpp:3424-3459 scanToUrlStart — find the next scheme candidate
// at or after text[start]; distance/schemeLength carry the outcome, verbatim
// (including the distance-to-end text on failure).
bool nppScanToUrlStart(const wchar_t* text, int textLen, int start,
                       int* distance, int* schemeLength);

// Notepad_plus.cpp:3475-3563 scanToUrlEnd — the HostAndPath/Query/Fragment
// state machine that measures the URL tail (the quoted-query pattern
// ?abc;def;fgh="i j k"&'l m n'+opq is what passes through).
void nppScanToUrlEnd(const wchar_t* text, int textLen, int start, int* distance);

// Notepad_plus.cpp:3566-3576 removeUnwantedTrailingCharFromEnclosedUrl —
// drop the apostrophe/grave-accent wrapper when the URL sits inside one.
void nppRemoveUnwantedTrailingCharFromEnclosedUrl(int start, const wchar_t* text, int* length);

// Notepad_plus.cpp:3581-3627 removeUnwantedTrailingCharFromUrl — peel one
// trailing punctuation (".,:;?!#") or unbalanced closing bracket; call until
// it returns false.
bool nppRemoveUnwantedTrailingCharFromUrl(const wchar_t* text, int* length);

// Notepad_plus.cpp:3638-3672 isUrl — the entry point addHotSpot loops over:
// true with the URL length in *segmentLen when a valid URL starts at
// text[start], false with the skip distance (the failed-crack whole-candidate
// skip included — "to avoid potentially catastrophic backtracking").
bool nppIsUrl(const wchar_t* text, int textLen, int start, int* segmentLen);

// The InternetCrackUrl(text + start, len, 0, &components) gate of isUrl
// (:3642-3645), approximated for macOS (Tier-2). What the WinINet call
// decides, in the order the scanner can observe it:
//   * the scheme (up to the first ':') must be non-empty — the scanner's
//     scheme state machine already guarantees it;
//   * "<scheme>://rest": the host (up to the first '/', '?' or '#', with an
//     optional "user[:pass]@" userinfo prefix) must be non-empty, and the
//     optional ":port" tail must be digits (an empty port is accepted, the
//     ReactOS wininet CrackUrl parse_port semantics — real WinINet agrees on
//     every input the scanner can produce);
//   * "<scheme>:rest" without "//": a hostless URL — accepted when the rest
//     is non-empty (the mailto:/news:/skype: forms of the shipped scheme
//     lists);
//   * unknown schemes crack fine (INTERNET_SCHEME_UNKNOWN is a documented
//     nScheme value — this is what makes Notepad++'s uriCustomizedSchemes
//     feature work at all), so the scheme name itself never fails the gate.
// The components output is not needed — isUrl only tests the return value —
// so only the boolean is modeled.
bool nppInternetCrackUrlApprox(const wchar_t* url, int len);
