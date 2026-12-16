// NppProductName.h — this product's own identity: the name it calls itself, the
// folder it keeps its settings in, the page it sends a user to for updates.
//
// The Windows reference spells its own name into everything the user can see:
// the title bar is `"<file> - Notepad++"` (Notepad_plus.cpp:4362-4397 builds it
// from `_pPublicInterface->getClassName()`), the Help menu has "About
// Notepad++" (`Notepad_plus.rc`, IDM_ABOUT), english.xml says "The file is
// already opened in Notepad++." (`<FileAlreadyOpenedInNpp>`), the installer
// writes `%APPDATA%\Notepad++` (nppSetup.nsi), and the artifacts are
// `npp.<version>.…`. The port ports those strings and substitutes this file's
// value for the name, because the product they describe is Textoryx.
//
// What is NOT renamed, and why it stays:
//
//   * Every internal identifier — `NppCore`, `NppParameters`, `NPPM_*`,
//     `IDM_*`, `Npp*.mm`, the `npp` prefixes. Each one names the routine in the
//     Windows source it came from, and the `file:line` citations that make this
//     port auditable resolve against those names. Renaming them would sever the
//     link between a ported routine and its origin, which is the one thing
//     keeping a 1:1 claim checkable (docs/HANDOVER.md, "The 1:1 claim, audited").
//   * Every string that names the *Windows* program rather than this one: the
//     Help menu's "Notepad++ Home", "Notepad++ Project Page", "Notepad++ Online
//     User Manual" and "Notepad++ Community (Forum)" open Notepad++'s own pages,
//     so they keep Notepad++'s name; `notepad++.exe`, `HKCR\Notepad++`, the
//     installer's paths and the vendored Scintilla/Lexilla/uchardet/pugixml
//     trees are the same kind of statement about a different codebase.
//   * The session file's `.npp` extension and the `npp.ini`-style file names:
//     those are formats, and keeping them is what lets a Textoryx session open
//     in Notepad++ and back.
//
// The seam is deliberately narrow. Strings that are one literal in the
// reference stay one literal here — `"Are you sure you want to reload the
// current file and lose the changes made in Textoryx?"` is written out rather
// than composed from `NppProductName`, so a reader comparing this port to the
// reference still sees the reference's sentence and can check the substitution
// by eye. `qa/phase97` is what stops the two halves of that discipline drifting:
// it fails the launch if any user-visible string names the product something
// other than `NppProductName`, and fails it again if the built bundle's
// `CFBundleName`, its window title and its menu titles disagree with each other.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <string>

// The name the product uses for itself. What the title bar, the app menu, the
// About dialog, the Finder's "Edit with …" verb and every message box that
// means "this application" all say.
inline constexpr const wchar_t* NppProductName = L"Textoryx";

// The same value for the callers that need UTF-8 (NSMenu and NSAlert take
// NSString, and NSStringFromW() is the App-side bridge, not available here).
inline constexpr const char* NppProductNameUtf8 = "Textoryx";

// The leaf of the settings directory: `~/Library/Application Support/Textoryx`,
// the counterpart of `%APPDATA%\Notepad++` (nppSetup.nsi's `SetShellVarContext`
// + `$APPDATA\Notepad++`, docs/PLATFORM_MAPPING.md "Settings location"). The
// folder the previous name left behind is copied forward on first launch —
// Sources/App/NppSettingsMigration.mm, and the reason it is a copy rather than
// a move is recorded there.
inline constexpr const wchar_t* NppSettingsFolderName = L"Textoryx";

// The folder the previous name left behind: `~/Library/Application Support/
// Notepad++`, and the only place in this tree that still spells that name in a
// path. NppSettingsMigration.mm copies it forward once, on the first launch
// under the new name, and leaves it where it was afterwards.
inline constexpr const wchar_t* NppLegacySettingsFolderName = L"Notepad++";

// The releases page. IDM_UPDATE_NPP's road ends here when there is no updater
// helper to launch, which on this platform is always (NppUpdater's Tier-4
// helper): the reference's item would have offered a Windows Notepad++
// installer, and this one offers this product's own builds.
inline constexpr const wchar_t* NppReleasesUrl =
	L"https://github.com/bdwandry/Textoryx/releases";

// The port's OWN release number, on its own axis.
//
// The four numbers in `NppCore::version()` are the upstream release this port was
// made from — 8, 9, 9, 1 — and they stay exactly as they are: they are what
// `NPPM_GETNPPVERSION` answers and what plugins gate their features on, so bumping
// them here would tell a plugin it is running against a build of Notepad++ that has
// never existed. What a person downloads and installs, though, is a release of THIS
// project, and that number is the two lines below — the only place it is written: it is what the bundle declares, what the
// artifact files are named after, what the mounted volume is called and what the
// GitHub release is tagged.
//
// Both facts are in the one line the About dialog shows. That is deliberate — a
// reader who is given only the port's number cannot tell which product it is,
// and a reader given only "8.9.9.1" will look for a Windows updater that is not here.
inline constexpr const wchar_t* NppPortVersion = L"1.0.2";
inline constexpr const char* NppPortVersionUtf8 = "1.0.2";

// What the parenthetical half of a version display should say about the OTHER
// number. macOS's standard About panel builds its line as
// `Version <short> (<build>)`, and for this product both bundle fields carry the
// port's release — so left alone the panel prints that number twice, which is
// true, means nothing, and wastes the only place a user looks to find out what the
// application is a port of (measured 2026-12-15: `Version 1.0.0 (1.0.0)`). The
// panel's build field therefore says this label plus the upstream number instead.
//
// It names Notepad++ because that is what the number belongs to. The number itself
// is not written here: it comes from `NppCore::versionProductString()`, so the day
// the port is rebased this line moves with it and cannot claim an old upstream.
inline constexpr const wchar_t* NppPortedFromLabel = L"Notepad++ Port ";
