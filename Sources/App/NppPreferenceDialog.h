// NppPreferenceDialog.h — port of PreferenceDlg (WinControls/Preference/
// preferenceDlg.{h,cpp} + preference.rc + preference_rc.h): the modeless
// "Preferences" dialog (Settings ▸ Preferences…, IDM_SETTING_PREFERENCE,
// NppCommands.cpp:3514-3524) and the page machinery around it.
//
// Phase 51 ports the shell and the page framework —
//   * IDD_PREFERENCE_BOX (preference.rc:26-34): a 580×235-DLU dialog whose
//     entire client is the IDC_LIST_DLGTITLE category listbox (10,10,100,215)
//     and one "Close" push button (320,215,50,14). There is no OK and no
//     Apply: every page writes NppParameters and posts its NPPM_* message the
//     moment it is used, and Close only hides the window (cpp:536-539).
//   * the 24-entry _wVector page registry (cpp:313-336) in list order, the
//     page templates (all 115,10,460,205 DLU, WS_CHILD | DS_CONTROL), the
//     selection → page swap (showDialogByIndex, cpp:632-640), the name/index
//     lookups (cpp:560-640), renameDialogTitle (cpp:589-620), goToSection
//     (cpp:206-232) and destroy (cpp:642-666, including its two omissions).
//   * two pages carry their controls: General (rc:37-56, cpp:766-987) and
//     Search Engine (rc:599-611, cpp:7131-7236 — the IDM_EDIT_CHANGESEARCHENGINE
//     target, NppCommands.cpp:888-893). The other 21 page bodies (Toolbar, Tab
//     Bar, Editing 1, Editing 2, Dark Mode, Margins/Border/Edge, New Document,
//     Default Directory, Recent Files History, File Association, Language,
//     Indentation, Highlighting, Print, Searching, Backup, Auto-Completion,
//     Multi-Instance & Date, Delimiter, Performance, Cloud & Link, MISC.) land
//     in phases 52-54; their list entries, page views, selection and deep-link
//     behaviour are live now.
//
// Win32 → Cocoa mapping (docs/PLATFORM_MAPPING.md):
//   * StaticDialog create + doDialog (preferenceDlg.h:396-405) -> one titled,
//     non-resizable NSWindow built on the first doDialog and centred once
//     (goToCenter(SWP_SHOWWINDOW | SWP_NOSIZE)); every later show only orders
//     it front, so a dialog the user moved stays where it was put.
//   * WS_POPUP | WS_CAPTION | WS_SYSMENU (rc:27) -> titled + closable, no
//     resize and no zoom. The close box is WM_SYSCOMMAND/SC_CLOSE, which the
//     dialog manager turns into WM_COMMAND/IDCANCEL -> display(false): the
//     window hides, it is never destroyed (verified against the reference:
//     closing with the box and re-opening shows the same window again).
//   * LISTBOX IDC_LIST_DLGTITLE (LBS_NOINTEGRALHEIGHT | WS_VSCROLL |
//     WS_HSCROLL) -> a headerless single-column NSTableView. LBN_SELCHANGE —
//     compared against CBN_SELCHANGE in the reference (cpp:523; both are 1) ->
//     tableViewSelectionDidChange:, with a guard for the programmatic
//     selections: LB_SETCURSEL (goToSection) and LB_SELECTSTRING
//     (setListSelection) send no notification, so showDialogByIndex is called
//     explicitly by those paths, exactly as the reference does.
//   * the 24 child dialogs -> one NppPreferencePage (a flipped NSView) per
//     page, all created with the shell in the reference's creation order
//     (cpp:240-312) and shown/hidden by showDialogByIndex; General is the one
//     displayed at creation (cpp:242).
//   * SetFocus(GetDlgItem(page, ctrlID)) plus the ControlInfoTip balloon
//     "Find your setting here" (cpp:214-229) -> makeFirstResponder plus a
//     borderless tip window in the system's tip palette. The reference's balloon
//     is a tracked TTS_BALLOON tooltip (Common.cpp:2380-2450: TTF_TRACK +
//     TTM_TRACKPOSITION at the control's centre-x + 25 px, TTM_SETMAXTIPWIDTH
//     200), popped by code rather than by the mouse and killed by the
//     IDT_HIDE_TOOLTIP timer goToSection's 2000 ms starts. AppKit has no public
//     "pop this control's tooltip now" call, so the Tier-2 equivalent reproduces
//     the placement, the 2000 ms lifetime and the one-balloon-at-a-time rule of
//     the single _gotoTip member directly.
//   * ::SendMessage(_hParent, WM_COMMAND, wParam, lParam) for every
//     notification the shell does not consume (cpp:541-543) and the pages'
//     ::SendMessage(::GetParent(_hParent), NPPM_*, …) (cpp:878, :885, :896) ->
//     the handler blocks below, installed by the AppDelegate.
//   * NativeLangSpeaker::messageBox("Need2Restart2ShowMenuShortcuts")
//     (preferenceDlg.cpp:899-906) -> an NSAlert warning sheet.
//   * NppDarkMode (autoSubclassAndThemeChildControls cpp:341, the CTLCOLOR
//     handlers cpp:369-378, WM_PRINTCLIENT cpp:380-387, NPPM_INTERNAL_
//     REFRESHDARKMODE cpp:389-447) -> the system appearance (Phase 55). The
//     two reference surfaces the captures show (a white shell, #F5F5F5 pages)
//     are the light-theme colours the port paints.
//   * changePreferenceDlgLang + the per-page renameDialogTitle i18n feed
//     (localization.cpp:974+, NppCommands.cpp:3516-3522) -> Tier-4 drop until
//     Phase 61; renameDialogTitle itself is ported and stands ready.
//   * DPIManagerV2 PER_MONITOR_AWARE_V2 around create (preferenceDlg.h:399-402)
//     and the WM_DPICHANGED re-scale of the 22 pages (cpp:488-517) -> Tier-2:
//     AppKit's own backing-scale handling and the port's fixed 1.5 pt/DLU
//     mapping (the convention since Phase 22). The reference measures 1.5 pt
//     per DLU horizontally and 1.625 pt vertically at its 150 % capture; the
//     port keeps one factor for both axes, as every earlier dialog does.
//   * the Localization combo (cpp:783-799, :919-945) -> English only: the
//     port has no localization.xml until Phase 61, the same list the reference
//     shows with no language pack installed (verified against the reference).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Cocoa/Cocoa.h>
#include "NppColors.h"   // COLORREF (the Dark Mode page's picker seams)

NS_ASSUME_NONNULL_BEGIN

