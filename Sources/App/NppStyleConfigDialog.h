// NppStyleConfigDialog.h — port of WordStyleDlg
// (WinControls/ColourPicker/WordStyleDlg.{h,cpp} + WordStyleDlg.rc): the
// modeless "Style Configurator" dialog (Settings menu,
// IDM_LANGSTYLE_CONFIG_DLG, NppCommands.cpp:3903-3918). The theme chooser,
// the per-language style editor and the "Global override" switches — the
// whole ThemeSwitcher chapter (Phase 38).
//
// Everything the reference mutates lives in the shared NppParameters tables
// (the dialog's private copies _lsArray/_globalStyles are edited live and
// pushed back by apply(), WordStyleDlg.cpp:1425-1442), so the editors, the
// tab bar and the menu swatches see the change the same instant Windows
// shows it. Persistence is the reference's own path: writeStyles →
// updateThemeName → NppDarkMode::setThemeName (the engine's runtime
// AdvancedOptions copy, Phase 55) →
// writeDarkModeConfig + saveConfig_xml (config.xml <GUIConfig
// name="DarkMode" ... themeName>).
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog create/doDialog/prepare2Cancel +
//     goToCenter(SWP_SHOWWINDOW|SWP_NOSIZE) -> titled non-resizable NSWindow
//     created on the first doDialog, centered + ordered front on every show;
//     the close box is IDCANCEL (StaticDialog WM_CLOSE -> display(false)).
//   * CB_/LB_/BM_ control messages -> NSPopUpButton / NSTableView /
//     NSButton; CPN_COLOURPICKED -> NppColourPicker.onColourChanged.
//   * WM_UPDATESCINTILLAS -> -[NppCommandDispatcher updateScintillas:]
//     (defineDocType + performGlobalStyles on both views +
//     drawTabbarColoursFromStylerArray); WM_UPDATEMAINMENUBITMAPS ->
//     -[NppCommandDispatcher setupColorSampleBitmapsOnMainMenuItems].
//   * NativeLangSpeaker::messageBox("SwitchUnsavedThemeWarning") -> an
//     NSAlert warning sheet with the same $STR_REPLACE$ substitution.
//   * WM_CTLCOLORSTATIC enable-tint -> textColor swaps (the blurry-text
//     workaround, :201-232).
//   * IDC_SC_TRANSPARENT_CHECK + IDC_SC_PERCENTAGE_SLIDER: created only when
//     isTransparentAvailable() (create() :1360-1369 — SetLayeredWindow-
//     Attributes). macOS has no per-dialog transparency: Tier-3 drop.
//   * IDC_GLOBAL_GOTOSETTINGS_LINK jumps into the Preferences dialog
//     (NPPM_INTERNAL_LAUNCHPREFERENCES) — live since Phase 51: the link is laid
//     out and shown for the same styles (goToPreferencesSettings is ported
//     verbatim) and opens NppPreferenceDialog on the page + control it names.
//     Pages whose body lands in phases 52-54 have no control to focus yet, so
//     those jumps land on the page only (the reference's SetFocus(NULL) path).
//   * NppDarkMode theming of the dialog -> the system appearance (inherent).
//   * changeConfigLang localization (NppCommands.cpp:3912) -> Tier-4 drop.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>

#include "NppGlobalStyles.h"   // NppLexerStylerArray / NppStyleArray / NppGlobalOverride
#include "Parameters.h"        // NppParameters (the styler tables)

@class NppCommandDispatcher;
@class NppColourPicker;
@class NppViewManager;

NS_ASSUME_NONNULL_BEGIN

// WordStyleDlg.h:34 fontStyleType — which of the three font-style checks
// toggled.
typedef NS_ENUM(NSInteger, NppFontStyleType) {
	NppBoldStatus,
	NppItalicStatus,
	NppUnderlineStatus,
};

@interface NppStyleConfigDialog : NSObject <NSWindowDelegate, NSTextFieldDelegate, NSTextViewDelegate, NSTableViewDataSource, NSTableViewDelegate>

// The editor seam (the reference's _hParent message target: WM_UPDATESCINTILLAS
// + WM_UPDATEMAINMENUBITMAPS + NPPM_INTERNAL_LAUNCHPREFERENCES).
@property (nonatomic, weak) NppViewManager *viewManager;
@property (nonatomic, weak) NppCommandDispatcher *dispatcher;

// WordStyleDlg.cpp:1372-1387 doDialog — create on first use, prepare2Cancel
// on create and on every show-from-hidden, then display.
- (void)doDialog;
- (void)hideWindow;
- (BOOL)isWindowVisible;

// WordStyleDlg.cpp:1444-1450 addLastThemeEntry — the "Import style theme(s)…"
// feed (NppCommands.cpp:3472-3475).
- (void)addLastThemeEntry;

// WordStyleDlg.cpp:959-970 selectThemeByName (the dark-mode refresh path,
// Notepad_plus.cpp:8849) and :972-1000 goToSection
// ("Language:Style", the NPPM_INTERNAL_*LAUNCHSTYLECONF jump targets).
- (BOOL)selectThemeByName:(const wchar_t *)themeName;
- (BOOL)goToSection:(const wchar_t *)sectionNames;

