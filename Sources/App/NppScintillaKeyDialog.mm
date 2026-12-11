// NppScintillaKeyDialog.mm — see NppScintillaKeyDialog.h.
// Layout numbers are IDD_SHORTCUTSCINT_DLG's dialog units × 1.5
// (shortcut.rc:44-66); the WM_COMMAND/WM_INITDIALOG line references are
// shortcut.cpp:1235-1430.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppScintillaKeyDialog.h"

#import "NppChromeAccessibility.h"

#import "NppShortcutDialog.h"	// the shared detached-session probe

#include <string>
#include <vector>

#include "NppCommon.h"		// string2wstring / wstring2string

namespace
{
	// IDD_SHORTCUTSCINT_DLG DIALOGEX 0, 0, 282, 115 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 282 * kDLU;
	constexpr CGFloat kDlgH = 115 * kDLU;

	NSString *NSStringFromA(const std::string &s)
	{
		return [NSString stringWithUTF8String:s.c_str()];
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1 (the
// NppGoToLineDialog convention).
@interface NppScintillaKeyDialogFlippedView : NSView
@end
@implementation NppScintillaKeyDialogFlippedView
- (BOOL)isFlipped { return YES; }
@end

// The list box (IDC_LIST_KEYS) is rendered by a single-column, headerless,
// view-based NSTableView (LBS_NOINTEGRALHEIGHT means the box is exactly the rc's
// height, which the plain table style reproduces), so the popup is its data
// source and delegate.
@interface NppScintillaKeyDialog () <NSTableViewDataSource, NSTableViewDelegate>
@end

@implementation NppScintillaKeyDialog
{
	NSWindow *_window;
	ScintillaKeyMap *_skm;	// the reference's `this` (not owned)

	NSTextField *_nameStatic;
	NSTextField *_nameField;
	NSButton *_ctrlCheck;
	NSButton *_altCheck;
	NSButton *_shiftCheck;
	NSPopUpButton *_keyCombo;
	NSTableView *_list;
	NSScrollView *_listScroll;
	NSButton *_addBtn;
	NSButton *_applyBtn;
	NSButton *_removeBtn;
	NSButton *_okBtn;
	NSButton *_cancelBtn;
	NSTextField *_warningStatic;
	NSTextField *_conflictStatic;
	NSMutableArray<NSString *> *_listRows;	// the LB rows (the reference's widget text)

	KeyCombo _scratch;	// the reference's `_keyCombo` (see the header)
	NSInteger _result;	// EndDialog's result: 0 = OK, -1 = Cancel
}

- (instancetype)initWithScintillaKeyMap:(ScintillaKeyMap *)scintillaKeyMap
{
	return [self initWithScintillaKeyMap:scintillaKeyMap conflictProbe:nil];
}

- (instancetype)initWithScintillaKeyMap:(ScintillaKeyMap *)scintillaKeyMap
                          conflictProbe:(BOOL (^)(KeyCombo *keyCombo))probe
{
	self = [super init];
	if (!self)
		return nil;
	_skm = scintillaKeyMap;
	_listRows = [NSMutableArray array];
	// Before initDialog: its validateDialog (:1273) runs the probe's first call.
	_conflictProbe = [probe copy];
	[self buildControls];
	[self initDialog];
	return self;
}

- (void)dealloc
{
	[_window setDelegate:nil];
}

// ---- build (shortcut.rc:44-66) -----------------------------------------------

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:45), WS_EX_DLGMODALFRAME (rc:46) —
	// titled, closable, not resizable. Closing the window is the Cancel path.
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Shortcut"];					// CAPTION (rc:47)
	[_window setReleasedWhenClosed:NO];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppScintillaKeyDialogFlippedView *content =
		[[NppScintillaKeyDialogFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// LISTBOX IDC_LIST_KEYS,6,6,90,72 (rc:63) — the row list, on the left.
	_listScroll = [[NSScrollView alloc]
		initWithFrame:NSMakeRect(6 * kDLU, 6 * kDLU, 90 * kDLU, 72 * kDLU)];
	[_listScroll setHasVerticalScroller:YES];		// WS_VSCROLL
	[_listScroll setHasHorizontalScroller:NO];
	[_listScroll setBorderType:NSBezelBorder];
	[_listScroll setAutohidesScrollers:YES];

	_list = [[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 90 * kDLU, 72 * kDLU)];
	[_list setStyle:NSTableViewStylePlain];
	[_list setHeaderView:nil];				// a Win32 list box has no header
	[_list setAllowsMultipleSelection:NO];
	[_list setAllowsEmptySelection:NO];
	[_list setAllowsColumnReordering:NO];
	[_list setAllowsColumnResizing:NO];
	[_list setGridStyleMask:NSTableViewGridNone];
	[_list setRowSizeStyle:NSTableViewRowSizeStyleSmall];
	[_list setDataSource:self];
	[_list setTarget:self];
	[_list setAction:@selector(listSelectionChanged:)];	// LBN_SELCHANGE (:1419-1423)
	NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier:@"keys"];
	[col setTitle:@""];
	[col setWidth:90 * kDLU];
	[_list addTableColumn:col];
	[_listScroll setDocumentView:_list];

	// RTEXT "&Name:" + EDITTEXT IDC_NAME_EDIT (rc:48-49, ES_READONLY). The name of
	// a Scintilla command is the command's own, so the field is read-only.
	_nameStatic = [self labelAt:NSMakeRect(111 * kDLU, 9 * kDLU, 43 * kDLU, 8 * kDLU)
			  title:@"Name:"
			 aligned:NSTextAlignmentRight];
	_nameField = [[NSTextField alloc] initWithFrame:NSMakeRect(158 * kDLU, 8 * kDLU, 118 * kDLU, 12 * kDLU)];
	[_nameField setFont:[NSFont systemFontOfSize:11]];
	[_nameField setEditable:NO];
	[_nameField setBezeled:YES];
	[_nameField setDrawsBackground:YES];
	[_nameField setSelectable:NO];

	// The three checkboxes (rc:50-52) — CTRL above ALT, SHIFT to their right.
	_ctrlCheck = [self checkAt:NSMakeRect(114 * kDLU, 27 * kDLU, 33 * kDLU, 10 * kDLU)
			 title:@"CTRL"];
	_altCheck = [self checkAt:NSMakeRect(114 * kDLU, 48 * kDLU, 28 * kDLU, 10 * kDLU)
			 title:@"ALT"];
	_shiftCheck = [self checkAt:NSMakeRect(159 * kDLU, 39 * kDLU, 35 * kDLU, 10 * kDLU)
			  title:@"SHIFT"];
	for (NSButton *b in @[ _ctrlCheck, _altCheck, _shiftCheck ])
	{
		[b setTarget:self];
		[b setAction:@selector(modifierChanged:)];	// :1328-1345
	}

	// COMBOBOX IDC_KEY_COMBO, CBS_DROPDOWNLIST (rc:53).
	_keyCombo = [[NSPopUpButton alloc]
		initWithFrame:NSMakeRect(212 * kDLU, 37 * kDLU, 64 * kDLU, 22 * kDLU)
		    pullsDown:NO];
	[_keyCombo setTarget:self];
	[_keyCombo setAction:@selector(keySelected:)];	// CBN_SELCHANGE (:1406-1417)

	// The two "+" separators (rc:58-59): CTRL/ALT + SHIFT + key.
	[self addTo:content labelAt:NSMakeRect(147 * kDLU, 39 * kDLU, 8 * kDLU, 8 * kDLU)
		title:@"+" aligned:NSTextAlignmentCenter];
	[self addTo:content labelAt:NSMakeRect(198 * kDLU, 39 * kDLU, 8 * kDLU, 8 * kDLU)
		title:@"+" aligned:NSTextAlignmentCenter];

	// PUSHBUTTON "Appl&y" (rc:54), "OK" and "Cancel" (rc:55-56), "A&dd" and
	// "Remo&ve" (rc:64-65).
	_applyBtn = [self buttonAt:NSMakeRect(197 * kDLU, 66 * kDLU, 50 * kDLU, 14 * kDLU)
			 title:@"Apply"];
	[_applyBtn setTarget:self];
	[_applyBtn setAction:@selector(applyClicked:)];
	_addBtn = [self buttonAt:NSMakeRect(6 * kDLU, 84 * kDLU, 42 * kDLU, 14 * kDLU)
		       title:@"Add"];
	[_addBtn setTarget:self];
	[_addBtn setAction:@selector(addClicked:)];
	_removeBtn = [self buttonAt:NSMakeRect(54 * kDLU, 84 * kDLU, 42 * kDLU, 14 * kDLU)
		        title:@"Remove"];
	[_removeBtn setTarget:self];
	[_removeBtn setAction:@selector(removeClicked:)];
	// DEFPUSHBUTTON is spelled plain PUSHBUTTON here (rc:55), so Enter is not a
	// default button on either platform; Esc is the dialog manager's Cancel.
	_okBtn = [self buttonAt:NSMakeRect(141 * kDLU, 84 * kDLU, 50 * kDLU, 14 * kDLU)
		     title:@"OK"];
	[_okBtn setTarget:self];
	[_okBtn setAction:@selector(okClicked:)];
	_cancelBtn = [self buttonAt:NSMakeRect(197 * kDLU, 84 * kDLU, 50 * kDLU, 14 * kDLU)
		       title:@"Cancel"];
	[_cancelBtn setTarget:self];
	[_cancelBtn setAction:@selector(cancelClicked:)];
	[_cancelBtn setKeyEquivalent:@"\033"];

	// The two bottom labels share one rect (rc:60-61).
	_warningStatic = [self labelAt:NSMakeRect(6 * kDLU, 102 * kDLU, 162 * kDLU, 8 * kDLU)
			   title:@"This will remove shortcut from this command"
		    aligned:NSTextAlignmentCenter];
	_conflictStatic = [self labelAt:NSMakeRect(6 * kDLU, 102 * kDLU, 162 * kDLU, 8 * kDLU)
			     title:@"CONFLICT FOUND!"
		      aligned:NSTextAlignmentCenter];
	[_conflictStatic setHidden:YES];

	for (NSView *v in @[ _listScroll, _nameStatic, _nameField, _ctrlCheck, _altCheck,
	                     _shiftCheck, _keyCombo, _applyBtn, _addBtn, _removeBtn,
	                     _okBtn, _cancelBtn, _warningStatic, _conflictStatic ])
		[content addSubview:v];
}

// ---- WM_INITDIALOG (shortcut.cpp:1239-1282) ----------------------------------

- (void)initDialog
{
	// :1246 — SetDlgItemText(IDC_NAME_EDIT, _name). The plain name, not the menu
	// name: a Scintilla command has no menu entry of its own to show.
	[_nameField setStringValue:NSStringFromA(_skm->getName())];

	// :1247 — `_keyCombo = _keyCombos[0]`: the scratch starts as the row the list
	// selects (WM_INITDIALOG selects row 0 below).
	_scratch = _skm->getKeyComboByIndex(0);

	// :1248-1268 — the key list. The global oemVkUsedIDs maps a row to the virtual
	// key it stands for (the reference's own vector, shared with the CBN_SELCHANGE
	// handler and with the Shortcut popup).
	oemVkUsedIDs.clear();	// the logic below requires that it starts fresh every time (reference comment)
	for (size_t i = 0; i < nbKeys; ++i)
	{
		const char* nameStr = getKeyNameAtIndex(i);

		// only add a key to the IDC_KEY_COMBO list if the string is not empty (reference comment)
		if (nameStr[0])
		{
			// CB_ADDSTRING adds whatever is not already in the list; the row goes
			// into the popup's menu directly so a repeated title cannot slide the
			// rows out from under oemVkUsedIDs (NppShortcutDialog's note).
			[[_keyCombo menu] addItemWithTitle:NSStringFromA(nameStr) action:NULL keyEquivalent:@""];
			oemVkUsedIDs.push_back(namedKeyArray[i].id);
		}
	}

	// :1270-1274 — the combination list, then LB_SETCURSEL 0.
	for (size_t i = 0; i < _skm->getSize(); ++i)
		[_listRows addObject:NSStringFromA(_skm->toString(i))];
	[_list reloadData];
	[self selectListRow:0];

	[self showCurrentSettings];	// :1276
	[self validateDialog];		// :1273

	// :1279 — Hide this warning on startup (reference comment).
	[_warningStatic setHidden:YES];

	// :1281-1282 — changeDlgLang("ShortcutMapperSubDialg") is Tier-4 (Phase 61);
	// goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE) is [NSWindow center].
	[_window center];
}

- (NSInteger)runModal
{
	// ScintillaKeyMap::doDialog — myCreateDialogBoxIndirectParam(..., false) is
	// modal, and its result is EndDialog's: 0 (OK) or -1 (Cancel).
	_result = -1;
	// Phase 79 — the dialog's Tab order (Win32's IsDialogMessage over the .rc tab
	// stops). Must run before -runModalForWindow:, which is what shows the window.
	NppInstallDialogKeyLoop(_window);
	const NSInteger code = [NSApp runModalForWindow:_window];
	[_window orderOut:nil];
	// Note: no cleanup message here. Unlike the Shortcut popup's IDOK/IDCANCEL
	// (shortcut.cpp:670/675), this dialog's OK and Cancel send no
	// updateConflictState(true) (:1347-1356), so a detached probe session stays
	// open until a Shortcut popup ends it.
	return code;
}

// ---- seams ------------------------------------------------------------------

- (NSTextField *)nameField { return _nameField; }
- (NSButton *)ctrlCheck { return _ctrlCheck; }
- (NSButton *)altCheck { return _altCheck; }
- (NSButton *)shiftCheck { return _shiftCheck; }
- (NSPopUpButton *)keyCombo { return _keyCombo; }
- (NSTableView *)listKeys { return _list; }
- (NSButton *)addButton { return _addBtn; }
- (NSButton *)applyButton { return _applyBtn; }
- (NSButton *)removeButton { return _removeBtn; }
- (NSButton *)okButton { return _okBtn; }
- (NSButton *)cancelButton { return _cancelBtn; }
- (NSTextField *)warningStatic { return _warningStatic; }
- (NSTextField *)conflictStatic { return _conflictStatic; }
- (NSString *)windowTitle { return [_window title]; }

// The dialog box, built by -init and left closed. Phase 79's dump reads its tab
// order without opening it (see NppChromeAccessibility.h).
- (NSWindow *)window { return _window; }

- (KeyCombo)scratchKeyCombo { return _scratch; }

- (void)setScratchKeyCombo:(KeyCombo)keyCombo
{
	_scratch = keyCombo;
}

- (NSInteger)listRowCount { return (NSInteger)_listRows.count; }

- (NSString *)listRowText:(NSInteger)row
{
	if (row < 0 || (NSUInteger)row >= _listRows.count)
		return @"";
	return _listRows[(NSUInteger)row];
}

- (NSInteger)selectedListRow
{
	// LB_GETCURSEL, LB_ERR included.
	if ([[_list selectedRowIndexes] count] == 0)
		return -1;
	return (NSInteger)[[_list selectedRowIndexes] firstIndex];
}

- (void)selectListRow:(NSInteger)row
{
	if (row < 0 || (NSUInteger)row >= _listRows.count)
		return;
	[_list selectRowIndexes:[NSIndexSet indexSetWithIndex:(NSUInteger)row]
	     byExtendingSelection:NO];
}

- (NSInteger)lastDialogResult { return _result; }

// ---- the reference's four helpers --------------------------------------------

// showCurrentSettings (shortcut.cpp:1212-1226) — the checkboxes and the key list
// follow the scratch. The row to select is the namedKeyArray index, which is
// what the reference sends (see the header note on why the two index spaces
// agree for every key the dropdown can hold).
- (void)showCurrentSettings
{
	[_ctrlCheck setState:_scratch._isCtrl ? NSControlStateValueOn : NSControlStateValueOff];
	[_altCheck setState:_scratch._isAlt ? NSControlStateValueOn : NSControlStateValueOff];
	[_shiftCheck setState:_scratch._isShift ? NSControlStateValueOn : NSControlStateValueOff];
	for (size_t i = 0 ; i < nbKeys ; ++i)
	{
		if (_scratch._key == namedKeyArray[i].id)
		{
			[_keyCombo selectItemAtIndex:(NSInteger)i];
			break;
		}
	}
}

// updateListItem (shortcut.cpp:1228-1233) — LB_INSERTSTRING at the row followed
// by LB_DELETESTRING at the row below it: the reference's way of replacing one
// row's text without moving the cursor.
- (void)updateListItem:(NSInteger)index
{
	[_listRows insertObject:NSStringFromA(_skm->toString((size_t)index))
	                atIndex:(NSUInteger)index];
	if ((NSUInteger)index + 1 < _listRows.count)
		[_listRows removeObjectAtIndex:(NSUInteger)index + 1];
	[_list reloadData];
}

// applyToCurrentIndex (shortcut.cpp:1175-1183) — write the scratch into the
// selected row.
- (void)applyToCurrentIndex
{
	const NSInteger index = [self selectedListRow];	// LB_GETCURSEL
	if (index < 0)									// LB_ERR
		return;
	_skm->setKeyComboByIndex((int)index, _scratch);
	[self updateListItem:index];
	[self selectListRow:index];
}

// validateDialog (shortcut.cpp:1184-1210) — verbatim.
- (void)validateDialog
{
	// bool valid = isValid(); — the base's validity of the *scratch* (the
	// reference's `_keyCombo` is the scratch here).
	const Shortcut probe("", _scratch._isCtrl, _scratch._isAlt, _scratch._isShift, _scratch._key);
	const bool valid = probe.isValid();
	const bool isDisabling = _scratch._key == 0;	//true if this keycombo were to disable the shortcut

	// bool isDisabled = !isEnabled(); — isEnabled() is ScintillaKeyMap's, which
	// looks at the scratch first and at the rows only when the scratch has no
	// key (shortcut.h:238-247). The port's model keeps its own `_keyCombo` clear,
	// so the scratch test has to be spelled out to stay the reference's.
	const bool isDisabled = !((_scratch._key != 0) || _skm->isEnabled());

	bool isDuplicate = false; //true if already in the list
	const size_t size = _skm->getSize();
	for (size_t i = 0; i < size; ++i)
	{
		const KeyCombo cur = _skm->getKeyComboByIndex(i);
		if (_scratch._key   == cur._key   && _scratch._isCtrl  == cur._isCtrl &&
			_scratch._isAlt == cur._isAlt && _scratch._isShift == cur._isShift)
		{
			isDuplicate = true;
			break;
		}
	}

	[_addBtn setEnabled:(valid && !isDisabling && !isDuplicate) ? YES : NO];
	[_applyBtn setEnabled:(valid && (!isDisabling || _skm->getSize() == 1) && !isDuplicate) ? YES : NO];
	[_removeBtn setEnabled:(_skm->getSize() > 1) ? YES : NO];
	[_warningStatic setHidden:isDisabled ? NO : YES];

	[self updateConflictState];
}

// updateConflictState (shortcut.cpp:518-533, inherited) — the probe carries the
// scratch, which is what the reference's `&_keyCombo` points at.
- (void)updateConflictState
{
	BOOL isConflict = NO;
	KeyCombo kc = _scratch;
	if (_conflictProbe)
		isConflict = _conflictProbe(&kc) ? YES : NO;
	else
		isConflict = NppDetachedConflictProbe(&kc);
	[_conflictStatic setHidden:isConflict ? NO : YES];
}

- (void)endDialog:(NSInteger)result
{
	_result = result;
	[NSApp stopModalWithCode:result];
}

// ---- WM_COMMAND (shortcut.cpp:1326-1425) -------------------------------------

// IDC_CTRL_CHECK / IDC_ALT_CHECK / IDC_SHIFT_CHECK (:1328-1345). All three do the
// same thing here, unlike the Shortcut popup's asymmetry: no OK enablement to
// refresh, just validateDialog.
- (void)modifierChanged:(id)sender
{
	if (sender == _ctrlCheck)
		_scratch._isCtrl = ([_ctrlCheck state] == NSControlStateValueOn);
	else if (sender == _altCheck)
		_scratch._isAlt = ([_altCheck state] == NSControlStateValueOn);
	else if (sender == _shiftCheck)
		_scratch._isShift = ([_shiftCheck state] == NSControlStateValueOn);
	[self validateDialog];
}

// CBN_SELCHANGE on IDC_KEY_COMBO (:1406-1417).
- (void)keySelected:(id)sender
{
	const NSInteger iSel = [_keyCombo indexOfSelectedItem];	// CB_GETCURSEL
	if (iSel < 0 || (size_t)iSel >= oemVkUsedIDs.size())
		return;
	_scratch._key = oemVkUsedIDs[(size_t)iSel];
	// ShowWindow(IDC_WARNING_STATIC, isEnabled() ? SW_HIDE : SW_SHOW) — the same
	// scratch-or-rows read of isEnabled() as in validateDialog.
	[_warningStatic setHidden:((_scratch._key != 0) || _skm->isEnabled()) ? YES : NO];
	[self validateDialog];
}

// LBN_SELCHANGE on IDC_LIST_KEYS (:1419-1423; LBN_SELCHANGE == CBN_SELCHANGE, so
// the reference tells the two apart by control id — the port has one action per
// control).
- (void)listSelectionChanged:(id)sender
{
	[self showCurrentSettings];
	[self validateDialog];
}

// IDC_BUTTON_ADD (:1360-1376).
- (void)addClicked:(id)sender
{
	const size_t oldsize = _skm->getSize();
	const int res = _skm->addKeyCombo(_scratch);
	if (res > -1)
	{
		if ((size_t)res == oldsize)
		{
			// LB_INSERTSTRING -1: the row is new, append it.
			[_listRows addObject:NSStringFromA(_skm->toString((size_t)res))];
			[_list reloadData];
		}
		else
		{	//update current string, can happen if it was disabled (reference comment)
			[self updateListItem:(NSInteger)res];
		}
		[self selectListRow:(NSInteger)res];
	}
	[self showCurrentSettings];
	[self validateDialog];
}

// IDC_BUTTON_RMVE (:1378-1391).
- (void)removeClicked:(id)sender
{
	if (_skm->getSize() == 1)	//cannot delete last shortcut (reference comment)
		return;

	NSInteger i = [self selectedListRow];	// LB_GETCURSEL
	// PORT NOTE: a Win32 list box keeps LB_SETCURSEL's row, so the reference can
	// read a valid index here; AppKit can hand LB_ERR (-1) after a click in the
	// empty area below the rows, which the reference would pass to
	// removeKeyComboByIndex as SIZE_MAX. The port keeps the cursor non-empty
	// (allowsEmptySelection) and treats "no selection" as "nothing to do".
	if (i < 0 || (size_t)i >= _skm->getSize())
		return;

	_skm->removeKeyComboByIndex((size_t)i);
	[_listRows removeObjectAtIndex:(NSUInteger)i];	// LB_DELETESTRING
	[_list reloadData];
	if ((size_t)i == _skm->getSize())
		i = (NSInteger)_skm->getSize() - 1;
	[self selectListRow:i];
	[self showCurrentSettings];
	[self validateDialog];
}

// IDC_BUTTON_APPLY (:1393-1397).
- (void)applyClicked:(id)sender
{
	[self applyToCurrentIndex];
	[self validateDialog];
}

// IDOK (:1347-1351) — the scratch is cleaned up, then EndDialog 0. The row list is
// what the caller reads back, and it is already up to date.
- (void)okClicked:(id)sender
{
	//Cleanup (reference comment)
	_scratch._key = 0;
	_scratch._isCtrl = _scratch._isAlt = _scratch._isShift = false;
	[self endDialog:0];
}

// IDCANCEL (:1353-1356) — EndDialog -1, scratch left as it stands.
- (void)cancelClicked:(id)sender
{
	[self endDialog:-1];
}

// ---- NSTableView data source (the LB rows) -----------------------------------

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView
{
	return (NSInteger)_listRows.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row
{
	NSTextField *cell = [tableView makeViewWithIdentifier:@"keycell" owner:self];
	if (!cell)
	{
		cell = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, tableView.frame.size.width, 17)];
		[cell setIdentifier:@"keycell"];
		[cell setBezeled:NO];
		[cell setDrawsBackground:NO];
		[cell setEditable:NO];
		[cell setSelectable:NO];
		[cell setFont:[NSFont systemFontOfSize:11]];
		[cell setLineBreakMode:NSLineBreakByTruncatingTail];
	}
	if (row >= 0 && (NSUInteger)row < _listRows.count)
		[cell setStringValue:_listRows[(NSUInteger)row]];
	return cell;
}

// ---- control factories (the NppGoToLineDialog idiom) -------------------------

- (NSTextField *)labelAt:(NSRect)frame title:(NSString *)title aligned:(NSTextAlignment)alignment
{
	NSTextField *lbl = [[NSTextField alloc] initWithFrame:frame];
	[lbl setBezeled:NO];
	[lbl setDrawsBackground:NO];
	[lbl setEditable:NO];
	[lbl setSelectable:NO];
	// rc FONT 8 "MS Shell Dlg" → the port's 11pt convention.
	[lbl setFont:[NSFont systemFontOfSize:11]];
	[lbl setAlignment:alignment];
	[lbl setStringValue:title];
	return lbl;
}

- (void)addTo:(NSView *)parent labelAt:(NSRect)frame title:(NSString *)title aligned:(NSTextAlignment)alignment
{
	[parent addSubview:[self labelAt:frame title:title aligned:alignment]];
}

- (NSButton *)checkAt:(NSRect)frame title:(NSString *)title
{
	NSButton *chk = [[NSButton alloc] initWithFrame:frame];
	[chk setButtonType:NSButtonTypeSwitch];
	[chk setTitle:title];
	[chk setFont:[NSFont systemFontOfSize:11]];
	// grow to the title, keep the rc origin and the rc height (NppFindDialog)
	[chk sizeToFit];
	NSRect f = [chk frame];
	f.origin = frame.origin;
	f.size.height = frame.size.height;
	[chk setFrame:f];
	return chk;
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setFont:[NSFont systemFontOfSize:11]];
	return btn;
}

@end
