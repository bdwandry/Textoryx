// NppRunDialog.mm — see NppRunDialog.h.
// Layout numbers are IDD_RUN_DLG's dialog units × 1.5 (RunDlg.rc:27-40); the
// line references are RunDlg.cpp/.h unless stated otherwise.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#import "NppRunDialog.h"
#import "NppChromeAccessibility.h"
#import "NppOwnedDialog.h"	// NppOwnDialogToMainWindow — the owned-dialog z-order

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

#import "NppCommandDispatcher.h"

#include <cstring>
#include <string>
#include <vector>

#include "NppRunCommand.h"	// the reference's Command class, and its MAX_PATH buffers

namespace
{
	// IDD_RUN_DLG DIALOGEX 0, 0, 402, 80 — the client size in DLUs; ×1.5 points.
	constexpr CGFloat kDLU = 1.5;
	constexpr CGFloat kDlgW = 402 * kDLU;
	constexpr CGFloat kDlgH = 80 * kDLU;

	// GetDlgItemText(..., cmd, MAX_PATH) (:267/:397/:425) — the 260-wide buffer
	// answer, i.e. 259 characters.
	constexpr NSUInteger kMaxCommandLength = 259;

	// RunDlg.cpp:272-304 — the eleven names the popup appends, in rc order
	// (RunDlg.rc:46-56). insertVariable appends the *name*, not its value:
	// "cmdNew += L"$(" + variable + L")"" (:310).
	const struct { const char *name; const char *description; } kVariables[] = {
		{ "FULL_CURRENT_PATH", "Full path to active file" },
		{ "CURRENT_DIRECTORY", "Active file's directory" },
		{ "FILE_NAME",         "Active file's name" },
		{ "NAME_PART",         "File name without extension" },
		{ "EXT_PART",          "File extension (with .)" },
		{ "CURRENT_WORD",      "Selected word or word under caret" },
		// The two rows that name a program name the program they describe: the
		// reference's is its exe, this one is this app. The macro NAMES stay
		// NPP_*, because they are the names a user's saved Run commands use.
		{ "NPP_DIRECTORY",     "Textoryx directory" },
		{ "NPP_FULL_FILE_PATH","Full path of Textoryx" },
		{ "CURRENT_LINE",      "Line number of caret" },
		{ "CURRENT_COLUMN",    "Column number of caret" },
		{ "CURRENT_LINESTR",   "Current line text" },
	};
	constexpr NSInteger kVariableCount = sizeof(kVariables) / sizeof(kVariables[0]);

}

// A flipped container so the rc template's top-down y coordinates map 1:1 (the
// NppGoToLineDialog convention).
@interface NppRunDialogFlippedView : NSView
@end
@implementation NppRunDialogFlippedView
- (BOOL)isFlipped { return YES; }
@end

// Phase 61 — std::wstring → NSString for the changeDlgLang sink (wchar_t is
// UTF-32 on macOS, the same hop the dispatcher's NppNSStringFromW makes).
static NSString *NppRunDlgW2NS(const std::wstring &w)
{
	if (w.empty())
		return @"";
	return [[NSString alloc] initWithBytes:w.data()
	                                length:w.size() * sizeof(wchar_t)
	                              encoding:NSUTF32StringEncoding] ?: @"";
}

@implementation NppRunDialog
{
	NSWindow *_window;

	NSComboBox *_combo;
	NSButton *_browseBtn;
	NSButton *_variablesBtn;
	NSButton *_saveBtn;
	NSButton *_runBtn;
	NSButton *_cancelBtn;
	NSMenu *_variablesMenu;
	NSBox *_groupBox;		// Phase 61 — GROUPBOX "The Program to Run" (id 1903)
}

- (instancetype)init
{
	self = [super init];
	if (!self)
		return nil;
	[self buildControls];
	[_window center];		// goToCenter (:530)
	return self;
}

- (void)dealloc
{
	[_window setDelegate:nil];
}

// ---- build (RunDlg.rc:27-40) -------------------------------------------------

