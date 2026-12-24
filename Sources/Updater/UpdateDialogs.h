// UpdateDialogs.h — the helper's three dialogs (Phase 103), recreated from
// wingup's resources at the port's single DLU factor.
//
// The reference's dialogs live in gup.exe, not in Notepad++ (the screenshot's
// "Notepad++ Update Available" box is wingup/src/gup.rc's IDD_YESNONEVERDLG,
// captioned from wingup/src/translations/english.xml's MSGID_UPDATETITLE), and
// this port keeps that split: the helper draws them, the app never does. The
// geometry is the rc's — 304×94 DLU for the question, 200×110 for "No update",
// 285×39 for the progress — at the port's 1.5 pt/DLU (the factor NppFindDialog
// and the preference dialog use), and the four captions are the reference's
// own strings: Yes / Yes (Silent) / No / Never, with the question text from
// the owner's screenshot ("An update package is available, do you want to
// download it?" — the 8.6.x wording; upstream's english.xml since grew
// "and install", and the screenshot is what was asked to be re-created).
//
// Copyright (C)2026 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <functional>
#include <string>

namespace nppupdaterhelper
{

// The helper's NSApplication, created on first need (the roads that draw
// something call this before any AppKit object of their own). Accessory
// policy, set once — see UpdateDialogs.mm.
void ensureHelperApp();

// The four answers IDD_YESNONEVERDLG returns, named for the Win32 ids they
// stand for (wingup winmain.cpp:1940-1957): IDNO leaves everything alone,
// IDCANCEL (Never) asks the app to disable auto-update, IDOK is the silent
// road and IDYES the visible one.
enum UpdateAnswer
{
	UpdateAnswerNo = 0,        // IDNO
	UpdateAnswerNever,         // IDCANCEL
	UpdateAnswerYes,           // IDYES
	UpdateAnswerYesSilent,     // IDOK
};

// UpdateAvailableDlgStrings (wingup winmain.cpp:813-821). The reference also
// carries whether the app is running (g_hAppWnd non-null disables the Never
// button there, winmain.cpp:847-851); this port's Never request is a file the
// app picks up even on a later launch, so the button stays live — the reason
// for the reference's disabling (a window message with nowhere to go) does not
// apply to a file.
struct UpdateDialogTexts
{
	std::string title;          // MSGID_UPDATETITLE — "Textoryx Update Available"
	std::string message;        // the question + the two version lines
	std::string yesButton = "Yes";
	std::string yesSilentButton = "Yes (Silent)";
	std::string noButton = "No";
	std::string neverButton = "Never";
};

// IDD_YESNONEVERDLG, modal, screen-centred (goToScreenCenter,
// wingup winmain.cpp:854). Blocks until a button answers.
UpdateAnswer showUpdateAvailableDialog(const UpdateDialogTexts &texts);

// IDD_UPDATE_DLG — the "No update" box the manual (-verbose) road shows when
// the feed answers nothing (wingup winmain.cpp:1881-1886). The two SysLink
// links become a link-bearing text view: "more info" and "Go to the download
// page" open this product's repository and releases page.
void showNoUpdateDialog(const std::string &title);

// The download failure box (wingup winmain.cpp:1049-1053's shape — the
// reference's title is its transport's name, "curl error"; the port names its
// own) and the aborted-download box (MSGID_DOWNLOADSTOPPED).
void showDownloadErrorBox(const std::string &title, const std::string &message);
void showDownloadStoppedBox(const std::string &title, const std::string &message);

// IDD_PROGRESS_DLG — the download progress box, run modal while the download
// runs on another thread (wingup launches it on its own thread,
// winmain.cpp:1000-1004, and drives the bar from cURL's progress callback).
// begin() builds the window and enters the modal session on the main thread;
// the download thread calls setProgress() and, when it is done, stop(). Cancel
// runs onCancel (which cancels the download) and sets isCancelled().
//
// The class stays C++-clean on purpose (std::function, not a block; void*, not
// id) so the header needs no ObjC types — the .mm owns the AppKit side.
class ProgressDialog
{
public:
	void begin();
	void setProgress(double fraction);   // 0..1, safe from any thread
	void stop();                         // ends the modal session, any thread
	// Clears the controller after begin() has returned, so a delegate callback
	// still in flight reads an empty handle instead of a dead stack object.
	// Main thread only (it runs where begin() ran).
	void end();
	bool isCancelled() const { return _cancelled; }
	std::function<void()> onCancel;

private:
	void *_controller = nullptr;   // NppProgressDialogController*
	bool _cancelled = false;
};

} // namespace nppupdaterhelper
