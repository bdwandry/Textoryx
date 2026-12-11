// NppFindCommandIds.h — the Find/Replace "saved command" wire ids the macro
// chain uses (Phase 43).
//
// Windows source: PowerEditor/src/ScintillaComponent/FindReplaceDlg_rc.h
// (the dialog control ids) + winres.h `IDOK`.
//
// On Windows these numbers are the dialog's control ids, because the recorded
// Find/Replace step is literally the WM_COMMAND the user clicked:
// FindReplaceDlg::saveInMacro (:4467-4516) replays its own dialog state as a
// WM_FRSAVE_INT/WM_FRSAVE_STR message stream to Notepad_plus (NppBigSwitch.cpp
// :1668-1681), and each step becomes one recordedMacroStep of type mtSavedSnR
// whose `_message` is the control id. FindReplaceDlg::execSavedCommand
// (:4647-4926) reads that stream back.
//
// macOS has no dialog control ids (the port's NppFindDialog is AppKit
// target/action — see docs/PLATFORM_MAPPING.md, Phase 43), but the numbers are
// still the *format* of a recorded macro: a macro saved into shortcuts.xml on
// Windows (Phase 44 reads/writes the same file) carries them verbatim. They are
// therefore ported as data, with the reference's exact values, and used only by
// the macro chain — never as UI identifiers.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

// winres.h (IDOK) — the Find dialog's default button, i.e. "Find Next". The
// port has no winres.h; only this one dialog id is part of the macro format.
#ifndef IDOK
#define IDOK 1
#endif

// --- the saved-command meta ids (FindReplaceDlg_rc.h:122-124) -------------
#define IDC_FRCOMMAND_INIT     1700   // "a new saved command starts here"
#define IDC_FRCOMMAND_EXEC     1701   // "execute it with this verb" (value = EXEC id)
#define IDC_FRCOMMAND_BOOLEANS 1702   // the option-flag word below (value = IDF_* mask)

// --- the dialog control ids a saved command streams through ----------------
#define IDFINDWHAT                     1601
#define IDREPLACEWITH                  1602
#define IDREPLACE                      1608
#define IDREPLACEALL                   1609
#define IDCCOUNTALL                    1614
#define IDCMARKALL                     1615
#define IDNORMAL                       1625   // value = SearchType (quirk: the id is
	                                           // always IDNORMAL, whatever the mode is)
#define IDC_IN_SELECTION_CHECK         1632
#define IDC_CLEAR_ALL                  1633
#define IDC_REPLACE_OPENEDFILES        1635
#define IDC_FINDALL_OPENEDFILES        1636
#define IDC_FINDALL_CURRENTFILE        1641
#define IDD_FINDINFILES_FILTERS_COMBO  1652
#define IDD_FINDINFILES_DIR_COMBO      1653
#define IDD_FINDINFILES_FIND_BUTTON    1656
#define IDD_FINDINFILES_REPLACEINFILES 1660
#define IDD_FINDINFILES_REPLACEINPROJECTS 1665
#define IDD_FINDINFILES_FINDINPROJECTS 1666
#define IDC_FINDPREV                   1721
#define IDC_FINDNEXT                   1723

// --- the FindOption flag bits (FindReplaceDlg_rc.h, the `IDF_*` masks) -----
// Note the two families share numbers on purpose: the dialog control ids and
// the flag bits are different namespaces in the reference (IDC_FINDALL_OPENEDFILES
// is 1636, IDF_FINDINFILES_PROJECT2_CHECK is 256).
#define IDF_WHOLEWORD                     1
#define IDF_MATCHCASE                     2
#define IDF_PURGE_CHECK                   4
#define IDF_STYLEFOUND_CHECK              8
#define IDF_MARKLINE_CHECK                16
#define IDF_FINDINFILES_RECURSIVE_CHECK   32
#define IDF_FINDINFILES_INHIDDENDIR_CHECK 64
#define IDF_IN_SELECTION_CHECK            128
#define IDF_FINDINFILES_PROJECT1_CHECK    128
#define IDF_FINDINFILES_PROJECT2_CHECK    256
#define IDF_FINDINFILES_PROJECT3_CHECK    512
#define IDF_WRAP                          256
#define IDF_WHICH_DIRECTION               512
#define IDF_REDOTMATCHNL                  1024

// FindReplaceDlg.h:568-572 — the saveInMacro() operation classes (which parts
// of the dialog state the step carries).
#define FR_OP_FIND    1
#define FR_OP_REPLACE 2
#define FR_OP_FIF     4
#define FR_OP_GLOBAL  8
#define FR_OP_FIP     16