// The dialog and control ids, verbatim from preference_rc.h. The Style
// Configurator's "Go to settings" link reaches a page by index and a control by
// its Windows id (NPPM_INTERNAL_LAUNCHPREFERENCES, resource.h:718, handled at
// NppBigSwitch.cpp:3711-3719), so the numbers have to be the same ones.
enum {
	NppPrefIdBox                     = 6000,   // IDD_PREFERENCE_BOX   (rc:26)
	NppPrefCtrlClose                 = 6001,   // IDC_BUTTON_CLOSE
	NppPrefCtrlListDlgTitle          = 6002,   // IDC_LIST_DLGTITLE
	// IDD_PREFERENCE_SUB_GENERAL (rc:37-56)
	NppPrefCtrlCheckHideMenuBar      = 6122,   // IDC_CHECK_HIDEMENUBAR
	NppPrefCtrlComboLocalization     = 6124,   // IDC_COMBO_LOCALIZATION
	NppPrefCtrlCheckHideMenuRight    = 6132,   // IDC_CHECK_HIDERIGHTSHORTCUTSOFMENUBAR
	NppPrefCtrlCheckHideStatusBar    = 6134,   // IDC_CHECK_HIDESTATUSBAR
	NppPrefCtrlComboDialogFontSize   = 7167,   // IDC_COMBO_DIALOG_FONT_SIZE
	NppPrefCtrlComboDialogFontName   = 7169,   // IDC_COMBO_DIALOG_FONT_NAME
	// IDD_PREFERENCE_SUB_SEARCHENGINE (rc:599-611)
	NppPrefCtrlEngineDuckDuckGo      = 6272,   // IDC_SEARCHENGINE_DUCKDUCKGO_RADIO
	NppPrefCtrlEngineGoogle          = 6273,   // IDC_SEARCHENGINE_GOOGLE_RADIO
	NppPrefCtrlEngineYahoo           = 6275,   // IDC_SEARCHENGINE_YAHOO_RADIO
	NppPrefCtrlEngineCustom          = 6276,   // IDC_SEARCHENGINE_CUSTOM_RADIO
	NppPrefCtrlEngineEdit            = 6277,   // IDC_SEARCHENGINE_EDIT
	NppPrefCtrlEngineStackOverflow   = 6279,   // IDC_SEARCHENGINE_STACKOVERFLOW_RADIO
	// IDD_PREFERENCE_SUB_MARGING_BORDER_EDGE (rc:211-253, Phase 52)
	NppPrefCtrlFoldMarginGroup       = 6201,   // IDC_FMS_GB_STATIC
	NppPrefCtrlRadioFoldSimple       = 6202,   // IDC_RADIO_SIMPLE
	NppPrefCtrlRadioFoldArrow        = 6203,   // IDC_RADIO_ARROW
	NppPrefCtrlRadioFoldCircle       = 6204,   // IDC_RADIO_CIRCLE
	NppPrefCtrlRadioFoldBox          = 6205,   // IDC_RADIO_BOX
	NppPrefCtrlCheckLineNumber       = 6206,   // IDC_CHECK_LINENUMBERMARGE
	NppPrefCtrlCheckBookmark         = 6207,   // IDC_CHECK_BOOKMARKMARGE
	NppPrefCtrlPaddingGroup          = 6208,   // IDC_PADDING_STATIC
	NppPrefCtrlPaddingLeftLabel      = 6209,   // IDC_PADDINGLEFT_STATIC
	NppPrefCtrlPaddingRightLabel     = 6210,   // IDC_PADDINGRIGHT_STATIC
	NppPrefCtrlVerticalEdgeGroup     = 6211,   // IDC_VES_GB_STATIC
	NppPrefCtrlDistractionLabel      = 6212,   // IDC_DISTRACTIONFREE_STATIC
	NppPrefCtrlCheckEdgeBgMode       = 6213,   // IDC_CHECK_EDGEBGMODE
	NppPrefCtrlCheckChangeHistory    = 6223,   // IDC_CHECK_CHANGHISTORYMARGIN
	NppPrefCtrlSliderDistraction     = 6224,   // IDC_DISTRACTIONFREE_SLIDER
	NppPrefCtrlRadioFoldNone         = 6226,   // IDC_RADIO_FOLDMARGENONE
	NppPrefCtrlBorderWidthGroup      = 6231,   // IDC_BORDERWIDTH_STATIC
	NppPrefCtrlBorderWidthValue      = 6232,   // IDC_BORDERWIDTHVAL_STATIC
	NppPrefCtrlSliderBorderWidth     = 6233,   // IDC_BORDERWIDTH_SLIDER
	NppPrefCtrlCheckNoEdge           = 6235,   // IDC_CHECK_NOEDGE
	NppPrefCtrlEdgeColumnsEdit       = 6238,   // IDC_COLUMNPOS_EDIT
	NppPrefCtrlSliderPaddingLeft     = 6240,   // IDC_PADDINGLEFT_SLIDER
	NppPrefCtrlSliderPaddingRight    = 6241,   // IDC_PADDINGRIGHT_SLIDER
	NppPrefCtrlPaddingLeftValue      = 6242,   // IDC_PADDINGLEFTVAL_STATIC
	NppPrefCtrlPaddingRightValue     = 6243,   // IDC_PADDINGRIGHTVAL_STATIC
	NppPrefCtrlDistractionValue      = 6244,   // IDC_DISTRACTIONFREEVAL_STATIC
	NppPrefCtrlLineNumberGroup       = 6291,   // IDC_LINENUMBERMARGE_GB_STATIC
	NppPrefCtrlRadioLineNumberDynamic  = 6292, // IDC_RADIO_DYNAMIC
	NppPrefCtrlRadioLineNumberConstant = 6293, // IDC_RADIO_CONSTANT
	NppPrefCtrlVerticalEdgeTip       = 6294,   // IDC_BUTTON_VES_TIP
	NppPrefCtrlChangeHistoryGroup    = 6295,   // IDC_GB_CHANGHISTORY
	NppPrefCtrlCheckChangeHistoryIndicator = 6296, // IDC_CHECK_CHANGHISTORYINDICATOR
	// IDD_PREFERENCE_SUB_NEWDOCUMENT (rc:257-281, Phase 52)
	NppPrefCtrlNewDocFormatGroup     = 6401,   // IDC_FORMAT_GB_STATIC
	NppPrefCtrlRadioEolWindows       = 6402,   // IDC_RADIO_F_WIN
	NppPrefCtrlRadioEolUnix          = 6403,   // IDC_RADIO_F_UNIX
	NppPrefCtrlRadioEolMac           = 6404,   // IDC_RADIO_F_MAC
	NppPrefCtrlNewDocEncodingGroup   = 6405,   // IDC_ENCODING_STATIC
	NppPrefCtrlRadioAnsi             = 6406,   // IDC_RADIO_ANSI
	NppPrefCtrlRadioUtf8NoBom        = 6407,   // IDC_RADIO_UTF8_NO_BOM
	NppPrefCtrlRadioUtf8Bom          = 6408,   // IDC_RADIO_UTF8
	NppPrefCtrlRadioUtf16Big         = 6409,   // IDC_RADIO_UTF16BIG
	NppPrefCtrlRadioUtf16Little      = 6410,   // IDC_RADIO_UTF16SMALL
	NppPrefCtrlDefaultLangLabel      = 6411,   // IDC_DEFAULTLANG_STATIC
	NppPrefCtrlComboDefaultLang      = 6412,   // IDC_COMBO_DEFAULTLANG
	NppPrefCtrlNewDocGroup           = 6419,   // IDC_NEWDOCUMENT_GR_STATIC
	NppPrefCtrlCheckOpenAnsiAsUtf8   = 6420,   // IDC_CHECK_OPENANSIASUTF8
	NppPrefCtrlRadioOtherCodepage    = 6421,   // IDC_RADIO_OTHERCP
	NppPrefCtrlComboOtherCodepage    = 6422,   // IDC_COMBO_OTHERCP
	NppPrefCtrlCheckAddNewDocStartup = 6432,   // IDC_CHECK_ADDNEWDOCONSTARTUP
	NppPrefCtrlCheckContentAsTabName = 6433,   // IDC_CHECK_USECONTENTASTABNAME
	// IDD_PREFERENCE_SUB_TOOLBAR (rc:58-86, Phase 53)
	NppPrefCtrlToolbarColorizationGroup = 6011, // IDC_TOOLBAR_GB_COLORIZATION
	NppPrefCtrlRadioMonoComplete       = 6012,  // IDC_RADIO_COMPLETE
	NppPrefCtrlRadioMonoPartial        = 6013,  // IDC_RADIO_PARTIAL
	NppPrefCtrlToolbarColorChoiceGroup = 6014,  // IDC_TOOLBAR_GB_COLORCHOICE
	NppPrefCtrlRadioColorDefault       = 6015,  // IDC_RADIO_DEFAULTCOLOR
	NppPrefCtrlRadioColorRed           = 6016,  // IDC_RADIO_RED
	NppPrefCtrlRadioColorGreen         = 6017,  // IDC_RADIO_GREEN
	NppPrefCtrlRadioColorBlue          = 6018,  // IDC_RADIO_BLUE
	NppPrefCtrlRadioColorPurple        = 6019,  // IDC_RADIO_PURPLE
	NppPrefCtrlRadioColorCyan          = 6020,  // IDC_RADIO_CYAN
	NppPrefCtrlRadioColorOlive         = 6021,  // IDC_RADIO_OLIVE
	NppPrefCtrlRadioColorYellow        = 6022,  // IDC_RADIO_YELLOW
	NppPrefCtrlRadioColorAccent        = 6023,  // IDC_RADIO_ACCENTCOLOR
	NppPrefCtrlRadioColorCustom        = 6024,  // IDC_RADIO_CUSTOMCOLOR
	NppPrefCtrlAccentTip               = 6025,  // IDD_ACCENT_TIP_STATIC "(?)"
	NppPrefCtrlCheckToolbarHide        = 6102,  // IDC_CHECK_HIDE
	NppPrefCtrlRadioToolbarSmallIcon   = 6103,  // IDC_RADIO_SMALLICON
	NppPrefCtrlRadioToolbarBigIcon     = 6104,  // IDC_RADIO_BIGICON
	NppPrefCtrlRadioToolbarStandard    = 6105,  // IDC_RADIO_STANDARD
	NppPrefCtrlToolbarIconColorPicker  = 6106,  // the ColourPicker (synthetic —
	                                            // the reference reaches it via
	                                            // the _pIconColorPicker member,
	                                            // the port via the control map)
	NppPrefCtrlRadioToolbarSmallIcon2  = 6129,  // IDC_RADIO_SMALLICON2
	NppPrefCtrlRadioToolbarBigIcon2    = 6130,  // IDC_RADIO_BIGICON2
	// IDD_PREFERENCE_SUB_TABBAR (rc:88-113, Phase 53)
	NppPrefCtrlCheckTabReduce          = 6107,  // IDC_CHECK_REDUCE
	NppPrefCtrlCheckTabLock            = 6108,  // IDC_CHECK_LOCK
	NppPrefCtrlCheckTabDrawInactive    = 6109,  // IDC_CHECK_DRAWINACTIVE
	NppPrefCtrlCheckTabOrange          = 6110,  // IDC_CHECK_ORANGE
	NppPrefCtrlCheckTabInactButtons    = 6111,  // IDC_CHECK_INACTTABDRAWBUTTON
	NppPrefCtrlCheckTabCloseButton     = 6112,  // IDC_CHECK_ENABLETABCLOSE
	NppPrefCtrlCheckTabDblClickClose   = 6113,  // IDC_CHECK_DBCLICK2CLOSE
	NppPrefCtrlCheckTabPinButton       = 6115,  // IDC_CHECK_ENABLETABPIN
	NppPrefCtrlCheckTabHide            = 6118,  // IDC_CHECK_TAB_HIDE
	NppPrefCtrlCheckTabMultiLine       = 6119,  // IDC_CHECK_TAB_MULTILINE
	NppPrefCtrlCheckTabVertical        = 6120,  // IDC_CHECK_TAB_VERTICAL
	NppPrefCtrlCheckTabLastExit        = 6121,  // IDC_CHECK_TAB_LAST_EXIT
	NppPrefCtrlTabBehaviorGroup        = 6125,  // IDC_GB_BEHAVIOR
	NppPrefCtrlTabLookFeelGroup        = 6126,  // IDC_GB_LOOKFEEL
	NppPrefCtrlCheckTabAltIcons        = 6128,  // IDC_CHECK_TAB_ALTICONS
	NppPrefCtrlCheckTabOnlyPinned      = 6135,  // IDC_CHECK_SHOWONLYPINNEDBUTTON
	NppPrefCtrlCompactLabelLenLabel    = 6136,  // IDC_TABCOMPACTLABELLEN_STATIC
	NppPrefCtrlEditCompactLabelLen     = 6137,  // IDC_EDIT_TABCOMPACTLABELLEN
	NppPrefCtrlCompactLabelLenTip      = 6138,  // IDC_TABCOMPACTLABELLEN_TIP_STATIC

