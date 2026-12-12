// Docking.h — the reference's header name, for the macOS port's opt-in
// migration layer (docs/PLUGIN_MIGRATION.md §3, §7).
//
// A docking plugin writes `#include "Docking.h"` to get `DockedWidgetData`
// (old name `tTbData`), the `CONT_*`/`DOCKCONT_MAX` container ids and the
// `DWS_*` mask before it sends NPPM_DMMREGASDCKDLG. The port's copy of that
// contract is `NppPluginDocking.h`: the same field names, the same order, the
// same values, with the two handles replaced the way `NppData`'s three `HWND`s
// already were — `hClient` holds the `NSView *` the plugin created, `hIconTab`
// an `NSImage *` (docs/PLATFORM_MAPPING.md row 33).
//
// The `DWS_*` masks and the `DMN_*` notification codes come from
// `NppDocking.h`, which carries the reference's values once for both the host
// and the plugin, so this alias cannot drift from the code that reads them.
//
// Opt-in: only found through NppCore/include/wincompat/ on the header search
// path. A plugin written the native way includes NppPluginDocking.h directly
// and never sees this file.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include "NppPluginDocking.h"
