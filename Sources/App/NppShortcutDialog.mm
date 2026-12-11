// NppShortcutDialog.mm — see NppShortcutDialog.h.
// Layout numbers are IDD_SHORTCUT_DLG's dialog units × 1.5 (shortcut.rc:25-42);
// the WM_COMMAND/WM_INITDIALOG line references are shortcut.cpp:534-700.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#import "NppShortcutDialog.h"

#import "NppChromeAccessibility.h"

#include <string>
#include <vector>

#include "NppCommon.h"		// string2wstring / wstring2string
#include "NppShortcutMapper.h"	// the detached-session conflict probe (NppBigSwitch.cpp:1956-1974)

namespace
{
	// Notepad_plus::_pShortcutMapper (NppBigSwitch.cpp:1956-1974) — the private
	// mapper a "Shortcut" popup whose parent is Notepad++ itself (the Macro
	// dialog, Save Current Recorded Macro, …) probes against. The reference
	// creates it on the first probe of a modal session and deletes it on the
	// session's cleanup message; it is never a window here, only a table holder.
	NppShortcutMapper *gDetachedShortcutMapper = nullptr;
}

// NppBigSwitch.cpp:1956-1974 — the detached-session probe, spelled out (see the
// header). "Begin new session": the mapper is created on the first probe.
BOOL NppDetachedConflictProbe(KeyCombo *keyCombo)
{
	if (!gDetachedShortcutMapper)
		gDetachedShortcutMapper = new NppShortcutMapper();
	// The mapper is asked the "list every clash" question in probe mode (a null
	// out-parameter), and (size_t)-1 matches no row, so no row is skipped as
	// "oneself".
	return gDetachedShortcutMapper->findKeyConflicts(nullptr, *keyCombo, (size_t)-1)
		? YES : NO;
}

// "Clean up current session" (NppBigSwitch.cpp:1958-1962).
void NppEndDetachedConflictProbeSession(void)
{
	delete gDetachedShortcutMapper;
	gDetachedShortcutMapper = nullptr;
}

namespace
{
	// IDD_SHORTCUT_DLG DIALOGEX 0, 0, 180, 97 — client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 180 * kDLU;
	constexpr CGFloat kDlgH = 97 * kDLU;

	NSString *NSStringFromA(const std::string &s)
	{
		return [NSString stringWithUTF8String:s.c_str()];
	}

	std::string AFromNSString(NSString *s)
	{
		if (!s)
			return std::string();
		const char *u8 = [s UTF8String];
		return u8 ? u8 : "";
	}
}

// A flipped container so the rc template's top-down y coordinates map 1:1 (the
// NppGoToLineDialog convention).
@interface NppShortcutDialogFlippedView : NSView
@end
@implementation NppShortcutDialogFlippedView
- (BOOL)isFlipped { return YES; }
@end

@implementation NppShortcutDialog
{
	NSWindow *_window;
	Shortcut *_sc;	// the reference's `this` (not owned)

	NSTextField *_nameStatic;
	NSTextField *_nameField;
	NSButton *_ctrlCheck;
	NSButton *_altCheck;
	NSButton *_shiftCheck;
	NSPopUpButton *_keyCombo;
	NSButton *_okBtn;
	NSButton *_cancelBtn;
	NSTextField *_warningStatic;
	NSTextField *_conflictStatic;

	NSInteger _result;	// EndDialog's result: 0 = OK, -1 = Cancel
}

- (instancetype)initWithShortcut:(Shortcut *)shortcut
{
	return [self initWithShortcut:shortcut conflictProbe:nil];
}

- (instancetype)initWithShortcut:(Shortcut *)shortcut
                   conflictProbe:(BOOL (^)(KeyCombo *keyCombo))probe
{
	self = [super init];
	if (!self)
		return nil;
	_sc = shortcut;
	// Before initDialog: its updateConflictState (:582) is the probe's first call.
	_conflictProbe = [probe copy];
	[self buildControls];
	[self initDialog];
	return self;
}

- (void)dealloc
{
	[_window setDelegate:nil];
}