	// IDD_PREFERENCE_SUB_EDITING (rc:116-150, Phase 54)
	NppPrefCtrlCheckLineCutCopy        = 6214,  // IDC_CHECK_LINECUTCOPYWITHOUTSELECTION
	NppPrefCtrlCheckSmoothFont         = 6215,  // IDC_CHECK_SMOOTHFONT
	NppPrefCtrlCaretSettingGroup       = 6216,  // IDC_CARETSETTING_STATIC
	NppPrefCtrlWidthStatic             = 6217,  // IDC_WIDTH_STATIC
	NppPrefCtrlWidthCombo              = 6218,  // IDC_WIDTH_COMBO
	NppPrefCtrlBlinkRateStatic         = 6219,  // IDC_BLINKRATE_STATIC
	NppPrefCtrlCaretBlinkRateSlider    = 6220,  // IDC_CARETBLINKRATE_SLIDER
	NppPrefCtrlBlinkRateFStatic        = 6221,  // IDC_CARETBLINKRATE_F_STATIC
	NppPrefCtrlBlinkRateSStatic        = 6222,  // IDC_CARETBLINKRATE_S_STATIC
	NppPrefCtrlLineWrapGroup           = 6227,  // IDC_LW_GB_STATIC
	NppPrefCtrlRadioLwDef              = 6228,  // IDC_RADIO_LWDEF
	NppPrefCtrlRadioLwAlign            = 6229,  // IDC_RADIO_LWALIGN
	NppPrefCtrlRadioLwIndent           = 6230,  // IDC_RADIO_LWINDENT
	NppPrefCtrlCheckDisableAdvScroll   = 6234,  // IDC_CHECK_DISABLEADVANCEDSCROLL
	NppPrefCtrlCheckScrollBeyondLast   = 6236,  // IDC_CHECK_SCROLLBEYONDLASTLINE
	NppPrefCtrlCheckRightClickKeepsSel = 6239,  // IDC_CHECK_RIGHTCLICKKEEPSSELECTION
	NppPrefCtrlCheckVirtualSpace       = 6245,  // IDC_CHECK_VIRTUALSPACE
	NppPrefCtrlCheckFoldingToggle      = 6246,  // IDC_CHECK_FOLDINGTOGGLE
	NppPrefCtrlCheckSelectedTextSingle = 6225,  // IDC_CHECK_SELECTEDTEXTSINGLECOLOR
	NppPrefCtrlCheckDragDropDisable    = 6266,  // IDC_CHECK_DISABLESELECTEDTEXTDRAGDROP
	NppPrefCtrlCurrentLineGroup        = 6651,  // IDC_CURRENTLINEMARK_STATIC
	NppPrefCtrlRadioClmNone            = 6652,  // IDC_RADIO_CLM_NONE
	NppPrefCtrlRadioClmHilite          = 6653,  // IDC_RADIO_CLM_HILITE
	NppPrefCtrlRadioClmFrame           = 6654,  // IDC_RADIO_CLM_FRAME
	NppPrefCtrlClFrameWidthStatic      = 6655,  // IDC_CARETLINEFRAME_WIDTH_STATIC
	NppPrefCtrlClFrameWidthSlider      = 6656,  // IDC_CARETLINEFRAME_WIDTH_SLIDER
	NppPrefCtrlClFrameWidthDisplay     = 6657,  // IDC_CARETLINEFRAME_WIDTH_DISPLAY

	// IDD_PREFERENCE_SUB_EDITING2 (rc:152-177, Phase 54)
	NppPrefCtrlCheckMultiSelection     = 6522,  // IDC_CHECK_MULTISELECTION
	NppPrefCtrlCheckColumn2MultiEdit   = 6523,  // IDC_CHECK_COLUMN2MULTIEDITING
	NppPrefCtrlMultiEditingGroup       = 6521,  // IDC_GB_STATIC_MULTIEDITING
	NppPrefCtrlEolGroup                = 6247,  // IDC_GB_STATIC_CRLF
	NppPrefCtrlRadioEolDefault         = 6248,  // IDC_RADIO_ROUNDCORNER_CRLF
	NppPrefCtrlRadioEolPlainText       = 6249,  // IDC_RADIO_PLAINTEXT_CRLF
	NppPrefCtrlCheckEolCustomColor     = 6250,  // IDC_CHECK_WITHCUSTOMCOLOR_CRLF
	NppPrefCtrlButtonEolStyleConf      = 6251,  // IDC_BUTTON_LAUNCHSTYLECONF_CRLF
	NppPrefCtrlNpcGroup                = 6252,  // IDC_GB_STATIC_NPC
	NppPrefCtrlButtonNpcNote           = 6253,  // IDC_BUTTON_NPC_NOTE
	NppPrefCtrlRadioNpcAbbreviation    = 6254,  // IDC_RADIO_NPC_ABBREVIATION
	NppPrefCtrlRadioNpcCodepoint       = 6255,  // IDC_RADIO_NPC_CODEPOINT
	NppPrefCtrlCheckNpcColor           = 6256,  // IDC_CHECK_NPC_COLOR
	NppPrefCtrlButtonNpcStyleConf      = 6257,  // IDC_BUTTON_NPC_LAUNCHSTYLECONF
	NppPrefCtrlCheckNpcIncludeCcUniEol = 6258,  // IDC_CHECK_NPC_INCLUDECCUNIEOL
	NppPrefCtrlCheckNpcNoInputC0       = 6259,  // IDC_CHECK_NPC_NOINPUTC0
	NppPrefCtrlNpcAppearanceGroup      = 6260,  // IDC_STATIC_NPC_APPEARANCE

	// IDD_PREFERENCE_SUB_DARKMODE (rc:179-207, Phase 55). The reference's ids
	// are not contiguous (preference_rc.h:488-530): the top three radios sit at
	// 7131-7133, the seven tone radios at 7102-7109, "Customized" at 7115, the
	// twelve colour labels at 7116-7127 (note COLOR10 is the *Link* label and
	// COLOR9 the *Edge* one — the template's own crossing), the Reset split
	// button at 7130 and its dropdown items at 7136-7141.
	NppPrefCtrlRadioDarkModeBlack      = 7102,  // IDC_RADIO_DARKMODE_BLACK
	NppPrefCtrlRadioDarkModeRed        = 7103,  // IDC_RADIO_DARKMODE_RED
	NppPrefCtrlRadioDarkModeGreen      = 7104,  // IDC_RADIO_DARKMODE_GREEN
	NppPrefCtrlRadioDarkModeBlue       = 7105,  // IDC_RADIO_DARKMODE_BLUE
	NppPrefCtrlRadioDarkModePurple     = 7107,  // IDC_RADIO_DARKMODE_PURPLE
	NppPrefCtrlRadioDarkModeCyan       = 7108,  // IDC_RADIO_DARKMODE_CYAN
	NppPrefCtrlRadioDarkModeOlive      = 7109,  // IDC_RADIO_DARKMODE_OLIVE
	NppPrefCtrlRadioDarkModeCustomized = 7115,  // IDC_RADIO_DARKMODE_CUSTOMIZED
	NppPrefCtrlCustomizedColor1Static  = 7116,  // IDD_CUSTOMIZED_COLOR1_STATIC "Content background"
	NppPrefCtrlCustomizedColor2Static  = 7117,  // "Hot track item"
	NppPrefCtrlCustomizedColor3Static  = 7118,  // "Control background"
	NppPrefCtrlCustomizedColor4Static  = 7119,  // "Dialog background"
	NppPrefCtrlCustomizedColor5Static  = 7120,  // "Error"
	NppPrefCtrlCustomizedColor6Static  = 7121,  // "Text"
	NppPrefCtrlCustomizedColor7Static  = 7122,  // "Darker text"
	NppPrefCtrlCustomizedColor8Static  = 7123,  // "Disabled text"
	NppPrefCtrlCustomizedColor9Static  = 7124,  // "Edge"
	NppPrefCtrlCustomizedColor10Static = 7125,  // "Link"
	NppPrefCtrlCustomizedColor11Static = 7126,  // "Edge highlight"
	NppPrefCtrlCustomizedColor12Static = 7127,  // "Edge disabled"
	NppPrefCtrlCustomizedResetButton   = 7130,  // IDD_CUSTOMIZED_RESET_BUTTON (BS_SPLITBUTTON)
	NppPrefCtrlRadioDarkModeLight      = 7131,  // IDC_RADIO_DARKMODE_LIGHTMODE
	NppPrefCtrlRadioDarkModeDark       = 7132,  // IDC_RADIO_DARKMODE_DARKMODE
	NppPrefCtrlRadioDarkModeFollow     = 7133,  // IDC_RADIO_DARKMODE_FOLLOWWINDOWS
	NppPrefCtrlDarkModeTonesGroup      = 7135,  // IDC_DARKMODE_TONES_GB_STATIC
	NppPrefCtrlResetDropdownRed        = 7136,  // IDD_DROPDOWN_RESET_RED
	NppPrefCtrlResetDropdownGreen      = 7137,  // IDD_DROPDOWN_RESET_GREEN
	NppPrefCtrlResetDropdownBlue       = 7138,  // IDD_DROPDOWN_RESET_BLUE
	NppPrefCtrlResetDropdownPurple     = 7139,  // IDD_DROPDOWN_RESET_PURPLE
	NppPrefCtrlResetDropdownCyan       = 7140,  // IDD_DROPDOWN_RESET_CYAN
	NppPrefCtrlResetDropdownOlive      = 7141,  // IDD_DROPDOWN_RESET_OLIVE

	// IDD_PREFERENCE_SUB_DEFAULTDIRECTORY (rc:282-295, Phase 56).
	NppPrefCtrlOpenSaveDirGroup        = 6413,  // IDC_OPENSAVEDIR_GR_STATIC
	NppPrefCtrlOpenSaveDirFollowCurrent = 6414, // IDC_OPENSAVEDIR_FOLLOWCURRENT_RADIO
	NppPrefCtrlOpenSaveDirRememberLast = 6415,  // IDC_OPENSAVEDIR_REMEMBERLAST_RADIO
	NppPrefCtrlOpenSaveDirAlwaysOn     = 6416,  // IDC_OPENSAVEDIR_ALWAYSON_RADIO
	NppPrefCtrlOpenSaveDirAlwaysOnEdit = 6417,  // IDC_OPENSAVEDIR_ALWAYSON_EDIT
	NppPrefCtrlOpenSaveDirBrowseButton = 6418,  // IDD_OPENSAVEDIR_ALWAYSON_BROWSE_BUTTON
	NppPrefCtrlCheckDropFolderOpenFiles = 6431, // IDC_OPENSAVEDIR_CHECK_DROPFOLDEROPENFILES

	// IDD_PREFERENCE_SUB_RECENTFILESHISTORY (rc:296-315, Phase 56).
	NppPrefCtrlHistoryGroup            = 6304,  // IDC_HISTORY_GB_STATIC
	NppPrefCtrlCheckDontCheckHistory   = 6305,  // IDC_CHECK_DONTCHECKHISTORY
	NppPrefCtrlMaxNbFileLabel          = 6306,  // IDC_MAXNBFILE_STATIC
	NppPrefCtrlDisplayGroup            = 6429,  // IDC_DISPLAY_STATIC
	NppPrefCtrlCheckInSubmenu          = 6424,  // IDC_CHECK_INSUBMENU
	NppPrefCtrlRadioOnlyFileName       = 6425,  // IDC_RADIO_ONLYFILENAME
	NppPrefCtrlRadioFullFileNamePath   = 6426,  // IDC_RADIO_FULLFILENAMEPATH
	NppPrefCtrlRadioCustomizeLength    = 6427,  // IDC_RADIO_CUSTOMIZELENTH
	NppPrefCtrlEditMaxNbFileVal        = 6461,  // IDC_EDIT_MAXNBFILEVAL
	NppPrefCtrlMaxNbFileRangeLabel     = 6462,  // IDC_MAXNBFILE_RANGE_STATIC
	NppPrefCtrlEditCustomizeLengthVal  = 6463,  // IDC_EDIT_CUSTOMIZELENGTHVAL
	NppPrefCtrlCustomizeLengthRangeLabel = 6464, // IDC_CUSTOMIZELENGTH_RANGE_STATIC

