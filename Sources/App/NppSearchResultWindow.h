// NppSearchResultWindow.h — macOS counterpart of the Finder class
// (ScintillaComponent/FindReplaceDlg.h:138 + .cpp:576-1105, 5894-6550,
// Phase 28): the dockable "Search results" panel that receives every
// Find All / Find in Files / Replace in Files result.
//
// The Windows original is DockingDlgInterface(IDD_FINDRESULT) hosting one
// ScintillaEditView; the port registers through NppDockingManager
// (DWS_DF_CONT_BOTTOM | DWS_ICONTAB | DWS_ADDINFO, findAllIn :3938) with an
// NppEditorView as the panel content. The result grammar (search header /
// file header / "\tLine N: text" result lines / "(N hits)" / summary
// insertion), the two-buffer double-swap (foundInfos/markings 1<->2), the
// @MarkingsStruct lexer handshake, folding (searchHeader/fileHeader/result
// levels), double-click/Enter navigation, Delete removal, F4/F7 walk and
// the context menu are ported 1:1 — see the .cpp for line-by-line anchors.
//
// The engine talks to the panel through the C++ NppFinderSink shim
// (engineSink) so NppCore stays AppKit-free; Phase 29 adds the matching
// NppFinderGate shim (engineGate) for the "Find in these search results"
// line filter and the volatile-panel flag (canBeVolatiled).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#import "NppDockingContainerView.h"

#include <vector>

#include "NppFinder.h"        // FoundInfo, NppFinderSink, FindOption
#include "Scintilla.h"        // SearchResultMarkingLine / SearchResultMarkings

@class NppEditorView;
@class NppCommandDispatcher;
@class NppViewManager;
@class NppDockingManager;

NS_ASSUME_NONNULL_BEGIN

@interface NppSearchResultWindow : NSObject <NppDockablePanel>
{
	// Finder's state (FindReplaceDlg.h:189-218) — the double buffers swap
	// per search (beginNewFilesSearch), _pMain* selects the live one.
	std::vector<FoundInfo> _foundInfos1;
	std::vector<FoundInfo> _foundInfos2;
	std::vector<FoundInfo> *_pMainFoundInfos;
	std::vector<SearchResultMarkingLine> _markings1;
	std::vector<SearchResultMarkingLine> _markings2;
	std::vector<SearchResultMarkingLine> *_pMainMarkings;
	SearchResultMarkings _markingsStruct;
	intptr_t _previousLineNumber;
	unsigned int _nbFoundFiles;
	intptr_t _lastFileHeaderPos;
	intptr_t _lastSearchHeaderPos;
	bool _longLinesAreWrapped;
	bool _purgeBeforeEverySearch;
	std::wstring _prefixLineStr;   // "Line" (find-result-line-prefix)
	class NppFinderSinkShim *_sink;
	class NppFinderGateShim *_gate;   // Phase 29 — canFind shim
}

// The panel's Scintilla view (Finder::_scintView).
@property (nonatomic, readonly) NppEditorView *scintView;

// The current editor view seam (Finder's _ppEditView + the WM_DOOPEN parent
// hop): gotoFoundLine/openAll run doOpen: + switchToFile through the
// dispatcher, then reset positionRestoreNeeded / centre through the view
// manager. Both installed at creation (AppDelegate).
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;
@property (nonatomic, weak) NppViewManager *viewManager;
// The docking manager (Finder::display ≡ NPPM_DMMSHOW/HIDE).
@property (nonatomic, weak) NppDockingManager *docking;

// The engine-facing sink (nppProcessAll's NppFinderSink argument).
- (NppFinderSink *)engineSink;
// The engine-facing line gate (Finder::canFind, :787 — the ProcessFindInFinder
// "Search only in found lines" filter, Phase 29).
- (const NppFinderGate *)engineGate;
// Finder::canFind (:787-802) — is there a source-panel result for this file
// on this (1-based) line? The index cursor advances monotonically per file,
// exactly like the reference's per-processRange-call indexBuffer.
- (BOOL)canFindPath:(const wchar_t *)fileName
         lineNumber:(size_t)lineNumber
    indexToStartFrom:(size_t *)indexToStartFrom;

// Finder::_canBeVolatiled (FindReplaceDlg.h:212, setVolatiled :176) — the
// main "Search results" panel is created with setVolatiled(false)
// (findAllIn :3918); the panels created by createFinder for "Find in these
// search results" default to true: they get the extra "Close these search
// results" menu item, never persist the wrap/purge FinderConfig flags
// (:6166/:6179) and never answer Clear all / Purge (:6537-6540).
@property (nonatomic) BOOL canBeVolatiled;

// ---- search lifecycle (Notepad_plus.cpp call sites) ------------------------
// FindReplaceDlg::beginNewFilesSearch (.h:362) — buffer swap + "Line"
// prefix + fold-old + the search header line ("Search \"...\" ").
- (void)beginNewFilesSearchWithSearchName:(const wchar_t *)searchName;
// Finder::finishFilesSearch (:6285) — merge buffers, @MarkingsStruct/
// fold properties, summary insertion into the search header, caret home.
- (void)finishFilesSearch:(int)count
		    countSearched:(int)searchedCount
searchedEntireNotSelection:(bool)searchedEntireNotSelection
		      findOptions:(const FindOption *)pFindOpt;