- (void)buildControls
{
	_window = [[NSWindow alloc]
		initWithContentRect:NSMakeRect(0, 0, kDlgW, kDlgH)
				  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable)
					backing:NSBackingStoreBuffered
					  defer:NO];
	[_window setTitle:@"Run..."];						// CAPTION (rc:30)
	[_window setReleasedWhenClosed:NO];
	[_window setDelegate:self];
	[_window setRestorable:NO];
	[_window setExcludedFromWindowsMenu:YES];

	NppRunDialogFlippedView *content =
		[[NppRunDialogFlippedView alloc] initWithFrame:NSMakeRect(0, 0, kDlgW, kDlgH)];
	[_window setContentView:content];

	// GROUPBOX "The &Program to Run" ... BS_CENTER (rc:33) — the box is drawn
	// first so the combo and the two small buttons sit inside it, and the
	// centred caption breaks its top line (the reference's own BS_CENTER).
	NSBox *group = [[NSBox alloc] initWithFrame:NSMakeRect(7 * kDLU, 6 * kDLU, 388 * kDLU, 48 * kDLU)];
	[group setTitle:@"The Program to Run"];
	[group setTitlePosition:NSAtTop];
	[(NSCell *)[group titleCell] setAlignment:NSTextAlignmentCenter];
	[group setBoxType:NSBoxPrimary];
	[content addSubview:group];
	_groupBox = group;		// Phase 61 — changeDlgLang renames this caption

	// COMBOBOX IDC_COMBO_RUN_PATH, CBS_DROPDOWN | CBS_AUTOHSCROLL | CBS_SORT |
	// WS_VSCROLL | WS_TABSTOP (rc:34). The rc's 71-DLU height is the dropped
	// list, not the closed control; the port's editable-combo height is 22 pt
	// (NppFindDialog.mm:400).
	_combo = [[NSComboBox alloc] initWithFrame:NSMakeRect(14 * kDLU, 26 * kDLU, 338 * kDLU, 22)];
	[_combo setCompletes:NO];		// CBS_AUTOHSCROLL only — no inline completion
	[_combo setFont:[NSFont systemFontOfSize:11]];
	[content addSubview:_combo];

	// PUSHBUTTON "..." IDC_BUTTON_FILE_BROWSER (rc:35)
	_browseBtn = [self buttonAt:NSMakeRect(356 * kDLU, 25 * kDLU, 16 * kDLU, 14 * kDLU)
	                      title:@"..."];
	[_browseBtn setTarget:self];
	[_browseBtn setAction:@selector(browseClicked:)];
	[content addSubview:_browseBtn];

	// PUSHBUTTON "&+" IDC_BUTTON_VARIABLES (rc:36)
	_variablesBtn = [self buttonAt:NSMakeRect(372 * kDLU, 25 * kDLU, 16 * kDLU, 14 * kDLU)
	                         title:@"+"];
	[_variablesBtn setTarget:self];
	[_variablesBtn setAction:@selector(variablesClicked:)];
	[content addSubview:_variablesBtn];

	// DEFPUSHBUTTON "&Run" / PUSHBUTTON "&Save..." / PUSHBUTTON "&Cancel"
	// (rc:37-39).
	_runBtn = [self buttonAt:NSMakeRect(124 * kDLU, 60 * kDLU, 50 * kDLU, 14 * kDLU)
	                   title:@"Run"];
	[_runBtn setTarget:self];
	[_runBtn setAction:@selector(runClicked:)];
	[_runBtn setKeyEquivalent:@"\r"];		// the default push button
	_cancelBtn = [self buttonAt:NSMakeRect(230 * kDLU, 60 * kDLU, 50 * kDLU, 14 * kDLU)
	                      title:@"Cancel"];
	[_cancelBtn setTarget:self];
	[_cancelBtn setAction:@selector(cancelClicked:)];
	[_cancelBtn setKeyEquivalent:@"\033"];	// IDCANCEL
	_saveBtn = [self buttonAt:NSMakeRect(177 * kDLU, 60 * kDLU, 50 * kDLU, 14 * kDLU)
	                   title:@"Save..."];
	[_saveBtn setTarget:self];
	[_saveBtn setAction:@selector(saveClicked:)];
	[content addSubview:_runBtn];
	[content addSubview:_saveBtn];
	[content addSubview:_cancelBtn];

	[self buildVariablesMenu];
}