	// IDD_REGEXT_BOX (regExtDlg.rc:22-35, Phase 56). The File Association page
	// is a StaticDialog of its own in the reference (regExtDlg.h:29), not a
	// ControlsTab child; the port makes it page 10 of the shell, so its ids join
	// this enum with their regExtDlgRc.h numbers (IDD_REGEXT_BOX + n).
	NppPrefCtrlRegExtLangList          = 4001,  // IDC_REGEXT_LANG_LIST
	NppPrefCtrlRegExtLangExtList       = 4002,  // IDC_REGEXT_LANGEXT_LIST
	NppPrefCtrlRegExtRegisteredExtList = 4003,  // IDC_REGEXT_REGISTEREDEXTS_LIST
	NppPrefCtrlRegExtAddButton         = 4004,  // IDC_ADDFROMLANGEXT_BUTTON
	NppPrefCtrlRegExtCustomEdit        = 4006,  // IDC_CUSTOMEXT_EDIT
	NppPrefCtrlRegExtRemoveButton      = 4007,  // IDC_REMOVEEXT_BUTTON
	NppPrefCtrlRegExtAdminMsgLabel     = 4008,  // IDC_ADMINMUSTBEONMSG_STATIC
	NppPrefCtrlRegExtSupportedLabel    = 4009,  // IDC_SUPPORTEDEXTS_STATIC
	NppPrefCtrlRegExtRegisteredLabel   = 4010,  // IDC_REGISTEREDEXTS_STATIC

	// IDD_PREFERENCE_SUB_LANGUAGE (rc:316-330, Phase 56).
	NppPrefCtrlListEnabledLang         = 6501,  // IDC_LIST_ENABLEDLANG
	NppPrefCtrlListDisabledLang        = 6502,  // IDC_LIST_DISABLEDLANG
	NppPrefCtrlButtonRemove            = 6503,  // IDC_BUTTON_REMOVE
	NppPrefCtrlButtonRestore           = 6504,  // IDC_BUTTON_RESTORE
	NppPrefCtrlEnabledItemsLabel       = 6505,  // IDC_ENABLEDITEMS_STATIC
	NppPrefCtrlDisabledItemsLabel      = 6506,  // IDC_DISABLEDITEMS_STATIC
	NppPrefCtrlCheckLangMenuCompact    = 6507,  // IDC_CHECK_LANGMENUCOMPACT
	NppPrefCtrlLangMenuGroup           = 6508,  // IDC_CHECK_LANGMENU_GR_STATIC
	NppPrefCtrlCheckBackslashIsEscape  = 6335,  // IDC_CHECK_BACKSLASHISESCAPECHARACTERFORSQL

	// IDD_PREFERENCE_SUB_INDENTATION (rc:331-351, Phase 56).
	NppPrefCtrlTabSettingGroup         = 6301,  // IDC_TABSETTING_GB_STATIC
	NppPrefCtrlRadioReplaceBySpace     = 6302,  // IDC_RADIO_REPLACEBYSPACE
	NppPrefCtrlTabSizeLabel            = 6303,  // IDC_TABSIZE_STATIC
	NppPrefCtrlIndentUsingLabel        = 6310,  // IDC_INDENTUSING_STATIC
	NppPrefCtrlRadioUsingTab           = 6311,  // IDC_RADIO_USINGTAB
	NppPrefCtrlListTabSetting          = 6509,  // IDC_LIST_TABSETTNG
	NppPrefCtrlCheckDefaultTabValue    = 6510,  // IDC_CHECK_DEFAULTTABVALUE
	NppPrefCtrlTabValueGroup           = 6511,  // IDC_GR_TABVALUE_STATIC
	NppPrefCtrlCheckBackspaceUnindent  = 6512,  // IDC_CHECK_BACKSPACEUNINDENT
	NppPrefCtrlEditTabSizeVal          = 6513,  // IDC_EDIT_TABSIZEVAL
	NppPrefCtrlAutoIndentGroup         = 7161,  // IDC_GROUPSTATIC_AUTOINDENT
	NppPrefCtrlRadioAutoIndentNone     = 7162,  // IDC_RADIO_AUTOINDENT_NONE
	NppPrefCtrlRadioAutoIndentBasic    = 7163,  // IDC_RADIO_AUTOINDENT_BASIC
	NppPrefCtrlRadioAutoIndentAdvanced = 7164,  // IDC_RADIO_AUTOINDENT_ADVANCED

	// IDD_PREFERENCE_SUB_HIGHLIGHTING (rc:352-375, Phase 56).
	NppPrefCtrlSmartHiliteEnable       = 6326,  // IDC_CHECK_ENABLSMARTHILITE
	NppPrefCtrlTagsMatchHiliteEnable   = 6327,  // IDC_CHECK_ENABLTAGSMATCHHILITE
	NppPrefCtrlTagAttrHiliteEnable     = 6328,  // IDC_CHECK_ENABLTAGATTRHILITE
	NppPrefCtrlTagsMatchGroup          = 6329,  // IDC_TAGMATCHEDHILITE_STATIC
	NppPrefCtrlHighlightNonHtmlZone    = 6330,  // IDC_CHECK_HIGHLITENONEHTMLZONE
	NppPrefCtrlSmartHiliteCaseSensitive = 6332, // IDC_CHECK_SMARTHILITECASESENSITIVE
	NppPrefCtrlSmartHiliteGroup        = 6333,  // IDC_SMARTHILITING_STATIC
	NppPrefCtrlSmartHiliteWholeWordOnly = 6338, // IDC_CHECK_SMARTHILITEWHOLEWORDONLY
	NppPrefCtrlSmartHiliteUseFindSettings = 6339, // IDC_CHECK_SMARTHILITEUSEFINDSETTINGS
	NppPrefCtrlSmartHiliteAnotherView  = 6340,  // IDC_CHECK_SMARTHILITEANOTHERRVIEW
	NppPrefCtrlMarkAllGroup            = 6351,  // IDC_MARKALL_STATIC
	NppPrefCtrlMarkAllCaseSensitive    = 6352,  // IDC_CHECK_MARKALLCASESENSITIVE
	NppPrefCtrlMarkAllWholeWordOnly    = 6353,  // IDC_CHECK_MARKALLWHOLEWORDONLY
	NppPrefCtrlSmartHiliteMatchingGroup = 6354, // IDC_SMARTHILITEMATCHING_STATIC

	// IDD_PREFERENCE_SUB_PRINT (rc:376-430, Phase 57).
	NppPrefCtrlPrintLineNumber         = 6601,  // IDC_CHECK_PRINTLINENUM
	NppPrefCtrlPrintColourGroup        = 6602,  // IDC_COLOUROPT_STATIC
	NppPrefCtrlPrintRadioWYSIWYG       = 6603,  // IDC_RADIO_WYSIWYG
	NppPrefCtrlPrintRadioInvert        = 6604,  // IDC_RADIO_INVERT
	NppPrefCtrlPrintRadioBW            = 6605,  // IDC_RADIO_BW
	NppPrefCtrlPrintRadioNoBg          = 6606,  // IDC_RADIO_NOBG
	NppPrefCtrlPrintMarginGroup        = 6607,  // IDC_MARGESETTINGS_STATIC
	NppPrefCtrlPrintEditMarginLeft     = 6608,  // IDC_EDIT_ML
	NppPrefCtrlPrintEditMarginTop      = 6609,  // IDC_EDIT_MT
	NppPrefCtrlPrintEditMarginRight    = 6610,  // IDC_EDIT_MR
	NppPrefCtrlPrintEditMarginBottom   = 6611,  // IDC_EDIT_MB
	NppPrefCtrlPrintMarginLeftLabel    = 6612,  // IDC_ML_STATIC
	NppPrefCtrlPrintMarginTopLabel     = 6613,  // IDC_MT_STATIC
	NppPrefCtrlPrintMarginRightLabel   = 6614,  // IDC_MR_STATIC
	NppPrefCtrlPrintMarginBottomLabel  = 6615,  // IDC_MB_STATIC
	NppPrefCtrlPrintFormFeedPageBreak  = 6616,  // IDC_CHECK_PRINTFORMFEED
	NppPrefCtrlPrintEditHeaderLeft     = 6701,  // IDC_EDIT_HLEFT
	NppPrefCtrlPrintEditHeaderMiddle   = 6702,  // IDC_EDIT_HMIDDLE
	NppPrefCtrlPrintEditHeaderRight    = 6703,  // IDC_EDIT_HRIGHT
	NppPrefCtrlPrintComboHeaderFontName = 6704, // IDC_COMBO_HFONTNAME
	NppPrefCtrlPrintComboHeaderFontSize = 6705, // IDC_COMBO_HFONTSIZE
	NppPrefCtrlPrintCheckHeaderBold    = 6706,  // IDC_CHECK_HBOLD
	NppPrefCtrlPrintCheckHeaderItalic  = 6707,  // IDC_CHECK_HITALIC
	NppPrefCtrlPrintHeaderGroup        = 6708,  // IDC_HGB_STATIC
	NppPrefCtrlPrintHeaderLeftLabel    = 6709,  // IDC_HL_STATIC
	NppPrefCtrlPrintHeaderMiddleLabel  = 6710,  // IDC_HM_STATIC
	NppPrefCtrlPrintHeaderRightLabel   = 6711,  // IDC_HR_STATIC
	NppPrefCtrlPrintEditFooterLeft     = 6712,  // IDC_EDIT_FLEFT
	NppPrefCtrlPrintEditFooterMiddle   = 6713,  // IDC_EDIT_FMIDDLE
	NppPrefCtrlPrintEditFooterRight    = 6714,  // IDC_EDIT_FRIGHT
	NppPrefCtrlPrintComboFooterFontName = 6715, // IDC_COMBO_FFONTNAME
	NppPrefCtrlPrintComboFooterFontSize = 6716, // IDC_COMBO_FFONTSIZE
	NppPrefCtrlPrintCheckFooterBold    = 6717,  // IDC_CHECK_FBOLD
	NppPrefCtrlPrintCheckFooterItalic  = 6718,  // IDC_CHECK_FITALIC
	NppPrefCtrlPrintFooterGroup        = 6719,  // IDC_FGB_STATIC
	NppPrefCtrlPrintFooterLeftLabel    = 6720,  // IDC_FL_STATIC
	NppPrefCtrlPrintFooterMiddleLabel  = 6721,  // IDC_FM_STATIC
	NppPrefCtrlPrintFooterRightLabel   = 6722,  // IDC_FR_STATIC
	NppPrefCtrlPrintAddVariableButton  = 6723,  // IDC_BUTTON_ADDVAR
	NppPrefCtrlPrintComboVariableList  = 6724,  // IDC_COMBO_VARLIST
	NppPrefCtrlPrintVariableLabel      = 6725,  // IDC_VAR_STATIC
	NppPrefCtrlPrintViewPanel          = 6726,  // IDC_EDIT_VIEWPANEL
	NppPrefCtrlPrintWhichPartLabel     = 6727,  // IDC_WHICHPART_STATIC
	NppPrefCtrlPrintHeaderFooterGroup  = 6728,  // IDC_HEADERFPPTER_GR_STATIC

