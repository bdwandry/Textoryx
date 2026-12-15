// NppCore.h — umbrella for the platform-independent C++ port of the Notepad++
// Windows application core (reference: ~/Desktop/notepad-plus-plus/PowerEditor/src).
//
// RULE: nothing in NppCore may include <windows.h> or <AppKit/*>. OS-specific
// services are injected from the Objective-C++ layer via abstract interfaces,
// and Windows-only APIs get documented native ports (see NppTextUnicode.h).
//
// Status (Phase 9): ported base utilities — Utf8.h, Utf8_16, FileInterface
// (POSIX_IO_File), keys.h + WindowsVKCodes.h, menuCmdID.h, NppConstants.h,
// NppBaseTypes.h, NppCommon (string/path/log helpers), NppFileStatus
// (FILETIME + stat bridge), NppAppDefaults (Parameters types + settings seam),
// NppScintillaEditView (abstract view seam), NppNotepadPlusHost (app callback
// seam), Buffer.{h,cpp} (document model + FileManager buffer set; file I/O
// Phases 19–24);
// self-tests in NppSelfTest + NppBufferSelfTest.
#pragma once

#include <string>

namespace NppCore
{
	// The version block — the reference's resource.h:20-30, and its ONE home here.
	// The reference keeps one version in four notations, all of them read out of
	// the same header: NOTEPAD_PLUS_VERSION (the display string the About and
	// Debug Info dialogs print, AboutDlg.cpp:272), VERSION_PRODUCT_VALUE +
	// VERSION_DIGITALVALUE (the file-version resource Explorer shows and the
	// plugin index reads), and VERSION_INTERNAL_VALUE (the X.Y form the updater's
	// parameters carry, Parameters.cpp:9529, and what NPPM_GETNPPVERSION answers,
	// NppBigSwitch.cpp:1580). A port that stores the same version in two places
	// gets them to disagree — the bundle used to say 1.0 while the app reported
	// 8.991 — so every notation is derived from this one struct, and
	// `qa/phase81/pkg.py` fails the build if the bundle's Info.plist, the Debug
	// Info dialog's first line and the packaged file name ever stop agreeing
	// (docs/PACKAGING.md, "One version, in the reference's four notations").
	struct Version
	{
		int major;
		int minor;
		int patch;
		int rev;
	};

	// resource.h:29 — VERSION_DIGITALVALUE 8, 9, 9, 1.
	Version version();

	// resource.h:22 — NOTEPAD_PLUS_VERSION, verbatim: the Debug Info dialog's
	// first line is this string plus the arch suffix, here and there.
	std::string versionString();

	// resource.h:26 — VERSION_PRODUCT_VALUE ("8.9.9.1"): the file-version
	// resource's product version, and the field the reference's packages are named
	// after (the reference's packages are `npp.<this>.Installer.x64.exe`).
	std::string versionProductString();

	// This port's own release number — "1.0.0", from NppProductName.h.
	//
	// It is a DIFFERENT FACT from version(), not a second spelling of it: the four
	// numbers there are the upstream release this port was made from and what
	// plugins gate features on, while this one is what the bundle declares, what the
	// artifact files and the disk volume are named after, and what the GitHub release
	// is tagged. Conflating them would either lie to a plugin or rename a release.
	std::string portVersion();

	// resource.h:25 — VERSION_INTERNAL_VALUE ("8.991"): the X.Y form, made by the
	// rule written above that line ("if VERSION_DIGITALVALUE == 4,7,1,0 then
	// X=4, Y=71"). This is the number plugins gate features on, so it is the
	// answer of NPPM_GETNPPVERSION and of nppReportedVersionString()
	// (NppAppDefaults.h, docs/PLUGIN_API.md §7.5).
	std::string versionInternalString();
}