- (NSButton *)buttonAt:(NSRect)frame title:(NSString *)title
{
	NSButton *btn = [[NSButton alloc] initWithFrame:frame];
	[btn setBezelStyle:NSBezelStyleRounded];
	[btn setTitle:title];
	[btn setFont:[NSFont systemFontOfSize:11]];
	return btn;
}

// IDR_RUN_DLG_MENU_VARIABLES (rc:42-58) — the eleven rows, each "NAME\twhat it
// is". The rc's "&" mnemonics are the Win32 Alt+letter accelerators, which the
// port does not draw (the documented convention every port dialog follows).
- (void)buildVariablesMenu
{
	_variablesMenu = [[NSMenu alloc] initWithTitle:@"Variables menu"];

	for (NSInteger i = 0; i < kVariableCount; ++i)
	{
		NSString *title = [NSString stringWithFormat:@"%s\t%s",
		                           kVariables[i].name, kVariables[i].description];
		NSMenuItem *item = [_variablesMenu addItemWithTitle:title
		                                             action:@selector(variableMenuItem:)
		                                      keyEquivalent:@""];
		[item setTarget:self];
		[item setTag:i];		// the reference's LOWORD - IDM_RUN_DLG_VARMENU_START
	}
}

// ---- doDialog / display (RunDlg.cpp:523-532) --------------------------------

- (void)doDialog
{
	// create(IDD_RUN_DLG, isRTL) is the -init the dispatcher already ran (the
	// port creates the object on first use, so isCreated() has no reader).
	// moveForDpiChange() + goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE) → centre on
	// every show; ::SetFocus(IDC_COMBO_RUN_PATH) → makeFirstResponder:.
	NppInstallDialogKeyLoop(_window);
	[_window makeKeyAndOrderFront:nil];
	NppOwnDialogToMainWindow(_window);   // owned: above the frame, always (StaticDialog.cpp:500)
	[_window center];
	[_window makeFirstResponder:_combo];
}

- (void)hideWindow
{
	[_window orderOut:nil];		// display(false)
}

- (BOOL)isWindowVisible
{
	return [_window isVisible] && ![_window isMiniaturized];
}

// StaticDialog::WM_CLOSE → display(false) — the close box is Cancel.
- (BOOL)windowShouldClose:(NSWindow *)sender
{
	[self hideWindow];
	return NO;
}

// ---- the combo's list (RunDlg.cpp:506-521) ----------------------------------

// The row's text (the list only ever holds strings — addTextToCombo: and
// NSOpenPanel are the two writers).
- (NSString *)itemText:(NSUInteger)index
{
	id value = [_combo itemObjectValueAtIndex:index];
	return [value isKindOfClass:NSString.class] ? value : @"";
}

// CB_FINDSTRINGEXACT with (WPARAM)-1 as the start — the search wraps over the
// whole list and is case-insensitive.
- (NSInteger)indexOfTextExact:(NSString *)txt
{
	for (NSUInteger i = 0; i < _combo.numberOfItems; ++i)
	{
		if ([[self itemText:i] caseInsensitiveCompare:txt] == NSOrderedSame)
			return static_cast<NSInteger>(i);
	}
	return NSNotFound;
}

// CBS_SORT: CB_ADDSTRING puts the row where the (case-insensitive) sort wants
// it — NSComboBox never sorts, so the port picks the index.
- (NSInteger)sortedIndexForText:(NSString *)txt
{
	for (NSUInteger i = 0; i < _combo.numberOfItems; ++i)
	{
		if ([[self itemText:i] caseInsensitiveCompare:txt] == NSOrderedDescending)
			return static_cast<NSInteger>(i);
	}
	return static_cast<NSInteger>(_combo.numberOfItems);
}

- (void)addTextToCombo:(NSString *)txt2Add
{
	NSInteger i = [self indexOfTextExact:txt2Add];
	if (i == NSNotFound)
	{
		i = [self sortedIndexForText:txt2Add];
		[_combo insertItemWithObjectValue:txt2Add atIndex:i];
	}
	[_combo selectItemAtIndex:i];		// CB_SETCURSEL — the field shows the row
}