	// IDD_PREFERENCE_SUB_BACKUP (rc:455-480, Phase 57).
	NppPrefCtrlCheckRememberSession    = 6309,  // IDC_CHECK_REMEMBERSESSION
	NppPrefCtrlRadioBackupNone         = 6315,  // IDC_RADIO_BKNONE
	NppPrefCtrlRadioBackupSimple       = 6316,  // IDC_RADIO_BKSIMPLE
	NppPrefCtrlRadioBackupVerbose      = 6317,  // IDC_RADIO_BKVERBOSE
	NppPrefCtrlBackupOnSaveGroup       = 6801,  // IDC_BACKUPDIR_GRP_STATIC
	NppPrefCtrlBackupDirGroup          = 6802,  // IDC_BACKUPDIR_USERCUSTOMDIR_GRPSTATIC
	NppPrefCtrlBackupDirLabel          = 6803,  // IDD_BACKUPDIR_STATIC
	NppPrefCtrlCheckBackupDir          = 6804,  // IDC_BACKUPDIR_CHECK
	NppPrefCtrlEditBackupDir           = 6805,  // IDC_BACKUPDIR_EDIT
	NppPrefCtrlBackupDirBrowseButton   = 6806,  // IDD_BACKUPDIR_BROWSE_BUTTON
	NppPrefCtrlSnapshotGroup           = 6817,  // IDC_BACKUPDIR_RESTORESESSION_GRP_STATIC
	NppPrefCtrlCheckSnapshot           = 6818,  // IDC_BACKUPDIR_RESTORESESSION_CHECK
	NppPrefCtrlSnapshotEveryLabel      = 6819,  // IDD_BACKUPDIR_RESTORESESSION_STATIC1
	NppPrefCtrlEditSnapshotTiming      = 6820,  // IDC_BACKUPDIR_RESTORESESSION_EDIT
	NppPrefCtrlSnapshotSecondsLabel    = 6821,  // IDD_BACKUPDIR_RESTORESESSION_STATIC2
	NppPrefCtrlBackupPathLabel         = 6822,  // IDD_BACKUPDIR_RESTORESESSION_PATHLABEL_STATIC
	NppPrefCtrlStaticBackupPath        = 6823,  // IDD_BACKUPDIR_RESTORESESSION_PATH_EDIT
	NppPrefCtrlCheckKeepAbsentFiles    = 6825,  // IDC_CHECK_KEEPABSENTFILESINSESSION

	// IDD_PREFERENCE_SUB_AUTOCOMPLETION (rc:482-523, Phase 57).
	NppPrefCtrlAutocGroup              = 6807,  // IDD_AUTOC_GRPSTATIC
	NppPrefCtrlCheckAutocEnable        = 6808,  // IDD_AUTOC_ENABLECHECK
	NppPrefCtrlRadioAutocFunc          = 6809,  // IDD_AUTOC_FUNCRADIO
	NppPrefCtrlRadioAutocWord          = 6810,  // IDD_AUTOC_WORDRADIO
	NppPrefCtrlAutocFromLabel          = 6811,  // IDD_AUTOC_STATIC_FROM
	NppPrefCtrlAutocFromLenLabel       = 6812,  // IDD_AUTOC_STATIC_N
	NppPrefCtrlAutocCharLabel          = 6813,  // IDD_AUTOC_STATIC_CHAR
	NppPrefCtrlCheckFuncParams         = 6815,  // IDD_FUNC_CHECK
	NppPrefCtrlRadioAutocBoth          = 6816,  // IDD_AUTOC_BOTHRADIO
	NppPrefCtrlCheckAutocIgnoreNumbers = 6824,  // IDD_AUTOC_IGNORENUMBERS
	NppPrefCtrlAutocInsertGroup        = 6851,  // IDD_AUTOCINSERT_GRPSTATIC
	NppPrefCtrlCheckAutoInsertParen    = 6852,  // IDD_AUTOCPARENTHESES_CHECK
	NppPrefCtrlCheckAutoInsertBracket  = 6853,  // IDD_AUTOCBRACKET_CHECK
	NppPrefCtrlCheckAutoInsertCurly    = 6854,  // IDD_AUTOCCURLYBRACKET_CHECK
	NppPrefCtrlCheckAutoInsertDQuote   = 6855,  // IDD_AUTOC_DOUBLEQUOTESCHECK
	NppPrefCtrlCheckAutoInsertQuote    = 6856,  // IDD_AUTOC_QUOTESCHECK
	NppPrefCtrlCheckAutoInsertTag      = 6857,  // IDD_AUTOCTAG_CHECK
	NppPrefCtrlMatchedPairOpenLabel    = 6858,  // IDC_MACHEDPAIROPEN_STATIC
	NppPrefCtrlMatchedPairCloseLabel   = 6859,  // IDC_MACHEDPAIRCLOSE_STATIC
	NppPrefCtrlMatchedPair1Label       = 6860,  // IDC_MACHEDPAIR_STATIC1
	NppPrefCtrlMatchedPairOpenEdit1    = 6861,  // IDC_MACHEDPAIROPEN_EDIT1
	NppPrefCtrlMatchedPairCloseEdit1   = 6862,  // IDC_MACHEDPAIRCLOSE_EDIT1
	NppPrefCtrlMatchedPair2Label       = 6863,  // IDC_MACHEDPAIR_STATIC2
	NppPrefCtrlMatchedPairOpenEdit2    = 6864,  // IDC_MACHEDPAIROPEN_EDIT2
	NppPrefCtrlMatchedPairCloseEdit2   = 6865,  // IDC_MACHEDPAIRCLOSE_EDIT2
	NppPrefCtrlMatchedPair3Label       = 6866,  // IDC_MACHEDPAIR_STATIC3
	NppPrefCtrlMatchedPairOpenEdit3    = 6867,  // IDC_MACHEDPAIROPEN_EDIT3
	NppPrefCtrlMatchedPairCloseEdit3   = 6868,  // IDC_MACHEDPAIRCLOSE_EDIT3
	NppPrefCtrlAutocInsertKeyGroup     = 6869,  // IDD_AUTOC_USEKEY_GRP_STATIC
	NppPrefCtrlCheckAutocUseTab        = 6870,  // IDD_AUTOC_USETAB
	NppPrefCtrlCheckAutocUseEnter      = 6871,  // IDD_AUTOC_USEENTER
	NppPrefCtrlCheckAutocBrief         = 6872,  // IDD_AUTOC_BRIEF_CHECK
	NppPrefCtrlSliderAutocFromLen      = 6873,  // IDC_AUTOC_CHAR_SLIDER
	NppPrefCtrlAutocSliderMinLabel     = 6874,  // IDD_AUTOC_SLIDER_MIN_STATIC
	NppPrefCtrlAutocSliderMaxLabel     = 6875,  // IDD_AUTOC_SLIDER_MAX_STATIC

	// IDD_PREFERENCE_SUB_DELIMITER (rc:557-577, Phase 57).
	NppPrefCtrlWordCharListGroup       = 6161,  // IDC_WORDCHARLIST_GB_STATIC
	NppPrefCtrlRadioWordCharDefault    = 6162,  // IDC_RADIO_WORDCHAR_DEFAULT
	NppPrefCtrlRadioWordCharCustom     = 6163,  // IDC_RADIO_WORDCHAR_CUSTOM
	NppPrefCtrlEditWordCharCustom      = 6164,  // IDC_WORDCHAR_CUSTOM_EDIT
	NppPrefCtrlWordCharQuestionTip     = 6165,  // IDD_WORDCHAR_QUESTION_BUTTON
	NppPrefCtrlWordCharWarningLabel    = 6166,  // IDD_STATIC_WORDCHAR_WARNING
	NppPrefCtrlDelimiterGroup          = 6251,  // IDC_DELIMITERSETTINGS_GB_STATIC
	NppPrefCtrlDelimiterOpenLabel      = 6252,  // IDD_STATIC_OPENDELIMITER
	NppPrefCtrlEditDelimiterOpen       = 6253,  // IDC_EDIT_OPENDELIMITER
	NppPrefCtrlEditDelimiterClose      = 6254,  // IDC_EDIT_CLOSEDELIMITER
	NppPrefCtrlDelimiterCloseLabel     = 6255,  // IDD_STATIC_CLOSEDELIMITER
	NppPrefCtrlCheckDelimiterMultiLine = 6256,  // IDD_SEVERALLINEMODEON_CHECK
	NppPrefCtrlDelimiterBlablaLabel    = 6257,  // IDD_STATIC_BLABLA
	NppPrefCtrlDelimiterBlabla2ndLabel = 6258,  // IDD_STATIC_BLABLA2NDLINE

	// IDD_PREFERENCE_SUB_SEARCHING (rc:432-456, Phase 58).
	NppPrefCtrlCheckMonospacedFontFind = 6902,  // IDC_CHECK_MONOSPACEDFONT_FINDDLG
	NppPrefCtrlCheckFindDlgAlwaysVis   = 6903,  // IDC_CHECK_FINDDLG_ALWAYS_VISIBLE
	NppPrefCtrlCheckShowOncePerFound   = 6906,  // IDC_CHECK_SHOWONCEPERFOUNDLINE
	NppPrefCtrlFillFindFieldGroup      = 6907,  // IDD_FILL_FIND_FIELD_GRP_STATIC
	NppPrefCtrlCheckFillFindWithSel    = 6908,  // IDC_CHECK_FILL_FIND_FIELD_WITH_SELECTED
	NppPrefCtrlCheckFillFindSelectCaret = 6909, // IDC_CHECK_FILL_FIND_FIELD_SELECT_CARET
	NppPrefCtrlInSelThreshLabel        = 6910,  // IDC_INSELECTION_THRESHOLD_STATIC
	NppPrefCtrlInSelThreshEdit         = 6911,  // IDC_INSELECTION_THRESHOLD_EDIT
	NppPrefCtrlInSelThreshTip          = 6912,  // IDC_INSELECTION_THRESH_QUESTION_BUTTON
	NppPrefCtrlCheckFillDirFieldActive = 6913,  // IDC_CHECK_FILL_DIR_FIELD_FROM_ACTIVE_DOC
	NppPrefCtrlFillFindWhatTip         = 6914,  // IDC_FILLFINDWHAT_THRESH_QUESTION_BUTTON
	NppPrefCtrlFillFindWhatEdit        = 6915,  // IDC_FILLFINDWHAT_THRESHOLD_EDIT
	NppPrefCtrlFillFindWhatLabel       = 6916,  // IDC_FILLFINDWHAT_THRESHOLD_STATIC
	NppPrefCtrlCheckFifIgnoreOpened    = 6917,  // IDC_CHECK_FIF_IGNOREOPENEDFILES

