// NppMacro.h — the recorded-macro step, the Macro command chain and the
// recording/playback engine (Phase 43).
//
// Windows sources:
//   PowerEditor/src/WinControls/shortcut/shortcut.h:283-306   (recordedMacroStep, Macro)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:881-1109 (the ctor, isMacroable, PlayBack)
//   PowerEditor/src/MISC/PluginsManager/Notepad_plus_msgs.h:46 (MacroStatus)
//   PowerEditor/src/NppCommands.cpp:83-154   (Notepad_plus::macroPlayback)
//   PowerEditor/src/NppCommands.cpp:1449-1514 (the IDM_MACRO_* commands)
//   PowerEditor/src/NppCommands.cpp:4423-4649 (the recording tail of Notepad_plus::command)
//   PowerEditor/src/NppNotification.cpp:538-575 (SCN_MACRORECORD)
//   PowerEditor/src/NppBigSwitch.cpp:1640-1647 (NPPM_GETCURRENTMACROSTATUS),
//                                    :1668-1681 (WM_FRSAVE_INT / WM_FRSAVE_STR)
//   PowerEditor/src/Notepad_plus.cpp:2840-2848 (checkMacroState)
//   PowerEditor/src/Notepad_plus.h:389-392     (_macro, _recordingMacro,
//                                               _playingBackMacro, _recordingSaved)
//
// The class split is the reference's: `recordedMacroStep` + `Macro` +
// `MacroStatus` are verbatim (they are the macro *format* — Phase 44 writes
// them into the same shortcuts.xml the Windows app reads), and the four
// Notepad_plus members plus the recording/playback functions live in
// NppMacroRecorder so the whole engine is testable without the window layer.
// Everything Notepad_plus-specific is reached through NppMacroHost, the port's
// stand-in for the `_pPublicInterface` / `_mainEditView` / `_subEditView` /
// `_pEditView` / `_invisibleEditView` / `_findReplaceDlg` members:
//
//   * `::SendMessage(hwnd, WM_COMMAND, id, 0)`      → host.macroMenuCommand(id)
//     (Tier-1: the port's single -[NppCommandDispatcher command:] funnel is the
//     WM_COMMAND handler, no window message involved);
//   * `::SendMessage(hwnd, WM_NOTIFY, 0, &scnN)`    → host.macroCharAdded(...)
//     (Tier-1: the port's SCN_* bridge, see -[NppEditorView notification:]);
//   * `_findReplaceDlg.execSavedCommand(...)`       → host.macroExecSavedCommand(...)
//     (Tier-1 direct call);
//   * `string2wstring(_sParameter, CP_UTF8)`        → the host converts
//     (Tier-2: the step's `_sParameter` stays the UTF-8 byte string the
//     reference stores, the port's wchar_t is 4 bytes so the conversion is a
//     UTF-8 → UTF-32 widen, not a codepage transform);
//   * `SCI_SETCURSOR` / `SCI_STARTRECORD` / `SCI_STOPRECORD` are plain Scintilla
//     messages and go through the view seam unchanged.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <string>
#include <vector>

#include "Scintilla.h"

#include "Buffer.h"   // Document (Buffer.h:55 — `typedef sptr_t Document`)

class ScintillaEditView;

// Notepad_plus_msgs.h:46 — verbatim.
enum class MacroStatus { Idle, RecordInProgress, RecordingStopped, PlayingBack };

// The App-side surface the recorder needs (the reference's Notepad_plus members
// the recording functions touch). Implemented by the command dispatcher.
class NppMacroHost
{
public:
	virtual ~NppMacroHost() = default;

	// The reference's _mainEditView / _subEditView: both editors get
	// SCI_STARTRECORD / SCI_STOPRECORD / SCI_SETCURSOR together, so typing in
	// either one records (NppCommands.cpp:1456-1473).
	virtual ScintillaEditView* macroMainView() = 0;
	virtual ScintillaEditView* macroSubView() = 0;
	// _pEditView — the active view, the one playback runs against and whose
	// buffer's EOL mode the SCN_MACRORECORD normalizer reads.
	virtual ScintillaEditView* macroActiveView() = 0;
	// _invisibleEditView — the scratch view macroPlayback borrows to close the
	// undo actions of documents that may no longer be on screen
	// (NppCommands.cpp:130-147).
	virtual ScintillaEditView* macroScratchView() = 0;

	// ::SendMessage(_pPublicInterface->getHSelf(), WM_COMMAND, _wParameter, 0)
	// (shortcut.cpp:1064) — replay one menu command.
	virtual void macroMenuCommand(int commandId) = 0;

	// ::SendMessage(pNotepad->getHSelf(), WM_NOTIFY, 0, &scnN) with
	// nmhdr.code = SCN_CHARADDED (shortcut.cpp:1097-1106) — replay the
	// "a character was typed" notification a text-inserting step implies.
	// fromView is the view the step ran on (the reference's nmhdr.hwndFrom).
	virtual void macroCharAdded(ScintillaEditView* fromView, unsigned int character) = 0;