- (void)removeTextFromCombo:(NSString *)txt2Remove
{
	const NSInteger i = [self indexOfTextExact:txt2Remove];
	if (i == NSNotFound)
		return;
	[_combo removeItemAtIndex:i];		// CB_DELETESTRING
}

// GetDlgItemText(_hSelf, IDC_COMBO_RUN_PATH, cmd, MAX_PATH) — the field, capped
// by the 260-wide buffer the reference reads into.
- (NSString *)commandText
{
	NSString *cmd = [_combo stringValue];
	if (cmd.length > kMaxCommandLength)
		cmd = [cmd substringToIndex:kMaxCommandLength];
	return cmd;
}

// ---- control seams ----------------------------------------------------------

- (NSComboBox *)commandCombo { return _combo; }
- (NSButton *)fileBrowserButton { return _browseBtn; }
- (NSButton *)variablesButton { return _variablesBtn; }
- (NSButton *)saveButton { return _saveBtn; }
- (NSButton *)runButton { return _runBtn; }
- (NSButton *)cancelButton { return _cancelBtn; }
- (NSMenu *)variablesMenu { return _variablesMenu; }
- (NSString *)windowTitle { return [_window title]; }

// Phase 61 — the reference's changeDlgLang("Run") (the first-create hop at
// NppCommands.cpp:2958 and the reloadLang re-run at :7508). The engine walks
// the pack's "Run" section and renames the title, the group caption (1903),
// Run (1), Cancel (2) and Save... (1904); GetDlgItem on any other id is the
// reference's NULL (skip). The pack's Run has no <ComboBox>, so the combo pass
// never fires — the combo primitives stay inert but present. With the speaker
// disabled (English built in) changeDlgLang returns false and nothing changes.
- (void)applyLocalizedLang
{
	NativeLangSpeaker *spk = NppParameters::getInstance().getNativeLangSpeaker();
	if (!spk)
		return;

	// The sink blocks capture self directly: they run synchronously inside
	// changeDlgLang and die with this frame, so the capture never outlives the
	// dialog (the dispatcher holds it).
	DlgLangTarget dlg;
	dlg.setTitle = ^(const std::wstring &t)
	{
		[self->_window setTitle:NppRunDlgW2NS(t)];
	};
	dlg.setControlText = ^bool(int id, const std::wstring &t)
	{
		NSString *s = NppRunDlgW2NS(t);
		switch (id)
		{
			case 1903: [self->_groupBox  setTitle:s]; return true;
			case 1:    [self->_runBtn    setTitle:s]; return true;   // IDOK
			case 2:    [self->_cancelBtn setTitle:s]; return true;   // IDCANCEL
			case 1904: [self->_saveBtn   setTitle:s]; return true;   // IDC_BUTTON_SAVE
			default:   return false;                                 // GetDlgItem NULL
		}
	};
	dlg.controlExists = ^bool(int) { return true; };
	dlg.comboCount    = ^int(int)  { return 0; };
	dlg.comboSel      = ^int(int)  { return -1; };
	dlg.comboReset    = ^(int) {};
	dlg.comboAdd      = ^(int, const std::wstring &) {};
	dlg.comboSetSel   = ^(int, int) {};

	static_cast<void>(spk->changeDlgLang(dlg, "Run"));
}

// ---- insertVariable (RunDlg.cpp:264-312) ------------------------------------

- (void)insertVariable:(NSInteger)id
{
	if (id < 0 || id >= kVariableCount)
		return;		// the reference's `default: return; // Invalid id number`

	// cmdNew = cmd + L"$(" + variable + L")" (:309-310), then SetDlgItemText.
	NSString *cmd = [self commandText];
	NSString *cmdNew = [cmd stringByAppendingFormat:@"$(%s)", kVariables[id].name];
	[_combo setStringValue:cmdNew];
}

// IDM_RUN_DLG_VARMENU_START..END (:382-386).
- (void)variableMenuItem:(NSMenuItem *)sender
{
	[self insertVariable:[sender tag]];
}