	// IDD_PREFERENCE_SUB_MULTIINSTANCE (rc:525-556, Phase 58).
	NppPrefCtrlMultiInstGroup          = 6151,  // IDC_MULTIINST_GB_STATIC
	NppPrefCtrlRadioSessionInInst      = 6152,  // IDC_SESSIONININST_RADIO
	NppPrefCtrlRadioMultiInst          = 6153,  // IDC_MULTIINST_RADIO
	NppPrefCtrlRadioMonoInst           = 6154,  // IDC_MONOINST_RADIO
	NppPrefCtrlMultiInstRestartNote    = 6155,  // IDD_STATIC_RESTARTNOTE
	NppPrefCtrlPanelStateDescLabel     = 6182,  // IDD_STATIC_PANELSTATE_DESCRIPTION
	NppPrefCtrlCheckKeepClipboardHist  = 6183,  // IDC_CHECK_CLIPBOARDHISTORY
	NppPrefCtrlCheckKeepDocList        = 6184,  // IDC_CHECK_DOCLIST
	NppPrefCtrlCheckKeepCharPanel      = 6185,  // IDC_CHECK_CHARPANEL
	NppPrefCtrlCheckKeepFileBrowser    = 6186,  // IDC_CHECK_FILEBROWSER
	NppPrefCtrlCheckKeepProjectPanel   = 6187,  // IDC_CHECK_PROJECTPANEL
	NppPrefCtrlCheckKeepDocMap         = 6188,  // IDC_CHECK_DOCMAP
	NppPrefCtrlCheckKeepFuncList       = 6189,  // IDC_CHECK_FUNCLIST
	NppPrefCtrlCheckKeepPluginPanel    = 6190,  // IDC_CHECK_PLUGINPANEL
	NppPrefCtrlDateTimeFormatGroup     = 6171,  // IDC_DATETIMEFORMAT_GB_STATIC
	NppPrefCtrlDateTimeFormatLabel     = 6172,  // IDD_DATETIMEFORMAT_STATIC
	NppPrefCtrlDateTimeFormatEdit      = 6173,  // IDC_DATETIMEFORMAT_EDIT
	NppPrefCtrlDateTimeFormatResult    = 6174,  // IDD_DATETIMEFORMAT_RESULT_STATIC
	NppPrefCtrlCheckDateTimeReverse    = 6175,  // IDD_DATETIMEFORMAT_REVERSEORDER_CHECK
	NppPrefCtrlPanelStateGroup         = 6181,  // IDC_PANEL_IGNORESESSION_GB_STATIC

	// IDD_PREFERENCE_SUB_CLOUD_LINK (rc:579-611, Phase 58).
	NppPrefCtrlCloudWarningLabel       = 6261,  // IDC_SETTINGSONCLOUD_WARNING_STATIC
	NppPrefCtrlCloudGroup              = 6262,  // IDC_SETTINGSONCLOUD_GB_STATIC
	NppPrefCtrlRadioNoCloud            = 6263,  // IDC_NOCLOUD_RADIO
	NppPrefCtrlUriSchemesLabel         = 6264,  // IDC_URISCHEMES_STATIC
	NppPrefCtrlUriSchemesEdit          = 6265,  // IDC_URISCHEMES_EDIT
	NppPrefCtrlRadioWithCloud          = 6267,  // IDC_WITHCLOUD_RADIO
	NppPrefCtrlCloudPathEdit           = 6268,  // IDC_CLOUDPATH_EDIT
	NppPrefCtrlCloudBrowseButton       = 6269,  // IDD_CLOUDPATH_BROWSE_BUTTON
	NppPrefCtrlClickableLinkGroup      = 6318,  // IDC_CLICKABLELINK_STATIC
	NppPrefCtrlCheckLinkEnable         = 6319,  // IDC_CHECK_CLICKABLELINK_ENABLE
	NppPrefCtrlCheckLinkNoUnderline    = 6320,  // IDC_CHECK_CLICKABLELINK_NOUNDERLINE
	NppPrefCtrlCheckLinkFullBox        = 6350,  // IDC_CHECK_CLICKABLELINK_FULLBOXMODE

	// IDD_PREFERENCE_SUB_MISC (rc:632-672, Phase 58).
	NppPrefCtrlCheckEnableDocSwitcher  = 6114,  // IDC_CHECK_ENABLEDOCSWITCHER
	NppPrefCtrlCheckStyleMRU           = 6117,  // IDC_CHECK_STYLEMRU
	NppPrefCtrlComboSystrayAction      = 6307,  // IDC_COMBO_SYSTRAY_ACTION_CHOICE
	NppPrefCtrlSystrayLabel            = 6308,  // IDC_SYSTRAY_STATIC
	NppPrefCtrlAutoDetectGroup         = 6312,  // IDC_FILEAUTODETECTION_STATIC
	NppPrefCtrlCheckUpdateSilently     = 6313,  // IDC_CHECK_UPDATESILENTLY
	NppPrefCtrlEditSessionExt          = 6321,  // IDC_EDIT_SESSIONFILEEXT
	NppPrefCtrlSessionExtLabel         = 6322,  // IDC_SESSIONFILEEXT_STATIC
	NppPrefCtrlDocSwitcherGroup        = 6324,  // IDC_DOCUMENTSWITCHER_STATIC
	NppPrefCtrlCheckUpdateGotoEof      = 6325,  // IDC_CHECK_UPDATEGOTOEOF
	NppPrefCtrlCheckShortTitle         = 6331,  // IDC_CHECK_SHORTTITLE
	NppPrefCtrlCheckDetectEncoding     = 6334,  // IDC_CHECK_DETECTENCODING
	NppPrefCtrlEditWorkspaceExt        = 6336,  // IDC_EDIT_WORKSPACEFILEEXT
	NppPrefCtrlWorkspaceExtLabel       = 6337,  // IDC_WORKSPACEFILEEXT_STATIC
	NppPrefCtrlDocPeekGroup            = 6344,  // IDC_DOCUMENTPEEK_STATIC
	NppPrefCtrlCheckDocPeekTab         = 6345,  // IDC_CHECK_ENABLEDOCPEEKER
	NppPrefCtrlCheckDocPeekMap         = 6346,  // IDC_CHECK_ENABLEDOCPEEKONMAP
	NppPrefCtrlComboFileUpdateChoice   = 6347,  // IDC_COMBO_FILEUPDATECHOICE
	NppPrefCtrlCheckMuteSounds         = 6360,  // IDC_CHECK_MUTE_SOUNDS
	NppPrefCtrlCheckSaveAllConfirm     = 6361,  // IDC_CHECK_SAVEALLCONFIRM
	NppPrefCtrlComboScTechnology       = 6362,  // IDC_COMBO_SC_TECHNOLOGY_CHOICE
	NppPrefCtrlScTechnologyLabel       = 6363,  // IDC_SC_TECHNOLOGY_STATIC
	NppPrefCtrlComboAutoUpdate         = 6364,  // IDC_COMBO_AUTOUPDATE
	NppPrefCtrlAutoUpdateLabel         = 6365,  // IDC_AUTOUPDATE_STATIC
	NppPrefCtrlCheckSymlinkFaw         = 6366,  // IDC_CHECK_ALOOWSIMLINKFAW

	// IDD_PREFERENCE_SUB_PERFORMANCE (rc:613-630, Phase 58).
	NppPrefCtrlPerfGroup               = 7141,  // IDC_GROUPSTATIC_PERFORMANCE_RESTRICTION
	NppPrefCtrlPerfTip                 = 7142,  // IDD_PERFORMANCE_TIP_QUESTION_BUTTON
	NppPrefCtrlCheckPerfEnable         = 7143,  // IDC_CHECK_PERFORMANCE_ENABLE
	NppPrefCtrlPerfFilesizeLabel       = 7144,  // IDC_STATIC_PERFORMANCE_FILESIZE
	NppPrefCtrlPerfFilesizeEdit        = 7145,  // IDC_EDIT_PERFORMANCE_FILESIZE
	NppPrefCtrlPerfMbLabel             = 7146,  // IDC_STATIC_PERFORMANCE_MB
	NppPrefCtrlCheckPerfBraceMatch     = 7147,  // IDC_CHECK_PERFORMANCE_ALLOWBRACEMATCH
	NppPrefCtrlCheckPerfAutoCompletion = 7148,  // IDC_CHECK_PERFORMANCE_ALLOWAUTOCOMPLETION
	NppPrefCtrlCheckPerfSmartHilite    = 7149,  // IDC_CHECK_PERFORMANCE_ALLOWSMARTHILITE
	NppPrefCtrlCheckPerfWordWrap       = 7150,  // IDC_CHECK_PERFORMANCE_DEACTIVATEWORDWRAP
	NppPrefCtrlCheckPerfClickableLink  = 7151,  // IDC_CHECK_PERFORMANCE_ALLOWCLICKABLELINK
	NppPrefCtrlCheckPerfSuppress2GB    = 7152   // IDC_CHECK_PERFORMANCE_SUPPRESS2GBWARNING
};

// WordStyleDlg.cpp:1062-1087 (the preferencesSectionPage enum the "Go to
// settings" link returns) — the same order as the _wVector push_backs, which is
// the category list's order.
typedef NS_ENUM(NSInteger, NppPreferencePageId) {
	NppPrefPageGeneral = 0,
	NppPrefPageToolbar,
	NppPrefPageTabbar,
	NppPrefPageEdit1,
	NppPrefPageEdit2,
	NppPrefPageDarkMode,
	NppPrefPageMargins,
	NppPrefPageNewDocument,
	NppPrefPageDefaultDirectory,
	NppPrefPageRecentFileHistory,
	NppPrefPageFileAssociation,
	NppPrefPageLanguage,
	NppPrefPageIndentation,
	NppPrefPageHighlighting,
	NppPrefPagePrint,
	NppPrefPageSearching,
	NppPrefPageBackup,
	NppPrefPageAutoCompletion,
	NppPrefPageMultiInstance,
	NppPrefPageDelimiter,
	NppPrefPagePerformance,
	NppPrefPageCloudAndLink,
	NppPrefPageSearchEngine,
	NppPrefPageMisc,
	NppPrefPageCount,
};