// WordStyleDlg.cpp:1184-1196 syncWithSelFgSingleColorCtrl (NppBigSwitch.cpp:
// 2082-2085 — the enableSelectFgColor.xml toggle) and :1419-1423
// restoreGlobalOverrideValues (NppBigSwitch.cpp:3015-3016 — the quit tail).
- (void)syncWithSelFgSingleColorCtrl;
- (void)restoreGlobalOverrideValues;

// ---- control seams (suite + QA) --------------------------------------------
@property (nonatomic, readonly) NSWindow *window;
@property (nonatomic, readonly) NSPopUpButton *themeCombo;        // IDC_SWITCH2THEME_COMBO
@property (nonatomic, readonly) NSPopUpButton *langCombo;         // IDC_LANGUAGES_COMBO
@property (nonatomic, readonly) NSTableView *stylesList;          // IDC_STYLES_LIST
@property (nonatomic, readonly) NSTextField *styleInfoStatic;     // IDC_STYLEDESCRIPTION_STATIC
@property (nonatomic, readonly) NSTextField *defExtEdit;          // IDC_DEF_EXT_EDIT
@property (nonatomic, readonly) NSTextField *userExtEdit;         // IDC_USER_EXT_EDIT
@property (nonatomic, readonly) NppColourPicker *fgColour;        // _pFgColour
@property (nonatomic, readonly) NppColourPicker *bgColour;        // _pBgColour
@property (nonatomic, readonly) NSPopUpButton *fontNameCombo;     // IDC_FONT_COMBO
@property (nonatomic, readonly) NSPopUpButton *fontSizeCombo;     // IDC_FONTSIZE_COMBO
@property (nonatomic, readonly) NSButton *boldCheck;              // IDC_BOLD_CHECK
@property (nonatomic, readonly) NSButton *italicCheck;            // IDC_ITALIC_CHECK
@property (nonatomic, readonly) NSButton *underlineCheck;         // IDC_UNDERLINE_CHECK
@property (nonatomic, readonly) NSScrollView *defKeywordsScroll;  // IDC_DEF_KEYWORDS_EDIT
@property (nonatomic, readonly) NSScrollView *userKeywordsScroll; // IDC_USER_KEYWORDS_EDIT
@property (nonatomic, readonly) NSButton *saveCloseButton;        // IDC_SAVECLOSE_BUTTON
@property (nonatomic, readonly) NSButton *cancelButton;           // IDCANCEL

// The reference's private state, readable for the suite.
@property (nonatomic, readonly) BOOL isDirty;              // _isDirty
@property (nonatomic, readonly) BOOL isThemeDirty;         // _isThemeDirty
@property (nonatomic, readonly) BOOL isThemeChanged;       // _isThemeChanged
@property (nonatomic, readonly) BOOL restoreInvalid;       // _restoreInvalid
@property (nonatomic, readonly) int currentLexerIndex;     // _currentLexerIndex
@property (nonatomic, readonly) int currentThemeIndex;     // _currentThemeIndex
@property (nonatomic, readonly, copy) NSString *themeName; // _themeName (the file path)

// Ported logic, public for the suite (line refs in the .mm).
- (void)loadLangListFromNppParam;                    // :627-648
- (void)setStyleListFromLexer:(int)index;            // :1002-1053
- (void)setVisualFromStyleList;                      // :1198-1353
- (void)updateGlobalOverrideCtrls;                   // :61-71
- (void)showGlobalOverrideCtrls:(BOOL)show;           // :1490-1505
- (BOOL)getStyleName:(std::wstring &)styleName
               limit:(size_t)styleNameLenLimit;       // :657-672 (default 128)
- (int)applicationInfo;                              // :674-706 getApplicationInfo
- (int)whichTabColourIndex;                          // :708-731
- (int)whichIndividualTabColourId;                   // :733-776
- (int)whichFindDlgStatusMsgColourIndex;             // :778-798
- (BOOL)isDocumentMapStyle;                          // :800-804
- (NppStyle &)getCurrentStyler;                      // :1452-1473
- (void)updateColour:(BOOL)which;                    // :806-825 (C_FOREGROUND/C_BACKGROUND)
- (void)updateFontName;                              // :876-882
- (void)updateFontSize;                              // :827-855
- (void)updateExtension;                             // :857-863
- (void)updateUserKeywords;                          // :865-874
- (void)updateFontStyleStatus:(NppFontStyleType)whichStyle;   // :884-912
- (void)switchToTheme;                               // :914-948
- (void)applyCurrentSelectedThemeAndUpdateUI;        // :950-957
- (void)apply:(int)applicationInfo;                  // :1425-1442
- (void)notifyDataModified;                          // :1482-1488
- (void)prepare2Cancel;                              // :1404-1409
- (void)enableFontStyle:(BOOL)isEnable;              // :1475-1480

// IDCANCEL (:338-380) and IDC_SAVECLOSE_BUTTON (:382-415) — the buttons
// target these; public for the suite (nil sender).
- (void)cancelClicked:(nullable id)sender;
- (void)saveCloseClicked:(nullable id)sender;

// The unsaved-theme warning (switchToTheme :926-942). Tier-3 seam: the suite
// presets the answer (default YES = "Save your changes") instead of running
// the modal; the reference's MB_YESNO default is the same.
@property (nonatomic) BOOL unsavedThemeWarningAnswerYes;

@end

NS_ASSUME_NONNULL_END