// ---- WM_COMMAND (RunDlg.cpp:380-501) ----------------------------------------

// IDOK (:394-411): _cmdLine = the field, run it, and only a launch above 32
// keeps the dialog away — the failure path pulls the line out of the list
// instead (the reference's removeTextFromCombo, which is a no-op unless the
// exact text was already in there).
- (void)runClicked:(id)sender
{
	NSString *cmd = [self commandText];

	if ([_host runCommandText:cmd])
	{
		[self addTextToCombo:cmd];
		[self hideWindow];
	}
	else
	{
		[self removeTextFromCombo:cmd];
	}
}

// IDCANCEL (:390-392).
- (void)cancelClicked:(id)sender
{
	[self hideWindow];
}

// IDC_BUTTON_SAVE (:413-457) — the Shortcut popup and the model/menu answer are
// the dispatcher's (addUserCommandFromText:, next to its addCurrentMacro).
- (void)saveClicked:(id)sender
{
	[_host addUserCommandFromText:[self commandText]];
}

// IDC_BUTTON_FILE_BROWSER (:459-480) — CustomFileDialog with the rc's two
// filters. Tier-2: NSOpenPanel has one filter set, not a popup, so the set is
// the rc's first filter ("Executable File") plus the two macOS spellings of an
// executable, since ".exe/.com/.cmd/.bat" match nothing a Mac user would run.
- (void)browseClicked:(id)sender
{
	NSOpenPanel *panel = [NSOpenPanel openPanel];
	[panel setCanChooseFiles:YES];
	[panel setCanChooseDirectories:NO];
	[panel setAllowsMultipleSelection:NO];
	[panel setTreatsFilePackagesAsDirectories:NO];

	NSMutableArray<UTType *> *types = [NSMutableArray array];
	for (NSString *ext in @[ @"exe", @"com", @"cmd", @"bat" ])
	{
		UTType *t = [UTType typeWithFilenameExtension:ext];
		if (t != nil)
			[types addObject:t];
	}
	for (NSString *id in @[ @"public.executable", @"public.unix-executable",
	                        @"com.apple.application-bundle" ])
	{
		UTType *t = [UTType typeWithIdentifier:id];
		if (t != nil)
			[types addObject:t];
	}
	[panel setAllowedContentTypes:types];

	if ([panel runModal] != NSModalResponseOK)
		return;

	NSString *fn = [[panel URL] path];
	if (fn.length == 0)
		return;

	// :468-477 — a path with a space goes in quoted.
	if ([fn rangeOfString:@" "].location != NSNotFound)
		fn = [NSString stringWithFormat:@"\"%@\"", fn];
	[self addTextToCombo:fn];
}

// IDC_BUTTON_VARIABLES (:482-496) — TrackPopupMenu(hVariablePopup,
// TPM_LEFTALIGN, rcButton.right, rcButton.top). The PostMessage(WM_NULL) that
// follows it only ends the Win32 menu loop, so it has no counterpart here.
- (void)variablesClicked:(id)sender
{
	// TrackPopupMenu(hVariablePopup, TPM_LEFTALIGN, rcButton.right,
	// rcButton.top) — the menu rectangle's top-left corner lands on the
	// button's top-right corner, and the Win32 menu draws its item text ~11.5
	// pt right of that rectangle (measured from the live capture's 2x pixels).
	// popUpMenuPositioningItem:inView:nil anchors the first item's TEXT at the
	// point (pixel-verified), so the corner point gains that gutter back: the
	// text column then sits ~11.5 pt off the button edge like the reference,
	// and the panel's own left edge within a few points of the reference's
	// TPM rectangle. The content view is flipped, so the button's top edge is
	// origin.y there.
	const NSRect anchor = [_variablesBtn frame];
	NSPoint top = [[_window contentView] convertPoint:NSMakePoint(NSMaxX(anchor), anchor.origin.y)
	                                           toView:nil];
	top = [_window convertPointToScreen:top];
	top.x += 11.5;
	[_variablesMenu popUpMenuPositioningItem:nil atLocation:top inView:nil];
}

@end