@class NppCommandDispatcher;

@class NppPageListBox;

@protocol NppPageListBoxDelegate <NSObject>
// LBN_SELCHANGE (i is the new LB_GETCURSEL).
- (void)pageListBox:(NppPageListBox *)box selectionChanged:(NSInteger)i;
@optional
// LBN_DBLCLK (only fired on a real row, never on the empty area below them —
// the reference guards that with LB_GETCURSEL != -1, regExtDlg.cpp:148).
- (void)pageListBox:(NppPageListBox *)box doubleClickedRow:(NSInteger)i;
@end

@interface NppPageListBox : NSScrollView <NSTableViewDataSource, NSTableViewDelegate>
@property (nonatomic, weak) id<NppPageListBoxDelegate> listDelegate;
@property (nonatomic, strong, readonly) NSTableView *table;
// EnableWindow on the list box. The reference's File Association page disables
// all three when the process is not elevated (regExtDlg.cpp:89-91); Wine paints
// a disabled list box with the dialog's own fill and the disabled text ink.
@property (nonatomic) BOOL listBoxEnabled;
// LB_GETCOUNT
- (NSInteger)itemCount;
// LB_ADDSTRING (appends; the port's list is never CBS_SORT — a Win32 LISTBOX
// without LBS_SORT keeps insertion order, which all five of these are).
- (NSInteger)addString:(NSString *)s;
// LB_DELETESTRING
- (void)deleteStringAtIndex:(NSInteger)i;
// LB_RESETCONTENT
- (void)resetContent;
// LB_GETTEXT / LB_SETITEMDATA / LB_GETITEMDATA (the item data rides alongside
// the string in insertion order, which is what the reference stores in the
// listbox's own item data slot).
- (NSString *)stringAtIndex:(NSInteger)i;
- (void)setItemData:(nullable id)data atIndex:(NSInteger)i;
- (nullable id)itemDataAtIndex:(NSInteger)i;
// LB_FINDSTRINGEXACT — the first exact match from startIndex onward, wrapping
// like the API; -1 (LB_ERR) when the string is not in the list.
- (NSInteger)findStringExact:(NSString *)s fromIndex:(NSInteger)startIndex;
// LB_GETCURSEL / LB_SETCURSEL. The setter sends no notification, and -1 clears
// the selection (the reference's WPARAM(-1) form).
- (NSInteger)curSel;
- (void)setCurSel:(NSInteger)i;
// LB_SETCURSEL followed by a visible-row scroll, for the pages that must show
// what they just selected (the Language page's move buttons).
- (void)setCurSelVisible:(NSInteger)i;
@end

// ---------------------------------------------------------------------------
// NppFileAssociationStore — Phase 56, the File Association page's registry
//
// regExtDlg.cpp's five registry helpers (isExtRegistryKeyExist / addExt /
// deleteExts / getDefSupportedExts / getRegisteredExts, :314-461) read and
// write HKCR\<ext> with a "Notepad++_backup" copy of the previous handler.
// Windows' HKCR is the extension→application association table itself, and
// macOS' equivalent table is Launch Services, so the Tier-2 mapping is:
//
//   REG_GET_VALUE (the current handler)  -> -[NSWorkspace URLForApplicationToOpenURL:]
//   RegCreateKey/SetValue (take it over) -> -[NSWorkspace setDefaultApplicationAtURL:
//                                             toOpenContentTypeOfFileAtURL:…]
//   the "Notepad++_backup" key           -> _previousHandlers, the handler
//                                            recorded before the first takeover
//   deleteExts (remove our key)          -> give the recorded handler back; when
//                                            nothing was recorded the reference
//                                            deletes its own key and leaves
//                                            nothing, which on macOS has no
//                                            counterpart (Launch Services always
//                                            has a handler), so the write is a
//                                            documented no-op that reports
//                                            success.
//
// LSSetDefaultRoleHandlerForContentType is deliberately *not* used: it is
// marked API_TO_BE_DEPRECATED, which would break this port's zero-warning
// build. The NSWorkspace method above is its replacement.
//
// The store is injectable (the page asks the shared instance, the self-tests
// make their own with writes disabled) so a test run never touches the user's
// real default-application settings.
// ---------------------------------------------------------------------------
@interface NppFileAssociationStore : NSObject
+ (instancetype)sharedStore;

// Notepad++'s own HKCR value name in the reference ("Notepad++") is the app the
// associations point at; here it is the port's bundle identifier.
@property (nonatomic, copy) NSString *applicationBundleId;

// When YES every write is refused — the self-tests' guard.
@property (nonatomic) BOOL writesDisabled;

// The recorded "Notepad++_backup" counterparts, extension -> bundle id.
@property (nonatomic, strong, readonly) NSMutableDictionary *previousHandlers;

// isExtRegistryKeyExist (regExtDlg.cpp:314-337) — does this extension currently
// open in this application?
- (BOOL)isExtension:(NSString *)extension handledByThisApplication:(NSString *)bundleId;

// Phase 101 — the handler's bundle URL, for a caller that has to say who the current
// handler IS rather than only whether it is this app. The first-run offer needs the
// display name to put in its own sentence ("Keep using TextEdit"), and the bundle
// identifier alone would make the dialog say com.apple.TextEdit.
- (nullable NSURL *)handlerURLForExtension:(NSString *)extension;

// getRegisteredExts (:417-461) — the reference walks HKCR's whole sub-key tree
// and keeps the ones pointing at Notepad++. The port has no way to enumerate
// Launch Services, so it probes the extensions the page could register: the
// defExtArray union, which is the same set the UI is able to show.
- (NSArray<NSString *> *)registeredExtensionsIn:(NSArray<NSString *> *)candidates;

// addExt (:339-379) — record the current handler, then point the extension at
// this application.
//
// Phase 101 — the synchronous pair must not be called from the main thread once
// writes are enabled: for a type that needs the person's consent the system answers
// only after its own dialog is answered (NSWorkspace.h:140), so waiting for it on the
// main thread would freeze the app with that dialog on screen. On the main thread the
// synchronous pair logs why it declined and returns NO; UI callers use the completion
// pair, which reports the same answer when it is really known.
- (BOOL)registerExtension:(NSString *)extension;

// deleteExts (:381-408) — hand the extension back to the recorded handler.
- (BOOL)unregisterExtension:(NSString *)extension;

// The same two writes, reported when Launch Services answers. The completion runs on
// the main queue, and YES means the read-back after the write names this application —
// not merely that the request was accepted.
- (void)registerExtension:(NSString *)extension completion:(void (^_Nullable)(BOOL applied))completion;
- (void)unregisterExtension:(NSString *)extension completion:(void (^_Nullable)(BOOL applied))completion;
@end

// One page: the DlgInfo record (ControlsTab.h:28-35) — the child window plus
// its list title (_name) and its internalName.
@interface NppPreferencePage : NSView

@property (nonatomic, copy, readonly) NSString *displayName;    // DlgInfo::_name
@property (nonatomic, copy, readonly) NSString *internalName;   // DlgInfo::_internalName

// The page's WM_INITDIALOG — reads NppParameters live, the reference's whole
// "load settings" step (there is no page refresh/apply contract: the pages are
// immediate-apply). Runs once, when the page is created with the shell, never
// on re-show, like the reference's child dialogs.
- (void)loadSettings;

// Phase 55 — the page's NPPM_INTERNAL_REFRESHDARKMODE half that the shell
// forwards (preferenceDlg.cpp:389-447: autoThemeChildControls + the tooltip
// pass). The port's version re-inks every label the builders created from the
// dark-mode palette and redraws the page.
- (void)refreshDarkMode;

// GetDlgItem(page, ctrlID) — the goToSection deep-link target (cpp:214-229).
// nil is the reference's NULL: SetFocus(NULL) does nothing and the balloon's
// ControlInfoTip::init fails, so nothing shows (cpp:222-224).
- (nullable NSView *)controlForId:(NSInteger)ctrlID;
@end

// The shell. One instance for the app lifetime — the reference's PreferenceDlg
// _preference member (Notepad_plus.h:364, init Notepad_plus.cpp:366).
@interface NppPreferenceDialog : NSObject <NSWindowDelegate>

// The main-window seam: the reference's ::SendMessage(::GetParent(_hParent), …)
// targets — NPPM_HIDESTATUSBAR (NppBigSwitch.cpp:3533-3548), NPPM_HIDEMENU
// (:3511-3527) and NPPM_INTERNAL_HIDEMENURIGHTSHORTCUTS (:4447-4470). The
// AppDelegate installs all three.
@property (nonatomic, copy, nullable) void (^statusBarHideHandler)(BOOL hide);
@property (nonatomic, copy, nullable) void (^menuBarHideHandler)(BOOL hide);
@property (nonatomic, copy, nullable) void (^menuRightShortcutsHideHandler)(BOOL hide);
// Phase 53 — the Preferences ▸ Toolbar page's main-window messages
// (preferenceDlg.cpp:1170-1382): the "Hide" check sends NPPM_HIDETOOLBAR
// (NppBigSwitch.cpp:3497-3504); the five icon-set radios send
// NPPM_INTERNAL_TOOLBARREDUCE / ENLARGE / REDUCESET2 / ENLARGESET2 /
// STANDARD (NppBigSwitch.cpp:4224-4278); the Colorization / Color choice /
// colour-picker paths re-send the CURRENT set's message with wParam=TRUE
// (ToolbarSubDlg::getToolbarIconSetMsg, preferenceDlg.cpp:683-720). The
// icon-set argument carries the NppToolbarStatusType value.
@property (nonatomic, copy, nullable) void (^toolbarHideHandler)(BOOL hide);
@property (nonatomic, copy, nullable) void (^toolbarIconSetHandler)(NSInteger iconSet, BOOL force);

// Phase 53 — the Preferences ▸ Tab Bar page's main-window messages
// (preferenceDlg.cpp:1385-1773). The page writes _tabStatus itself, exactly
// like the reference page does; the blocks are the messages that ride with
// those writes: WM_SIZE for Hide/Vertical/Multi-line, the owner-draw/refresh
// group for the button and metric toggles, unPinnedForAllBuffers when the
// pin feature goes off, and NPPM_INTERNAL_SETTING_TABCOMPACTLABELLEN.
@property (nonatomic, copy, nullable) void (^tabBarGeometryHandler)(void);
@property (nonatomic, copy, nullable) void (^tabBarButtonsHandler)(void);
@property (nonatomic, copy, nullable) void (^tabBarRedrawHandler)(void);
@property (nonatomic, copy, nullable) void (^tabBarPinOffHandler)(void);
@property (nonatomic, copy, nullable) void (^tabBarCompactLabelHandler)(void);

