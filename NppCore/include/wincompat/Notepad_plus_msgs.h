// Notepad_plus_msgs.h — the reference's header name, for the macOS port's
// opt-in migration layer (docs/PLUGIN_MIGRATION.md §3).
//
// The port's copy of the contract is `NppNotepadPlusMsgs.h`: all 118 `NPPM_*`
// ids and all 33 `NPPN_*` codes **value-identical** to the reference's
// (Notepad_plus_msgs.h), with the reference's `WM_USER`-derived base spelled as
// `kNppPluginMsgBase 0x0400` because there is no `<windows.h>` to take it from.
// Every offset is unchanged, so a plugin's `NPPM_GETCURRENTSCINTILLA` is the same
// number on both platforms (docs/PLUGIN_API.md §7.4).
//
// What the reference's file also carries, and where it lives here:
//
//   `CommunicationInfo`        — here, in NppNotepadPlusMsgs.h (the reference
//                                declares it inside the NPPM_MSGTOPLUGIN block).
//   `enum LangType`            — NppConstants.h:256, value-identical; included
//                                below, because `NPPM_GETCURRENTLANGTYPE` and the
//                                language family all speak it.
//   `enum class MacroStatus`   — NppMacro.h:55 (a heavier header the port's own
//                                macro engine uses). Include it if you need it.
//   `ExternalLexerAutoIndentMode`, `winVer`, `Platform` — Tier-4: the port links
//                                its lexers into LexillaLib and never loads an
//                                external lexer, and there is no Windows version
//                                to report. Defined below so a plugin that merely
//                                names them still compiles; nothing here will
//                                ever answer one (docs/PLUGIN_API.md §7.8).
//
// Opt-in: only found through NppCore/include/wincompat/ on the header search
// path.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "NppNotepadPlusMsgs.h"   // the NPPM_* / NPPN_* ids + CommunicationInfo
#include "NppConstants.h"         // enum LangType (the reference: Notepad_plus_msgs.h:27-43)

// --- the reference's remaining enums (Notepad_plus_msgs.h:45-49) ------------
enum class ExternalLexerAutoIndentMode { Standard, C_Like, Custom };

enum winVer { WV_UNKNOWN, WV_WIN32S, WV_95, WV_98, WV_ME, WV_NT, WV_W2K, WV_XP, WV_S2003,
              WV_XPX64, WV_VISTA, WV_WIN7, WV_WIN8, WV_WIN81, WV_WIN10, WV_WIN11 };

enum Platform { PF_UNKNOWN, PF_X86, PF_X64, PF_IA64, PF_ARM64 };