	// _findReplaceDlg.execSavedCommand(step->_message, step->_lParameter,
	// string2wstring(step->_sParameter, CP_UTF8)) (NppCommands.cpp:123).
	virtual void macroExecSavedCommand(int cmd, uptr_t intValue, const std::string& stringValue) = 0;

	// checkMacroState() (Notepad_plus.cpp:2840) — the menu/toolbar enablement
	// pass over the five Macro items.
	virtual void macroStateChanged() = 0;

	// _runMacroDlg.initMacroList() (NppCommands.cpp:1463/1510) — the Run-N-times
	// dialog's list refresh (the host's implementation since Phase 44).
	virtual void macroListRefreshed() = 0;

	// !(NppParameters::getInstance().getMacroList()).empty() — the second half
	// of the "Run a Macro Multiple Times…" enablement (the live list since
	// Phase 44).
	virtual bool macroListEmpty() const = 0;
};

// shortcut.h:283-306 — verbatim, including the member order (the macro format).
struct recordedMacroStep {
	enum MacroTypeIndex {mtUseLParameter, mtUseSParameter, mtMenuCommand, mtSavedSnR};

	int _message = 0;
	uptr_t _wParameter = 0;
	uptr_t _lParameter = 0;
	std::string _sParameter;
	MacroTypeIndex _macroType = mtMenuCommand;

	// shortcut.cpp:881-921 — a Scintilla message step; the text-carrying
	// messages copy their lParam into _sParameter (the notification's pointer is
	// only valid during SCN_MACRORECORD) and switch to mtUseSParameter.
	recordedMacroStep(int iMessage, uptr_t wParam, uptr_t lParam);
	// shortcut.h:293 — a menu-command step (the command id rides _wParameter).
	explicit recordedMacroStep(int iCommandID): _wParameter(iCommandID) {}

	recordedMacroStep(int iMessage, uptr_t wParam, uptr_t lParam, const char* sParam, int type)
		: _message(iMessage), _wParameter(wParam), _lParameter(lParam), _sParameter((sParam != nullptr) ? sParam : ""), _macroType(static_cast<MacroTypeIndex>(type))
	{}

	bool isScintillaMacro() const { return _macroType <= mtMenuCommand; }
	// shortcut.cpp:925-1058 — the Scintilla-side macroable list.
	bool isMacroable() const;

	// shortcut.cpp:1060-1109 — replay this step on pEditView.
	void PlayBack(NppMacroHost& host, ScintillaEditView* pEditView) const;
};

// shortcut.h:305 — verbatim.
typedef std::vector<recordedMacroStep> Macro;

// The four Notepad_plus members (Notepad_plus.h:389-392) plus the recording and
// playback functions. One instance per application, owned by the dispatcher.
class NppMacroRecorder
{
public:
	explicit NppMacroRecorder(NppMacroHost& host) : _host(host) {}

	// --- the state (public, like the reference's members, which its own
	// functions read/write directly and checkMacroState queries) ---
	Macro _macro;
	bool _recordingMacro = false;
	bool _playingBackMacro = false;
	bool _recordingSaved = false;

	// NPPM_GETCURRENTMACROSTATUS (NppBigSwitch.cpp:1640-1647).
	MacroStatus macroStatus() const;

	// IDM_MACRO_STARTRECORDINGMACRO / IDM_MACRO_STOPRECORDINGMACRO /
	// IDC_EDIT_TOGGLEMACRORECORDING — one handler for all three ids
	// (NppCommands.cpp:1449-1479).
	void toggleRecording();
	// IDM_MACRO_PLAYBACKRECORDEDMACRO (NppCommands.cpp:1481-1486).
	void playbackRecordedMacro();

	// Notepad_plus::macroPlayback (NppCommands.cpp:83-154) — verbatim including
	// the by-value macro (the caller's copy is what keeps a step that clears
	// _macro from pulling the rug from under the loop). pDocs4EndUAIn is the
	// "one undo action for the whole Run N times loop" list (Phase 44); null
	// keeps the reference's local-list branch (open + close here).
	void macroPlayback(Macro macro, std::vector<Document>* pDocs4EndUAIn = nullptr);

	// NppNotification.cpp:538-575 — one SCN_MACRORECORD.
	void recordMacroRecord(int message, uptr_t wParam, sptr_t lParam);
	// NppCommands.cpp:4423-4649 — the tail of Notepad_plus::command().
	void recordCommand(int id);
	// NppBigSwitch.cpp:1668-1681 — WM_FRSAVE_INT / WM_FRSAVE_STR.
	void recordSavedSnRInt(int cmd, sptr_t lParam);
	void recordSavedSnRStr(int cmd, const char* strValue);

	// checkMacroState (Notepad_plus.cpp:2840-2848) — the five enablements.
	bool startRecordingEnabled() const { return !_recordingMacro; }
	bool stopRecordingEnabled() const { return _recordingMacro; }
	bool playbackEnabled() const { return !_macro.empty() && !_recordingMacro; }
	bool saveCurrentEnabled() const { return !_macro.empty() && !_recordingMacro && !_recordingSaved; }
	bool runMultiMacroEnabled() const;

private:
	NppMacroHost& _host;
};