// Phase 56 — the Default Directory, Recent Files History, Language, Indentation
// and Highlighting pages' main-window messages (preferenceDlg.cpp:4023-4064,
// :4176/:4206/:4244/:4260/:4274, :4515/:4583/:4606/:4626, :5116-5203 and
// regExtDlg.cpp). Each block is one NppBigSwitch.cpp handler; the pages write
// the NppParameters field first, exactly like the reference pages do.
//
//   workingDirRefreshHandler     NPPM_INTERNAL_REFRESHWORKDIR   (:4094-4101)
//   historySizeHandler           NPPM_INTERNAL_SETTING_HISTORY_SIZE (:3885-3889)
//   recentFileListUpdateHandler  NPPM_INTERNAL_RECENTFILELIST_UPDATE (:3957-3961)
//   recentFileListSwitchHandler  NPPM_INTERNAL_RECENTFILELIST_SWITCH (:3963-3968)
//   tabSettingsHandler           NPPM_INTERNAL_SET_TAB_SETTINGS  (:3951-3955)
//   clearIndicatorHandler        NPPM_INTERNAL_CLEARINDICATOR    (:3572-3576)
//   clearIndicatorTagMatchHandler  NPPM_INTERNAL_CLEARINDICATORTAGMATCH (:3578-3583)
//   clearIndicatorTagAttrHandler   NPPM_INTERNAL_CLEARINDICATORTAGATTR  (:3585-3589)
//   sqlBackslashEscapeHandler    NPPM_INTERNAL_SQLBACKSLASHESCAPE (:4472-4502)
//   languageMenuHandler          the Language page's menu surgery
//                                (preferenceDlg.cpp:5003-5036: NPPM_INTERNAL_GETMENU
//                                + DeleteMenu/InsertMenu + DrawMenuBar). The port's
//                                Language menu is model-driven, so the block drops
//                                the cached menu; the rebuild re-reads
//                                _excludedLangList, which the page has just
//                                updated (Tier-2, docs/PLATFORM_MAPPING.md).
@property (nonatomic, copy, nullable) void (^workingDirRefreshHandler)(void);
@property (nonatomic, copy, nullable) void (^historySizeHandler)(void);
@property (nonatomic, copy, nullable) void (^recentFileListUpdateHandler)(void);
@property (nonatomic, copy, nullable) void (^recentFileListSwitchHandler)(void);
@property (nonatomic, copy, nullable) void (^tabSettingsHandler)(void);
@property (nonatomic, copy, nullable) void (^clearIndicatorHandler)(void);
@property (nonatomic, copy, nullable) void (^clearIndicatorTagMatchHandler)(void);
@property (nonatomic, copy, nullable) void (^clearIndicatorTagAttrHandler)(void);
@property (nonatomic, copy, nullable) void (^sqlBackslashEscapeHandler)(void);
@property (nonatomic, copy, nullable) void (^languageMenuHandler)(void);

// Phase 57 — the Backup and Delimiter pages' two main-window messages. Every
// other control on these four pages is a pure NppParameters write: the print
// settings are consumed by the printing engine (a later phase), the backup on
// save reads _backup/_useDir/_backupDir from the model on every save, and the
// auto-completion engine re-reads its NppGUI fields on each character
// (NppAutoCompletion.cpp:1168-1196), exactly like the reference's
// AutoCompletion::update does.
//
//   snapshotBackupHandler      NPPM_INTERNAL_ENABLESNAPSHOT (:1836-1841) —
//                              launchDocumentBackupTask (Notepad_plus.cpp:
//                              8980-8985). Tier-2: the port's GCD timer
//                              (AppDelegate _startSnapshotBackupTimer) is the
//                              backupDocument thread, and its tick now carries
//                              the loop's own isSnapshotMode() test, so a
//                              checked box re-arms the timer while an unchecked
//                              one lets the next tick stop it.
//   wordCharsHandler           NPPM_INTERNAL_SETWORDCHARS (:2090-2095) —
//                              _mainEditView.setWordChars() +
//                              _subEditView.setWordChars().
@property (nonatomic, copy, nullable) void (^snapshotBackupHandler)(void);
@property (nonatomic, copy, nullable) void (^wordCharsHandler)(void);
// Phase 58 — NPPM_INTERNAL_UPDATETITLEBAR (NppBigSwitch.cpp:3605-3608): the
// MISC page's "Short title bar" checkbox re-runs setTitle() immediately.
@property (nonatomic, copy, nullable) void (^titleBarUpdateHandler)(void);

@property (nonatomic, weak, nullable) NppCommandDispatcher *dispatcher;

@property (nonatomic, readonly, strong, nullable) NSWindow *window;   // _hSelf
@property (nonatomic, readonly) BOOL isCreated;                       // h:396
@property (nonatomic, readonly) BOOL isWindowVisible;
@property (nonatomic, readonly) NSArray<NppPreferencePage *> *pages;  // _wVector

// preferenceDlg.h:396-405 — create + centre on the first call only, then show.
- (void)doDialog;
// Window::display (Window.h:39-41) — ShowWindow / the close box's IDCANCEL.
- (void)display:(BOOL)shouldDisplay;
// cpp:642-666 — including the reference's omission of _cloudAndLinkSubDlg and
// _searchEngineSubDlg (the last two entries it destroys are Performance's).
- (void)destroy;

// h:409-411 — LB_GETCURSEL.
- (NSInteger)getListSelectedIndex;
// LB_GETTEXT — the list's own row text, which renameDialogTitle changes while
// DlgInfo::_name stays put (cpp:597-601). nil is the reference's failed read.
- (nullable NSString *)listTitleAtIndex:(NSInteger)row;
// LBN_SELCHANGE (cpp:523-527) — the row the *user* picked: the notification
// runs, so the page swaps on its own, with no showDialogByIndex call. The port's
// seam for a clicked row, mirroring the reference's listbox notification (the
// programmatic paths above are deliberately silent, like LB_SETCURSEL and
// LB_SELECTSTRING).
- (void)selectListRowFromClick:(NSInteger)row;
// cpp:574-587 — the LB_GETTEXT + LB_SELECTSTRING dance (and its >255-character
// bail). Sends no selection notification, like LB_SELECTSTRING.
- (BOOL)setListSelection:(NSUInteger)currentSel;
// cpp:560-572 — matches the *internal* names (L"SearchEngine", L"MISC", …), which
// are the DlgInfo third argument, not the list's titles.
- (NSInteger)getIndexFromName:(NSString *)name;
// cpp:622-630 — showDialogByIndex, then setListSelection.
- (void)showDialogByName:(NSString *)name;
// cpp:632-640 — hide every page, show one.
- (void)showDialogByIndex:(NSUInteger)index;

// NPPM_INTERNAL_SETTOOLICONSSET (cpp:449-487) — the Dark Mode page's three top
// radios send this with the NEW enable flag: the Toolbar page takes the other
// theme's stored icon-set defaults as the live state and re-checks its radios.
- (void)setToolbarIconSetForDarkMode:(BOOL)useDark;

// NPPM_INTERNAL_REFRESHDARKMODE (cpp:389-447) — the shell's own repaint plus
// every page's. The dark-mode notification observer calls it (the reference's
// ::SendMessage(NPPM_INTERNAL_REFRESHDARKMODE) from the main window's fan-out).
- (void)refreshDarkMode;

// NppBigSwitch.cpp:379-383 — the OS appearance flipped while "Follow Windows"
// is chosen and the dialog is OPEN: the main window sends the Dark Mode page a
// WM_COMMAND for IDC_RADIO_DARKMODE_DARKMODE (NOT the FOLLOWWINDOWS id, which
// would re-run NppDarkMode::handleSettingChange — the caller has just run it).
// The page re-derives everything from its live radio states, which is exactly
// what the reference's case body does.
- (void)darkModePageReapplyTopRadio;

// Phase 55 self-test seams — the Dark Mode page's twelve custom-colour pickers
// (IDC_DARKMODE_CUSTOMIZED_COLORn, palette order) and their label ink.
- (COLORREF)darkModePickerColourAtIndex:(NSInteger)index;
- (BOOL)darkModePickerIsEnabledAtIndex:(NSInteger)index;
- (nullable NSColor *)darkModeLabelInkAtIndex:(NSInteger)index;
- (void)darkModePickColour:(COLORREF)colour atSlot:(NSInteger)slotIndex;
// cpp:589-620 — the LB_DELETESTRING + LB_INSERTSTRING rename (which, like the
// reference, leaves DlgInfo::_name itself untouched).
- (BOOL)renameDialogTitle:(NSString *)internalName newName:(NSString *)newName;
// cpp:206-232 — select, show, grab focus, focus the control, pop the balloon.
- (BOOL)goToSection:(NSInteger)iPage ctrlID:(NSInteger)ctrlID;

// The GetDlgItem(page, ctrlID) pair of the deep link, for the port's tests.
- (nullable NSView *)controlForPage:(NSInteger)pageIndex controlId:(NSInteger)ctrlID;
@end

// The defExtArray dimensions, named (regExtDlg.cpp:27-29). Both bounds are named
// because Phase 70 found what one bare number does: the table was declared
// [10][18], taking 18 from extNameMax (the per-name buffer) instead of nbExtMax
// (the columns of one group), and the two longest groups were silently cut short
// by fifteen extensions — .phps .phpt .phtml .xml .xhtml .xht .xul .kml .xaml
// .xsml and .nsh .lua .pl .pm .py. The page offered 61 of the reference's 76, the
// plist declared the same 61, and the anti-drift check compared the two truncated
// lists against each other.
enum : NSInteger {
	kRegExtGroupCount = 10,   // nbSupportedLang — the language groups
	kRegExtMax = 28,          // nbExtMax — the columns of one group (label + extensions)
	kRegExtNameMax = 18,      // extNameMax — EM_SETLIMITTEXT and the LB_GETTEXTLEN cap
};

// defExtArray (regExtDlg.cpp:32-69) — the ten language groups of extensions the
// page offers for registration, first entry the group's own label. Declared here
// so the Phase-68 suite can pin Info.plist's CFBundleDocumentTypes against it:
// on Windows the page's HKCR writes are what make a double-click reach
// notepad++.exe, and on macOS that list is the plist's, so the two must not drift.
extern const wchar_t * _Nullable const kRegExtGroups[kRegExtGroupCount][kRegExtMax];

NS_ASSUME_NONNULL_END