// Finder::addSearchLine (:5920) — the "Search \"...\"" header (public for
// the deferred Find-in-Finder flow; beginNewFilesSearch... runs it today).
- (void)addSearchLine:(const wchar_t *)searchName;
// Finder::addFileHitCount (:5958) — " (N hits)" into the file header.
- (void)addFileHitCount:(int)count;
// Finder::addSearchResultInfo (:5968) — the "(N hits in M files of K
// searched) [Mode: Case/Word]" summary.
- (void)addSearchResultInfo:(int)count
		      countSearched:(int)countSearched
 searchedEntireNotSelection:(bool)searchedEntireNotSelection
		  findOptions:(const FindOption *)pFindOpt;

// Finder::getHitsString (:5894) — "(1 hit)"/"(N hits)" — the dock-tab
// addInfo and the dialog's _findAllResultStr.
- (std::wstring)hitsString:(int)count;

// ---- operations (context menu + keys) ---------------------------------------
// Finder::setFinderStyle (FindReplaceDlg.cpp:6318-6374) — re-read the live
// SEARCHRESULT styler + global styles. Public for the WM_UPDATESCINTILLAS
// update path (the Style Configurator's apply — NppBigSwitch.cpp:2613).
- (void)setFinderStyle;
// Phase 55 — Notepad_plus.cpp:8726-8727's NPPM_INTERNAL_REFRESHDARKMODE +
// RedrawWindow pair for the Search Results panel (_findInFinderDlg). Every
// control here is a standard AppKit control, which the appearance switch
// re-themes on its own (Tier-1), so the pair reduces to the redraw half: the
// Scintilla colours are the caller's job (it re-feeds them through
// setFinderStyle first, exactly as the reference's own
// updateFinderScintilla + redraw pair does).
- (void)refreshDarkMode;
// Finder::setFinderStyleForNpc (FindReplaceDlg.cpp:6375-6388) — the panel's
// NPC representation after an Editing 2 / NPC change: !onlyColor re-runs
// showNpc with the isSearchResult flag, onlyColor re-colors only while NPC
// is shown.
- (void)setFinderStyleForNpc:(BOOL)onlyColor;

- (void)removeAll;                                   // :6127
- (void)openAll;                                     // :6136
- (void)copyPathnames;                               // :6146
- (void)copyLines;                                   // :6216 (Finder::copy)
- (void)copyVerbatim;                                // SCI_COPY
- (void)selectAllText;                               // SCI_SELECTALL
- (void)foldAll:(BOOL)expand;                        // NPPM_INTERNAL_SCINTILLAFINDER(U)NCOLLAPSE
- (void)wrapLongLinesToggle;                         // :6160
- (void)purgeToggle;                                 // :6173
- (BOOL)wrapLongLinesChecked;
- (BOOL)purgeBeforeEverySearchChecked;
@property (nonatomic, readonly) BOOL purgeBeforeEverySearch;	// read at findAllIn (:4008)

// Finder::deleteResult (:693) — Delete key on a header (whole fold) or a
// result line.
- (void)deleteResult;

// Finder::gotoFoundLine (:639) — open the hit's file + center; nOccurrence
// 0 = derive from the caret. Returns the in-line segment (0,0 = nothing).
- (std::pair<intptr_t, intptr_t>)gotoFoundLine:(size_t)nOccurrence;
- (std::pair<intptr_t, intptr_t>)gotoFoundLine;      // nOccurrence = 0

// Finder::gotoNextFoundResult (:913) — F4 (0/1 = next, -1 = previous).
- (void)gotoNextFoundResult:(int)direction;

// Finder::getResultFilePaths (:738).
- (std::vector<std::wstring>)getResultFilePaths:(BOOL)onlyInSelectedText;

// The panel's right-click menu (Finder::WM_CONTEXTMENU :6487-6552) — built
// fresh on every open (the public seam of the .mm's private builder).
- (NSMenu *)contextMenu;

// F7 (NppCommands.cpp:1688) — YES while the panel holds the focus.
- (BOOL)hasKeyboardFocus;
// focusOnFinder (FindReplaceDlg.h:371) — show + focus the result view.
- (void)focusOn;
// Finder::display(true) — show without stealing focus (the findAllIn
// no-hits branch :4051-4055: _pFinder->display() then the dialog's
// grabFocus()).
- (void)showPanel;
// Finder::display(false) — the Escape key + NPPM_INTERNAL_REMOVEFINDER.
- (void)hidePanel;

// The dock caption info "(N hits)" (data.pszAddInfo) — updated by the
// dialog after each search; the manager refreshes the caption.
@property (nonatomic, copy, readonly) NSString *addInfo;
- (void)setAddInfoHits:(int)hits;

// The keyDown intercepts (FinderProc :5170): Enter / Escape / Delete.
- (void)enterKeyPressed;
- (void)escapeKeyPressed;
- (void)deleteKeyPressed;

// First-creation lexer handshake (findAllIn :4013-4016) + the per-
// finishFilesSearch property re-set (the SETILEXER reset note :6308).
- (void)installMarkingsProperty;

// Self-test seam: the live found-info count (SCI_GETLINECOUNT == size+1).
- (size_t)foundInfoCount;

@end

NS_ASSUME_NONNULL_END
