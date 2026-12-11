// NppGlobalStyles.cpp — the factory GlobalOverride.
//
// Phase 7 shipped this file with the 53-entry <GlobalStyles> factory seed
// (nppDefaultGlobalStyles), the boot workaround that kept the editor correct
// before the stylers XML chain existed. Phase 37 retires that seed: the live
// widget table is now NppParameters::_widgetStyleArray, fed by the load()
// stylers.xml chapter (Parameters.cpp loadStylersXml → getUserStylersFrom
// XmlTree), which copies stylers.model.xml on first launch — byte-identical
// values, the real source chain the Windows build uses. The editor reads it
// through NppParameters::getGlobalStylers()/getMiscStylers() (the port's
// nppGlobalStylerArray() seam) exactly where the Windows code calls
// nppParams.getMiscStylerArray().
//
// The XML attribute feed StyleArray::addStyler(styleID, styleNode) lives in
// Parameters.cpp next to the getKwClassFromName keyword-class mapper it
// calls (Parameters.cpp:5465).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppGlobalStyles.h"

// The factory GlobalOverride: all toggles false — the reference's NppGUI
// default (NppParameters._globalOverride is value-initialized, Parameters.h
// :1852; the config.xml <GlobalOverride> reader flips the toggles — the
// Preferences chapter, Phase 43).
const NppGlobalOverride& nppDefaultGlobalOverride()
{
	static const NppGlobalOverride instance;
	return instance;
}