// ---- build (shortcut.rc:25-42) -----------------------------------------------

- (void)buildControls
{
	// WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:26) — titled, closable, not
	// resizable. A modal dialog box has no close box result on Windows (the
	// box is destroyed by EndDialog only); closing the window is the Cancel
	// path, which is what the reference's IDCANCEL does.
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Shortcut"];					// CAPTION (rc:29)
	[_window setReleasedWhenClosed:NO];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppShortcutDialogFlippedView *content =
		[[NppShortcutDialogFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// RTEXT "&Name:" + EDITTEXT IDC_NAME_EDIT (rc:31-32).
	_nameStatic = [self labelAt:NSMakeRect(10 * kDLU, 9 * kDLU, 43 * kDLU, 8 * kDLU)
			  title:@"Name:"
			 aligned:NSTextAlignmentRight];
	_nameField = [[NSTextField alloc] initWithFrame:NSMakeRect(56 * kDLU, 8 * kDLU, 118 * kDLU, 14 * kDLU)];
	[_nameField setFont:[NSFont systemFontOfSize:11]];
	[_nameField setTarget:self];
	[_nameField setAction:@selector(nameChanged:)];	// EN_CHANGE (:676-682)
	[_nameField setContinuous:YES];

	// The three checkboxes (rc:33-35). "&CTRL" / "&ALT" / "&SHIFT". The rc widths
	// are a Win32 checkbox's (a 13px box, then the text); an NSButton's indicator
	// plus its gap is wider, so the frames grow to fit their titles at the rc
	// origins — the port's checkbox convention (NppFindDialog's checkAt:), and the
	// two "+" separators below are placed in the gaps that leaves.
	_ctrlCheck = [self checkAt:NSMakeRect(12 * kDLU, 27 * kDLU, 33 * kDLU, 10 * kDLU)
			 title:@"CTRL"];
	_altCheck = [self checkAt:NSMakeRect(12 * kDLU, 48 * kDLU, 28 * kDLU, 10 * kDLU)
			title:@"ALT"];
	_shiftCheck = [self checkAt:NSMakeRect(57 * kDLU, 39 * kDLU, 35 * kDLU, 10 * kDLU)
			  title:@"SHIFT"];
	for (NSButton *b in @[ _ctrlCheck, _altCheck, _shiftCheck ])
	{
		[b setTarget:self];
		[b setAction:@selector(modifierChanged:)];	// :639-660
	}

	// COMBOBOX IDC_KEY_COMBO, CBS_DROPDOWNLIST (rc:36) — the key list.
	_keyCombo = [[NSPopUpButton alloc]
		initWithFrame:NSMakeRect(110 * kDLU, 37 * kDLU, 64 * kDLU, 22 * kDLU)
		    pullsDown:NO];
	[_keyCombo setTarget:self];
	[_keyCombo setAction:@selector(keySelected:)];	// CBN_SELCHANGE (:684-693)

	// The two "+" separators between the checkboxes and the combo (rc:39-40). The
	// rc puts each one in the middle of the gap it sits in (CTRL|SHIFT and
	// SHIFT|combo); with the grown frames the same rule lands them at the same
	// place on a Windows-sized control and keeps them clear of the titles here.
	const CGFloat plusW = 8 * kDLU;
	const CGFloat plus1X = (NSMaxX(_ctrlCheck.frame) + NSMinX(_shiftCheck.frame)) / 2 - plusW / 2;
	const CGFloat plus2X = (NSMaxX(_shiftCheck.frame) + NSMinX(_keyCombo.frame)) / 2 - plusW / 2;
	[self addTo:content labelAt:NSMakeRect(plus1X, 39 * kDLU, plusW, 8 * kDLU)
		      title:@"+"
		 aligned:NSTextAlignmentCenter];
	[self addTo:content labelAt:NSMakeRect(plus2X, 39 * kDLU, plusW, 8 * kDLU)
		      title:@"+"
		 aligned:NSTextAlignmentCenter];

	// PUSHBUTTON OK / Cancel (rc:37-38). OK is the DEFPUSHBUTTON-equivalent
	// (Enter) and Cancel the Esc path.
	_okBtn = [self buttonAt:NSMakeRect(39 * kDLU, 66 * kDLU, 50 * kDLU, 14 * kDLU)
		      title:@"OK"];
	[_okBtn setTarget:self];
	[_okBtn setAction:@selector(okClicked:)];
	[_okBtn setKeyEquivalent:@"\r"];
	_cancelBtn = [self buttonAt:NSMakeRect(95 * kDLU, 66 * kDLU, 50 * kDLU, 14 * kDLU)
			 title:@"Cancel"];
	[_cancelBtn setTarget:self];
	[_cancelBtn setAction:@selector(cancelClicked:)];
	[_cancelBtn setKeyEquivalent:@"\033"];

	// The two bottom labels share one rect (rc:41-42): the warning shows when
	// the key is None, the conflict label when the key is taken (Phase 45).
	_warningStatic = [self labelAt:NSMakeRect(6 * kDLU, 84 * kDLU, 170 * kDLU, 8 * kDLU)
			   title:@"This will disable the accelerator"
		    aligned:NSTextAlignmentCenter];
	_conflictStatic = [self labelAt:NSMakeRect(6 * kDLU, 84 * kDLU, 170 * kDLU, 8 * kDLU)
			     title:@"CONFLICT FOUND!"
		      aligned:NSTextAlignmentCenter];
	[_conflictStatic setHidden:YES];

	for (NSView *v in @[ _nameStatic, _nameField, _ctrlCheck, _altCheck, _shiftCheck,
	                     _keyCombo, _okBtn, _cancelBtn, _warningStatic, _conflictStatic ])
		[content addSubview:v];
}

// ---- WM_INITDIALOG (shortcut.cpp:538-591) ------------------------------------

- (void)initDialog
{
	// :544 — the menu name (with ampersands) for macros, the plain name for
	// built-in commands.
	const std::string displayed = _sc->canModifyName() ? _sc->getMenuName() : _sc->getName();
	[_nameField setStringValue:NSStringFromA(displayed)];

	// :545-546 — EM_SETREADONLY for a name the user may not change.
	if (!_sc->canModifyName())
	{
		[_nameField setEditable:NO];
		[_nameField setBezeled:YES];
		[_nameField setDrawsBackground:YES];
	}

	// :549-551 — the three modifier checkboxes.
	[_ctrlCheck setState:_sc->getKeyCombo()._isCtrl ? NSControlStateValueOn : NSControlStateValueOff];
	[_altCheck setState:_sc->getKeyCombo()._isAlt ? NSControlStateValueOn : NSControlStateValueOff];
	[_shiftCheck setState:_sc->getKeyCombo()._isShift ? NSControlStateValueOn : NSControlStateValueOff];

	// :552 — EnableWindow(IDOK, isValid() && (textlen > 0 || !_canModifyName)).
	[_okBtn setEnabled:[self okShouldBeEnabled]];

	// :554-577 — build the key list. The global oemVkUsedIDs maps a row to the
	// virtual key it stands for (the reference's own vector, shared with the
	// CBN_SELCHANGE handler below).
	oemVkUsedIDs.clear();	// the logic below requires that it starts fresh every time (reference comment)
	int iFound = -1;
	for (size_t i = 0; i < nbKeys; ++i)
	{
		const char* nameStr = getKeyNameAtIndex(i);

		// only add a key to the IDC_KEY_COMBO list if the string is not empty (reference comment)
		if (nameStr[0])
		{
			// CB_ADDSTRING adds the string whatever is already in the list.
			// -[NSPopUpButton addItemWithTitle:] collapses a title it already has,
			// which would slide the rows out from under oemVkUsedIDs (the two
			// numeric-keypad glyphs that share a character on some layouts are the
			// reachable case), so the row goes into the popup's menu directly.
			[[_keyCombo menu] addItemWithTitle:NSStringFromA(nameStr) action:NULL keyEquivalent:@""];
			oemVkUsedIDs.push_back(namedKeyArray[i].id);
		}

		if (_sc->getKeyCombo()._key == namedKeyArray[i].id)
			iFound = static_cast<int>(oemVkUsedIDs.size()) - 1;
	}

	if (iFound != -1)
		[_keyCombo selectItemAtIndex:iFound];
	else
		[_keyCombo selectItemAtIndex:0];

	// :580 — Hide this warning on startup (reference comment). Even though a
	// None key means isEnabled() is false, the label stays hidden until the
	// user touches the combo.
	[_warningStatic setHidden:YES];

	// :582 — updateConflictState(): the probe runs on the dialog's very first
	// paint, so a row that already clashes with another one shows the label
	// before the user touches anything (and, for a detached popup, it is what
	// opens the probe session, NppBigSwitch.cpp:1964).
	[self updateConflictState];

	// :583-585 — changeDlgLang("ShortcutMapperSubDialg"): Tier-4 (Phase 61).

	// :586 — goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE).
	[_window center];
}

- (NSInteger)runModal
{
	// Shortcut::doDialog — myCreateDialogBoxIndirectParam(..., false) is modal,
	// and its result is EndDialog's: 0 (OK) or -1 (Cancel).
	_result = -1;
	// Phase 79 — the dialog's Tab order (Win32's IsDialogMessage over the .rc tab
	// stops). Installed before the explicit focus so that focus stays the
	// reference's choice: the loop only fills in initialFirstResponder when nothing
	// else has claimed it.
	NppInstallDialogKeyLoop(_window);
	[_window makeFirstResponder:_nameField];	// the dialog box's initial focus
	const NSInteger code = [NSApp runModalForWindow:_window];
	[_window orderOut:nil];
	// IDOK/IDCANCEL both end with updateConflictState(true) (shortcut.cpp:670/675)
	// — the probe session's cleanup, whichever way the modal loop was left.
	[self endConflictProbeSession];
	return code;
}

// ---- seams ------------------------------------------------------------------

- (NSTextField *)nameField { return _nameField; }
- (NSButton *)ctrlCheck { return _ctrlCheck; }
- (NSButton *)altCheck { return _altCheck; }
- (NSButton *)shiftCheck { return _shiftCheck; }
- (NSPopUpButton *)keyCombo { return _keyCombo; }
- (NSButton *)okButton { return _okBtn; }
- (NSButton *)cancelButton { return _cancelBtn; }
- (NSTextField *)warningStatic { return _warningStatic; }
- (NSTextField *)conflictStatic { return _conflictStatic; }
- (NSString *)windowTitle { return [_window title]; }

// The dialog box, built by -init and left closed. Phase 79's dump reads its tab
// order without opening it (see NppChromeAccessibility.h).
- (NSWindow *)window { return _window; }

- (const std::vector<UCHAR> &)usedKeyVkIds { return oemVkUsedIDs; }

- (NSInteger)lastDialogResult { return _result; }

// EnableWindow(GetDlgItem(IDOK), isValid() && (textlen > 0 || !_canModifyName))
// — the reference's exact expression (shortcut.cpp:552/641/647/657/688).
- (BOOL)okShouldBeEnabled
{
	const NSInteger textlen = [_nameField stringValue].length;	// WM_GETTEXTLENGTH
	return _sc->isValid() && (textlen > 0 || !_sc->canModifyName()) ? YES : NO;
}

// ---- WM_COMMAND (shortcut.cpp:636-700) ---------------------------------------

// IDC_CTRL_CHECK / IDC_ALT_CHECK / IDC_SHIFT_CHECK (:639-660). The reference
// refreshes the OK enablement for CTRL and ALT but *not* for SHIFT — kept
// verbatim, it is observable (picking "Enter" then ticking SHIFT leaves OK
// disabled until another control changes).
- (void)modifierChanged:(id)sender
{
	if (sender == _ctrlCheck)
	{
		KeyCombo kc = _sc->getKeyCombo();
		kc._isCtrl = ([_ctrlCheck state] == NSControlStateValueOn);
		_sc->setKeyCombo(kc);
		[_okBtn setEnabled:[self okShouldBeEnabled]];
		[self updateConflictState];
	}
	else if (sender == _altCheck)
	{
		KeyCombo kc = _sc->getKeyCombo();
		kc._isAlt = ([_altCheck state] == NSControlStateValueOn);
		_sc->setKeyCombo(kc);
		[_okBtn setEnabled:[self okShouldBeEnabled]];
		[self updateConflictState];
	}
	else if (sender == _shiftCheck)
	{
		KeyCombo kc = _sc->getKeyCombo();
		kc._isShift = ([_shiftCheck state] == NSControlStateValueOn);
		_sc->setKeyCombo(kc);
		[self updateConflictState];	// no OK refresh — the reference's asymmetry
	}
}

// CBN_SELCHANGE on IDC_KEY_COMBO (:684-693).
- (void)keySelected:(id)sender
{
	const NSInteger iSel = [_keyCombo indexOfSelectedItem];
	if (iSel < 0 || static_cast<size_t>(iSel) >= oemVkUsedIDs.size())
		return;

	KeyCombo kc = _sc->getKeyCombo();
	kc._key = oemVkUsedIDs[static_cast<size_t>(iSel)];
	_sc->setKeyCombo(kc);

	[_okBtn setEnabled:[self okShouldBeEnabled]];
	// ShowWindow(IDC_WARNING_STATIC, isEnabled() ? SW_HIDE : SW_SHOW)
	[_warningStatic setHidden:_sc->isEnabled() ? YES : NO];
	[self updateConflictState];
}

// EN_CHANGE on IDC_NAME_EDIT (:676-682).
- (void)nameChanged:(id)sender
{
	[_okBtn setEnabled:[self okShouldBeEnabled]];
}

// IDOK (:662-677).
- (void)okClicked:(id)sender
{
	// The modifiers are meaningless without a key, and the reference clears
	// them rather than leaving a half-assigned combo on the model.
	if (!_sc->isEnabled())
	{
		KeyCombo kc = _sc->getKeyCombo();
		kc._isCtrl = kc._isAlt = kc._isShift = false;
		_sc->setKeyCombo(kc);
	}

	// The name is only read back for a name the user may change (a built-in
	// command keeps its own label).
	if (_sc->canModifyName())
	{
		const std::string name = AFromNSString([_nameField stringValue]);
		_sc->setName(name.c_str());
	}

	[self endDialog:0];
	[self updateConflictState];
}

// IDCANCEL (:679-683). Note the reference does *not* roll the key combo back:
// the checkbox/combo handlers mutated the model live, and Cancel only discards
// the name. Kept verbatim (invisible for macros, whose MacroShortcut is a local
// the caller drops, but it is the reference's behaviour).
- (void)cancelClicked:(id)sender
{
	[self endDialog:-1];
	[self updateConflictState];
}

// updateConflictState (shortcut.cpp:516-533) — the NPPM_INTERNAL_FINDKEYCONFLICTS
// probe into the conflict tables, then ShowWindow(IDC_CONFLICT_STATIC).
- (void)updateConflictState
{
	// bool isConflict = false; SendMessage(_hParent, NPPM_INTERNAL_FINDKEYCONFLICTS,
	//                                      (WPARAM)&_keyCombo, (LPARAM)&isConflict);
	BOOL isConflict = NO;
	KeyCombo kc = _sc->getKeyCombo();
	if (_conflictProbe)
	{
		isConflict = _conflictProbe(&kc) ? YES : NO;
	}
	else
	{
		// Notepad++ is the parent (Notepad_plus.cpp:5967, RunDlg.cpp:429): the
		// private mapper answers, and it is the probe itself that opens the
		// session.
		isConflict = NppDetachedConflictProbe(&kc);
	}
	[_conflictStatic setHidden:isConflict ? NO : YES];
}

// updateConflictState(true) (:670/:675) — the cleanup message of a finished
// modal session.
- (void)endConflictProbeSession
{
	if (_conflictProbeCleanup)
	{
		_conflictProbeCleanup();
		return;
	}
	NppEndDetachedConflictProbeSession();
}

- (void)endDialog:(NSInteger)result
{
	_result = result;
	[NSApp stopModalWithCode:result];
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
