// NppBufferSelfTest.cpp — runtime verification of the Phase-8 Buffer port.
//
// Exercises the *ported* code paths: NppFileStatus (POSIX stat <-> FILETIME
// representation), NppCommon string/path helpers, the NppAppDefaults seam,
// the full Buffer data model (naming, language detection, notifications,
// file-state lifecycle against real temp files, per-view references) and
// the FileManager basics (init/docLength/removeHotSpot via a fake engine),
// the Phase-9 buffer set and the Phase-10 NppDocTabModel (per-view tab
// membership — DocTabView/TabBar data half).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppBufferSelfTest.h"

#include "Buffer.h"
#include "NppAppDefaults.h"
#include "NppCommon.h"
#include "NppDocTabModel.h"
#include "NppFileStatus.h"
#include "NppScintillaEditView.h"

#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <map>
#include <string>
#include <vector>

namespace NppCore
{
	namespace
	{
		struct Checker
		{
			SelfTestResult r;

			void check(bool cond, const char *what)
			{
				if (cond)
					++r.passed;
				else
				{
					++r.failed;
					r.report += std::string("  FAIL: ") + what + "\n";
				}
			}
		};

		std::string tempPath(const char *tag)
		{
			return "/tmp/npp-buffer-selftest-" + std::to_string(getpid()) + "-" + tag;
		}

		std::wstring widen(const std::string &s)
		{
			return std::wstring(s.begin(), s.end()); // ASCII temp paths only
		}

		void writeFile(const std::string &path, const std::string &content)
		{
			::unlink(path.c_str());
			const int fd = ::open(path.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (fd >= 0)
			{
				::write(fd, content.data(), content.size());
				::close(fd);
			}
		}

		void bumpMtime(const std::string &path, time_t when)
		{
			const struct timespec ts[2] = { { when, 0 }, { when, 0 } };
			::utimensat(AT_FDCWD, path.c_str(), ts, 0);
		}

		// Fake Scintilla engine behind the abstract view seam: tracks the
		// current document pointer, per-document lengths, and logs messages.
		// Also implements the Window-base isVisible() (WinControls/Window.h:85).
		class FakeEngine : public ScintillaEditView
		{
		public:
			mutable Document _curDoc = 1;
			mutable std::map<Document, size_t> _docLen = { { 1, 0 } };
			mutable Document _nextDoc = 2000; // SCI_CREATEDOCUMENT ids
			mutable std::vector<int> _msgLog;
			bool _visible = true;

			sptr_t execute(int Msg, uptr_t wParam, sptr_t lParam) const override
			{
				_msgLog.push_back(Msg);
				switch (Msg)
				{
					case SCI_GETDOCPOINTER: return _curDoc;
					case SCI_SETDOCPOINTER: _curDoc = static_cast<Document>(lParam); return 0;
					case SCI_CREATEDOCUMENT:
					{
						const Document d = _nextDoc++;
						_docLen[d] = 0;
						return static_cast<sptr_t>(d);
					}
					case SCI_RELEASEDOCUMENT: _docLen.erase(static_cast<Document>(lParam)); return 0;
					case SCI_GETLENGTH:
					{
						const auto it = _docLen.find(_curDoc);
						return it != _docLen.end() ? static_cast<sptr_t>(it->second) : 0;
					}
					default: return 0; // SCI_SETUNDOCOLLECTION, SCI_ADDREFDOCUMENT,
					                  // SCI_SETINDICATORCURRENT, SCI_INDICATORCLEARRANGE, ...
				}
			}

			bool isVisible() const override { return _visible; }

			bool logged(int Msg) const
			{
				return std::find(_msgLog.begin(), _msgLog.end(), Msg) != _msgLog.end();
			}
		};

		// Host seam capturing every notifyBufferChanged (Windows Notepad_plus)
		// and serving the view-resolution queries checkFilesystemChanges uses.
		class RecordingHost : public NppNotepadPlusHost
		{
		public:
			int count = 0;
			int lastMask = -1;
			Buffer *lastBuf = nullptr;
			Buffer *current = nullptr;  // "buffer on the active view"
			Buffer *inactive = nullptr; // "buffer on the visible 2nd view"

			void notifyBufferChanged(Buffer *buf, int mask) override
			{
				++count;
				lastBuf = buf;
				lastMask = mask;
			}

			Buffer *getCurrentBuffer() override { return current; }
			Buffer *getInactiveBuffer() override { return inactive; }

			// MB_YESNO seam — tests never open a modal; IDNO is the safe answer.
			int messageBoxYesNo(const wchar_t *, const wchar_t *) override { return 7; /*IDNO*/ }

			// MB_OK seam — tests never open a modal; just record.
			int okCount = 0;
			void messageBoxOk(const wchar_t *, const wchar_t *) override { ++okCount; }

			// Phase 24 seams — the headless tests never load a placeholder
			// into a view, save a session or snapshot-backup a buffer.
			void loadBufferIntoView(Buffer *, int) override {}
			void saveCurrentSession() override {}
			std::string currentViewText() override { return std::string(); }

			void reset()
			{
				count = 0;
				lastMask = -1;
				lastBuf = nullptr;
			}
		};
	}

	SelfTestResult bufferSelfTest()
	{
		Checker c;

		// ------------------------------------------------------------------
		// 1) NppFileStatus — FILETIME representation + stat bridge
		// ------------------------------------------------------------------
		const NppFileTime t1{ 100 }, t2{ 200 };
		c.check(nppCompareFileTime(t1, t2) == -1, "nppCompareFileTime less");
		c.check(nppCompareFileTime(t2, t1) == 1, "nppCompareFileTime greater");
		c.check(nppCompareFileTime(t1, t1) == 0, "nppCompareFileTime equal");

		const NppFileTime now = nppFileTimeNow();
		const time_t nowAsTime = static_cast<time_t>(now._100nsSince1601 / 10000000ULL - 116444736000000000ULL / 10000000ULL);
		c.check(std::labs(static_cast<long>(nowAsTime) - static_cast<long>(::time(nullptr))) <= 2,
		        "nppFileTimeNow round-trips to Unix time");
		c.check(!nppFileTimeToLocaleString(now).empty(), "nppFileTimeToLocaleString renders");
		c.check(nppFileTimeToLocaleString(NppFileTime{}).empty(), "zero FileTime renders empty");

		const std::string filePath = tempPath("state.txt");
		const std::string dirPath = tempPath("adir");
		::mkdir(dirPath.c_str(), 0755);
		writeFile(filePath, "hello buffer"); // 12 bytes

		NppFileAttributeData attr{};
		attr.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		c.check(nppGetFileAttributesEx(widen(filePath).c_str(), attr), "stat: existing file succeeds");
		c.check(attr.nFileSize == 12, "stat: file size");
		c.check(attr.ftLastWriteTime._100nsSince1601 != 0, "stat: mtime populated");
		c.check(!(attr.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY), "stat: not a directory");
		c.check(!(attr.dwFileAttributes & NPP_FILE_ATTRIBUTE_READONLY), "stat: writable -> not read-only");

		::chmod(filePath.c_str(), 0444);
		attr.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		nppGetFileAttributesEx(widen(filePath).c_str(), attr);
		c.check((attr.dwFileAttributes & NPP_FILE_ATTRIBUTE_READONLY) != 0, "stat: chmod 444 -> read-only bit");
		::chmod(filePath.c_str(), 0644);

		attr.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		c.check(nppGetFileAttributesEx(widen(dirPath).c_str(), attr) && (attr.dwFileAttributes & NPP_FILE_ATTRIBUTE_DIRECTORY),
		        "stat: directory flag");
		attr.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		c.check(!nppGetFileAttributesEx(widen(tempPath("nope")).c_str(), attr) && attr.dwFileAttributes == NPP_INVALID_FILE_ATTRIBUTES,
		        "stat: missing file -> sentinel kept");

		// ------------------------------------------------------------------
		// 2) NppCommon — string & path helpers
		// ------------------------------------------------------------------
		const std::wstring utf32 = string2wstring("a\xc3\xa9" "x"); // "aéx"
		c.check(utf32.size() == 3 && utf32[1] == 0xE9, "string2wstring decodes UTF-8");
		c.check(wstring2string(utf32) == "a\xc3\xa9" "x", "wstring2string encodes UTF-8");
		const std::wstring emoji = string2wstring("\xF0\x9F\x98\x80"); // U+1F600
		c.check(emoji.size() == 1 && emoji[0] == 0x1F600 && wstring2string(emoji) == "\xF0\x9F\x98\x80",
		        "non-BMP round-trip (UTF-32 = 1 unit, documented)");

		std::wstring tr = L"  a b  ";
		trim(tr);
		c.check(tr == L"a b", "trim inner text");
		tr = L"   ";
		trim(tr);
		c.check(tr.empty(), "trim all-space -> empty");

		std::wstring pa = L"/tmp/x";
		c.check(pathAppend(pa, L"y.log") == L"/tmp/x/y.log", "pathAppend joins");
		pa = L"/tmp/x/";
		c.check(pathAppend(pa, L"y") == L"/tmp/x/y", "pathAppend no double separator");

		c.check(std::wcscmp(nppPathFindFileName(L"/a/b/c.txt"), L"c.txt") == 0, "pathFindFileName");
		c.check(std::wcscmp(nppPathFindFileName(L"plain"), L"plain") == 0, "pathFindFileName no-sep");
		c.check(std::wcscmp(nppPathFindExtension(L"/a/b/c.txt"), L".txt") == 0, "pathFindExtension");
		c.check(*nppPathFindExtension(L"/a/b/c") == L'\0', "pathFindExtension none -> end");
		c.check(!nppPathIsNetworkPath(L"/Volumes/share/f.txt"), "pathIsNetworkPath -> false (documented)");

		std::wstring compact;
		c.check(nppPathCompactPathEx(compact, L"short.txt", 10) && compact == L"short.txt", "compactPath fits unchanged");
		c.check(nppPathCompactPathEx(compact, L"abcdefghijklmnop", 8) && compact == L"..lmnop",
		        "compactPath ellipsis prefix, result <= cchMax-1 (NUL counted)");
		c.check(!nppPathCompactPathEx(compact, L"abc", 2), "compactPath cchMax<3 fails");

		// ------------------------------------------------------------------
		// 3) Buffer data model (via FileManager + fake engine + recording host)
		// ------------------------------------------------------------------
		FakeEngine engine;
		RecordingHost host;
		FileManager &fm = MainFileManager;
		// NOTE: FileManager is a process singleton; after this test returns,
		// _pscratchTilla/_pNotepadPlus dangle until the App layer re-runs
		// init() with the real scratch view + host (AppDelegate does, before
		// anything else touches FileManager). The test leaves _nbBufs == 0.
		fm.init(&host, &engine);
		c.check(engine.logged(SCI_SETUNDOCOLLECTION) && engine.logged(SCI_ADDREFDOCUMENT),
		        "FileManager::init scratch doc setup (undo off + addref)");
		c.check(engine._curDoc == 1, "FileManager::init restores scratch doc");

		// Unnamed (new) document: factory defaults, no notifications during ctor.
		host.reset();
		Buffer *newBuf = new Buffer(&fm, BUFFER_INVALID, 100, DOC_UNNAMED, L"new 1", false);
		c.check(host.count == 0, "ctor suppresses notifications (_canNotify)");
		c.check(newBuf->isUntitled(), "new doc isUntitled");
		c.check(newBuf->getEolFormat() == EolType::osdefault, "new doc EOL = osdefault (unix on macOS)");
		c.check(newBuf->getUnicodeMode() == uniUTF8_NoBOM, "new doc unicode mode");
		c.check(newBuf->getEncoding() == -1, "new doc encoding -1");
		c.check(newBuf->getLangType() == L_TEXT, "new doc language");
		c.check(!newBuf->isDirty() && !newBuf->isReadOnly(), "new doc clean & writable");
		c.check(std::wcscmp(newBuf->getFileName(), L"new 1") == 0, "new doc file name");
		c.check(newBuf->getRecentTag() == -1, "new doc recent tag -1");
		c.check(newBuf->getStatus() == DOC_UNNAMED, "new doc status");

		newBuf->setDirty(true);
		c.check(host.lastMask == BufferChangeDirty && newBuf->isDirty(), "setDirty notifies");
		newBuf->setEolFormat(EolType::windows);
		c.check(host.lastMask == BufferChangeFormat && newBuf->getEolFormat() == EolType::windows, "setEolFormat notifies");
		newBuf->setEncoding(65001);
		c.check(host.lastMask == (BufferChangeUnicode | BufferChangeDirty) && newBuf->getEncoding() == 65001, "setEncoding notifies");
		newBuf->setUnicodeMode(uni16LE);
		c.check(host.lastMask == (BufferChangeUnicode | BufferChangeDirty) && newBuf->getUnicodeMode() == uni16LE, "setUnicodeMode notifies");

		newBuf->setLangType(L_CPP);
		c.check(host.lastMask == (BufferChangeLanguage | BufferChangeLexing) && newBuf->getLangType() == L_CPP, "setLangType notifies");
		host.reset();
		newBuf->setLangType(L_CPP);
		c.check(host.count == 0, "setLangType same language -> no change");
		newBuf->setLangType(L_ASCII);
		c.check(newBuf->getEncoding() == NPP_CP_DOS_437, "L_ASCII -> codepage 437");
		newBuf->setLangType(L_USER, L"myLang");
		c.check(newBuf->isUserDefineLangExt() && std::wcscmp(newBuf->getUserDefineLangName(), L"myLang") == 0, "L_USER keeps udl name");

		host.reset();
		const long tagBefore = newBuf->getRecentTag();
		newBuf->increaseRecentTag();
		c.check(newBuf->getRecentTag() > tagBefore && host.lastMask == BufferChangeRecentTag, "increaseRecentTag");
		newBuf->setNeedsLexing(false);
		c.check(!newBuf->getNeedsLexing() && host.lastMask == BufferChangeLexing, "setNeedsLexing notifies");

		newBuf->setUserReadOnly(true);
		c.check(newBuf->getUserReadOnly() && host.lastMask == BufferChangeReadonly, "setUserReadOnly notifies");
		nppAppDefaults()._isFullReadOnlySavingForbidden = true;
		newBuf->setUserReadOnly(false);
		c.check(newBuf->getUserReadOnly(), "full-R/O-saving-forbidden refuses to clear");
		nppAppDefaults()._isFullReadOnlySavingForbidden = false;
		newBuf->setUserReadOnly(false);
		c.check(!newBuf->getUserReadOnly(), "clear user read-only when allowed");

		host.reset();
		newBuf->setFileName(L"new 1"); // same name -> timestamp refresh only
		c.check(host.lastMask == BufferChangeTimestamp, "setFileName same name -> Timestamp notify");

		// tab label handling
		nppAppDefaults()._tabCompactLabelLen = 8;
		Buffer *longName = new Buffer(&fm, BUFFER_INVALID, 101, DOC_UNNAMED, L"verylongfilename.txt", false);
		longName->refreshCompactFileName();
		const std::wstring compactOut = longName->getCompactFileName();
		c.check(compactOut.size() == 8 && compactOut.rfind(L"..", 0) == 0,
		        "refreshCompactFileName compacts to label len");
		nppAppDefaults()._tabCompactLabelLen = 0;
		longName->refreshCompactFileName();
		c.check(longName->getCompactFileName() == std::wstring(L"verylongfilename.txt"), "compact len 0 -> full name");
		delete longName;

		std::wstring tabName = L"  my:ta*b/na?me<>|x  ";
		newBuf->normalizeTabName(tabName);
		c.check(tabName == L"mytabnamex", "normalizeTabName strips invalid chars");
		tabName = std::wstring(100, L'a');
		newBuf->normalizeTabName(tabName);
		c.check(tabName.length() == static_cast<size_t>(langNameLenMax - 1), "normalizeTabName length cap");

		// special file names -> language (verbatim table)
		struct { const wchar_t *fn; LangType lang; } specials[] = {
			{ L"makefile", L_MAKEFILE }, { L"GNUmakefile", L_MAKEFILE }, { L"CMakeLists.txt", L_CMAKE },
			{ L"SConstruct", L_PYTHON }, { L"wscript", L_PYTHON }, { L"Rakefile", L_RUBY },
			{ L"Vagrantfile", L_RUBY }, { L"crontab", L_BASH }, { L"PKGBUILD", L_BASH },
		};
		for (const auto &s : specials)
		{
			Buffer *b = new Buffer(&fm, BUFFER_INVALID, 102, DOC_UNNAMED, s.fn, false);
			c.check(b->getLangType() == s.lang, "special file name -> language");
			delete b;
		}

		Buffer *menuBuf = new Buffer(&fm, BUFFER_INVALID, 103, DOC_UNNAMED, L"new 2", false);
		menuBuf->langHasBeenSetFromMenu();
		menuBuf->setFileName(L"/tmp/npp-anything/Rakefile");
		c.check(menuBuf->getLangType() == L_TEXT, "langHasBeenSetFromMenu keeps manual language");
		c.check(std::wcscmp(menuBuf->getFileName(), L"Rakefile") == 0, "setFileName extracts file name");
		delete menuBuf;

		delete newBuf;

		// ------------------------------------------------------------------
		// 4) File-state lifecycle on a real file
		// ------------------------------------------------------------------
		host.reset();
		Buffer *fileBuf = new Buffer(&fm, BUFFER_INVALID, 104, DOC_REGULAR, widen(filePath).c_str(), false);
		c.check(fileBuf->getStatus() == DOC_REGULAR && !fileBuf->isDirty(), "existing file -> DOC_REGULAR clean");
		c.check(fileBuf->getFileLength() == 12, "getFileLength matches file size");
		c.check(fileBuf->getLastModifiedTimestamp()._100nsSince1601 != 0, "ctor captured file timestamp");
		c.check(!fileBuf->getFileTime(Buffer::ft_modified).empty(), "getFileTime(ft_modified) renders");
		c.check(fileBuf->getTimeString(nppFileTimeNow()).size() > 5, "getTimeString(now) renders");
		c.check(fileBuf->getTimeString(NppFileTime{}).empty(), "getTimeString(zero) empty");

		bumpMtime(filePath, ::time(nullptr) + 30); // modified outside
		const bool changed = fileBuf->checkFileState();
		c.check(changed && fileBuf->getStatus() == DOC_MODIFIED, "external mtime bump -> DOC_MODIFIED");
		c.check(host.lastMask == (BufferChangeStatus | BufferChangeTimestamp), "external change notifies");

		::chmod(filePath.c_str(), 0444);
		c.check(fileBuf->checkFileState() && fileBuf->getFileReadOnly(), "file R/O bit picked up");
		::chmod(filePath.c_str(), 0644);
		fileBuf->checkFileState();
		c.check(!fileBuf->getFileReadOnly(), "file R/O bit cleared");

		fileBuf->startMonitoring();
		::unlink(filePath.c_str());
		c.check(!fileBuf->checkFileState(), "monitoring on -> checkFileState skipped");
		fileBuf->stopMonitoring();
		c.check(fileBuf->checkFileState() && fileBuf->getStatus() == DOC_DELETED && fileBuf->isDirty(),
		        "deleted file -> DOC_DELETED + dirty");

		writeFile(filePath, "back"); // returned from its grave
		c.check(fileBuf->checkFileState() && fileBuf->getStatus() == DOC_MODIFIED, "file back -> DOC_MODIFIED");

		host.reset();
		fileBuf->reload();
		c.check(fileBuf->getStatus() == DOC_NEEDRELOAD && host.lastMask == (BufferChangeTimestamp | BufferChangeStatus),
		        "reload -> DOC_NEEDRELOAD notifies");
		delete fileBuf;

		// deleted/missing at construction -> DOC_DELETED via ctor checkFileState
		Buffer *missing = new Buffer(&fm, BUFFER_INVALID, 105, DOC_REGULAR, widen(tempPath("gone")).c_str(), false);
		c.check(missing->getStatus() == DOC_DELETED, "missing file at ctor -> DOC_DELETED");
		c.check(missing->getFileLength() == -1, "getFileLength missing -> -1");
		delete missing;

		// unnamed doc tab-created time comes from current time (no backup file)
		Buffer *unnamed = new Buffer(&fm, BUFFER_INVALID, 106, DOC_UNNAMED, L"new 3", false);
		unnamed->setTabCreatedTimeStringWithCurrentTime();
		c.check(!unnamed->tabCreatedTimeString().empty(), "tabCreatedTimeString (unnamed) set");
		c.check(unnamed->getFileTime(Buffer::ft_created).empty(), "unnamed w/o backup -> no file time");
		unnamed->setDirty(true);
		host.reset();
		unnamed->setDeferredReload();
		c.check(!unnamed->isDirty() && unnamed->getNeedReload() && host.lastMask == BufferChangeDirty, "setDeferredReload");
		delete unnamed;

		// ------------------------------------------------------------------
		// 5) Per-view references, positions, fold states
		// ------------------------------------------------------------------
		FakeEngine view1, view2, view3;
		Buffer *refBuf = new Buffer(&fm, BUFFER_INVALID, 107, DOC_UNNAMED, L"new 4", false);
		c.check(refBuf->addReference(&view1) == 1 && refBuf->addReference(&view1) == 1, "addReference dedupes");
		c.check(refBuf->addReference(&view2) == 2, "addReference second view");
		Position pos{};
		pos._startPos = 42;
		pos._firstVisibleLine = 7;
		refBuf->setPosition(pos, &view2);
		c.check(refBuf->getPosition(&view2)._startPos == 42, "setPosition/getPosition per view");
		c.check(refBuf->getPosition(&view1)._startPos == 0, "other view keeps default position");
		std::vector<size_t> folds = { 1, 2, 3 };
		refBuf->setHeaderLineState(folds, &view1);
		folds.push_back(4); // deep copy: buffer must not see the change
		c.check(refBuf->getHeaderLineState(&view1).size() == 3, "setHeaderLineState deep copy");
		c.check(refBuf->removeReference(&view1) == 1, "removeReference drops one");
		c.check(refBuf->removeReference(&view3) == 1, "removeReference unknown -> unchanged");
		c.check(refBuf->removeReference(&view2) == 0, "removeReference last -> 0");
		delete refBuf;

		// ------------------------------------------------------------------
		// 6) Large-file restrictions + simple flags
		// ------------------------------------------------------------------
		Buffer *big = new Buffer(&fm, BUFFER_INVALID, 108, DOC_UNNAMED, L"new 5", true);
		c.check(!big->allowBraceMach() && !big->allowAutoCompletion() && !big->allowSmartHilite() && !big->allowClickableLink(),
		        "large file -> features disabled by default");
		nppAppDefaults()._largeFileRestriction._allowBraceMatch = true;
		c.check(big->allowBraceMach(), "large-file _allowBraceMatch override");
		nppAppDefaults()._largeFileRestriction._allowBraceMatch = false;
		nppAppDefaults()._largeFileRestriction._isEnabled = false;
		c.check(big->allowAutoCompletion(), "restrictions disabled -> features allowed");
		nppAppDefaults()._largeFileRestriction._isEnabled = true;
		c.check(big->isLargeFile(), "isLargeFile flag");

		big->setDocColorId(3);
		c.check(big->getDocColorId() == 3, "doc color id");
		big->setPinned(true);
		big->setRTL(true);
		big->setUnsync(true);
		big->setLoadedDirty(true);
		big->setSavePointDirty(true);
		big->setModifiedStatus(true);
		c.check(big->isPinned() && big->isRTL() && big->isUnsync() && big->isLoadedDirty() && big->isSavePointDirty() && big->isModified(),
		        "state flag accessors");
		c.check(big->getCurrentLang() == nullptr && big->getCommentLineSymbol() == nullptr,
		        "table not loaded yet at this point (main.mm runs the suite before NppParameters::load()) -> nullptr");
		big->setUntitledTabRenamedStatus(true);
		c.check(big->isUntitledTabRenamed(), "untitled tab renamed flag");
		delete big;

		// ------------------------------------------------------------------
		// 7) FileManager basics through the fake engine
		// ------------------------------------------------------------------
		Buffer *docBuf = new Buffer(&fm, BUFFER_INVALID, 109, DOC_UNNAMED, L"new 6", false);
		engine._docLen[109] = 42;
		c.check(fm.docLength(docBuf) == 42, "FileManager::docLength via scratch view");
		c.check(engine._curDoc == 1, "docLength restores scratch document pointer");
		fm.removeHotSpot(docBuf);
		c.check(engine.logged(SCI_INDICATORCLEARRANGE) && engine._curDoc == 1, "removeHotSpot clears URL indicator + restores doc");
		delete docBuf;

		// ------------------------------------------------------------------
		// 8) Buffer set (Phase 9): newEmptyDocument / numbering / lookups / close
		// ------------------------------------------------------------------
		c.check(fm.nextUntitledNewNumber() == 1, "nextUntitledNewNumber: empty set -> 1");
		c.check(fm.getNbBuffers() == 0, "buffer set starts empty");

		BufferID b1 = fm.newEmptyDocument();
		c.check(b1 != BUFFER_INVALID && fm.getNbBuffers() == 1, "newEmptyDocument registers buffer");
		Buffer *buf1 = fm.getBufferByID(b1);
		c.check(buf1->getID() == b1, "FileManager assigns _id (friend)");
		c.check(std::wcscmp(buf1->getFileName(), L"new 1") == 0, "first untitled tab is 'new 1'");
		c.check(buf1->isUntitled() && !buf1->isDirty(), "untitled clean buffer");
		c.check(!buf1->tabCreatedTimeString().empty(), "new doc tab-created time set");
		c.check(fm.getBufferIndexByID(b1) == 0, "getBufferIndexByID finds it");
		c.check(fm.getBufferFromDocument(buf1->getDocument()) == b1, "getBufferFromDocument finds it");

		// Windows invariant: an untitled buffer in _buffers has >= 1 referee
		// before the next numbering run (loadBufferIntoView references it right
		// after creation) — nextUntitledNewNumber dereferences _referees[0].
		FakeEngine viewA, viewB, viewC;
		fm.addBufferReference(b1, &viewA);
		c.check(buf1->addReference(&viewA) == 1, "addBufferReference -> 1 referee");

		BufferID b2 = fm.newEmptyDocument();
		Buffer *buf2 = fm.getBufferByID(b2);
		c.check(std::wcscmp(buf2->getFileName(), L"new 2") == 0, "second untitled is 'new 2'");
		fm.addBufferReference(b2, &viewB);

		// invisible referee -> its number is reusable (Windows rule)
		viewB._visible = false;
		BufferID b3 = fm.newEmptyDocument();
		Buffer *buf3 = fm.getBufferByID(b3);
		c.check(std::wcscmp(buf3->getFileName(), L"new 2") == 0, "invisible referee frees its number");
		viewB._visible = true;
		fm.addBufferReference(b3, &viewC);

		// getBufferFromName — case-insensitive, needs a visible referee
		c.check(fm.getBufferFromName(L"NEW 1") == b1, "getBufferFromName case-insensitive + visible");
		viewA._visible = false;
		c.check(fm.getBufferFromName(L"new 1") == BUFFER_INVALID, "getBufferFromName invisible referee -> invalid");
		viewA._visible = true;

		// getFileNameFromBuffer (lstrcpy/lstrlen port)
		wchar_t fnCopy[64] = {};
		const int fnLen = fm.getFileNameFromBuffer(b1, fnCopy);
		c.check(fnLen == 5 && std::wcscmp(fnCopy, L"new 1") == 0, "getFileNameFromBuffer copies name");
		c.check(fm.getFileNameFromBuffer(BUFFER_INVALID, nullptr) == -1, "getFileNameFromBuffer unknown -> -1");

		// dirty tracking across the set
		c.check(fm.getNbDirtyBuffers() == 0, "no dirty buffers");
		buf1->setDirty(true);
		c.check(fm.getNbDirtyBuffers() == 1, "getNbDirtyBuffers counts");
		buf1->setDirty(false);

		// checkFilesystemChanges: all-buffers loop + current-buffer path via host seam
		fm.checkFilesystemChanges(false);
		c.check(buf1->getStatus() == DOC_UNNAMED, "checkFilesystemChanges(all) keeps unnamed docs");
		host.current = buf1;
		fm.checkFilesystemChanges(true);
		c.check(buf1->getStatus() == DOC_UNNAMED, "checkFilesystemChanges(current) via host seam");
		host.current = nullptr;

		// UDL fallback: unknown _udl -> reset settings + L_TEXT (Windows path)
		nppAppDefaults()._newDoc._lang = L_USER;
		nppAppDefaults()._newDoc._udl = L"ghostLang";
		BufferID b4 = fm.newEmptyDocument();
		Buffer *buf4 = fm.getBufferByID(b4);
		c.check(buf4->getLangType() == L_TEXT && nppAppDefaults()._newDoc._lang == L_TEXT &&
		        nppAppDefaults()._newDoc._udl.empty(),
		        "missing UDL -> fallback L_TEXT + settings reset");

		// bufferFromDocument: auxiliary (non-main) zone -> invisible placeholder title
		FakeEngine aux;
		BufferID b5 = fm.bufferFromDocument(999, false);
		Buffer *buf5 = fm.getBufferByID(b5);
		c.check(buf5->getFullPathName() == std::wstring(L"newNonMainEditZoneInvisibleTitle "),
		        "bufferFromDocument aux zone -> invisible title");
		fm.addBufferReference(b5, &aux); // keep the Windows referee invariant

		// createEmptyFile (POSIX port of Win32_IO_File + UAC branch)
		const std::string emptyPath = tempPath("created.txt");
		::unlink(emptyPath.c_str());
		c.check(fm.createEmptyFile(widen(emptyPath).c_str()), "createEmptyFile creates file");
		NppFileAttributeData ca{};
		ca.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
		c.check(nppGetFileAttributesEx(widen(emptyPath).c_str(), ca) && ca.nFileSize == 0,
		        "createEmptyFile result exists and is empty");
		::unlink(emptyPath.c_str());

		// closeBuffer: reference-driven dealloc + SCI_RELEASEDOCUMENT
		const Document b1Doc = buf1->getDocument();
		fm.closeBuffer(b1, &viewA);
		c.check(fm.getNbBuffers() == 4 && engine.logged(SCI_RELEASEDOCUMENT),
		        "closeBuffer (last ref) deallocates + releases doc");
		c.check(engine._docLen.find(b1Doc) == engine._docLen.end(), "released document gone");
		c.check(fm.getBufferIndexByID(b1) == -1, "closed buffer unregistered");
		fm.closeBuffer(b4, &viewA); // never referenced -> removeReference returns 0 -> deallocates
		c.check(fm.getNbBuffers() == 3, "closeBuffer unreferenced buffer deallocates");
		fm.closeBuffer(b2, &viewB);
		fm.closeBuffer(b3, &viewC);
		fm.closeBuffer(b5, &aux);
		c.check(fm.getNbBuffers() == 0, "buffer set empty again after close-all");

		c.check(fm.getBufferByIndex(0) == nullptr, "getBufferByIndex out of range -> nullptr");
		c.check(fm.getBufferIndexByID(BUFFER_INVALID) == -1, "getBufferIndexByID unknown -> -1");

		// ------------------------------------------------------------------
		// 9) NppDocTabModel (Phase 10): per-view tab membership — the data
		//    half of DocTabView/TabBar (Windows keeps it in the TCITEMs).
		// ------------------------------------------------------------------
		BufferID tb1 = fm.newEmptyDocument();
		fm.addBufferReference(tb1, &viewA);
		BufferID tb2 = fm.newEmptyDocument();
		fm.addBufferReference(tb2, &viewB);
		BufferID tb3 = fm.newEmptyDocument();
		fm.addBufferReference(tb3, &viewC);

		NppDocTabModel tab;
		c.check(tab.nbItem() == 0 && tab.getCurrentTabIndex() == -1 &&
		            tab.activeBuffer() == BUFFER_INVALID && tab.getBufferByIndex(0) == BUFFER_INVALID,
		        "tab model starts empty (Win32 empty TabCtrl: cursel -1)");

		tab.addBuffer(BUFFER_INVALID);
		c.check(tab.nbItem() == 0, "addBuffer(BUFFER_INVALID) ignored");
		tab.addBuffer(tb1);
		c.check(tab.nbItem() == 1 && tab.getCurrentTabIndex() == 0 && tab.activeBuffer() == tb1,
		        "addBuffer first tab auto-selected (TCM_INSERTITEM semantics)");
		tab.addBuffer(tb1);
		c.check(tab.nbItem() == 1, "addBuffer duplicate ignored");
		tab.addBuffer(tb2);
		tab.addBuffer(tb3);
		c.check(tab.getIndexByBuffer(tb2) == 1 && tab.getIndexByBuffer(BUFFER_INVALID) == -1,
		        "getIndexByBuffer scan (-1 when absent)");

		c.check(tab.activateBuffer(tb3) && tab.getCurrentTabIndex() == 2 && tab.activeBuffer() == tb3,
		        "activateBuffer selects present tab");
		c.check(!tab.activateBuffer(BUFFER_INVALID) && tab.getCurrentTabIndex() == 2,
		        "activateBuffer absent -> false, selection unchanged");

		c.check(tab.exchangeTabItemData(0, 2) && tab.getBufferByIndex(0) == tb2 &&
		            tab.getBufferByIndex(1) == tb3 &&
		            tab.getBufferByIndex(2) == tb1 && tab.getCurrentTabIndex() == 2,
		        "exchangeTabItemData rotates into newTab + selects it");
		c.check(!tab.exchangeTabItemData(0, 5) && !tab.exchangeTabItemData(-1, 0),
		        "exchangeTabItemData out of range -> false");
		// Pinned boundary (TabBar.cpp:1911): tb2 at index 0 pinned, tb1 at 2
		// not — a move across the boundary is refused, unpinned pairs pass.
		Buffer* pb2 = fm.getBufferByID(tb2);
		pb2->setPinned(true);
		c.check(!tab.exchangeTabItemData(0, 2) && !tab.exchangeTabItemData(2, 0),
		        "exchangeTabItemData refuses across the pinned boundary");
		pb2->setPinned(false);

		tab.tabToStart(); // current == 2 ("new 1" tab) -> bubbles to position 0
		c.check(tab.getBufferByIndex(0) == tb1 && tab.getCurrentTabIndex() == 0 && tab.activeBuffer() == tb1,
		        "tabToStart keeps the moved tab active at position 0");
		tab.tabToEnd();
		c.check(tab.getBufferByIndex(2) == tb1 && tab.getCurrentTabIndex() == 2,
		        "tabToEnd bubbles the current tab to the end");

		c.check(tab.findBufferByName(L"NEW 3") == tb3 && tab.findBufferByName(L"ghost") == BUFFER_INVALID,
		        "findBufferByName case-insensitive over the view's tabs");

		// TCM_DELETEITEM auto-selection: right neighbour, left when last removed.
		// Rotation moved the tabs, so the order here is [tb2, tb3, tb1].
		tab.deletItemAt(2); // removes tb1 (current, last) -> selection falls back to index 1 (tb3)
		c.check(tab.nbItem() == 2 && tab.getCurrentTabIndex() == 1 && tab.activeBuffer() == tb3,
		        "deletItemAt of current last tab selects the left neighbour");
		tab.closeBuffer(tb2);
		c.check(tab.activeBuffer() == tb3, "closeBuffer removes by id + reselects");
		tab.closeBuffer(BUFFER_INVALID);
		c.check(tab.nbItem() == 1, "closeBuffer absent id is a no-op");
		tab.closeBuffer(tb3);
		c.check(tab.nbItem() == 0 && tab.getCurrentTabIndex() == -1, "closeBuffer last tab empties the control");

		// loadBufferIntoView's flicker-free substitution: setBuffer(0, id)
		tab.addBuffer(tb1);
		tab.setBuffer(0, tb2);
		tab.setBuffer(5, tb3); // guarded: index >= nbItem -> no-op (DocTabView.cpp:247)
		c.check(tab.getBufferByIndex(0) == tb2 && tab.nbItem() == 1,
		        "setBuffer replaces membership at index (+ out-of-range guard)");

		fm.closeBuffer(tb1, &viewA);
		fm.closeBuffer(tb2, &viewB);
		fm.closeBuffer(tb3, &viewC);
		c.check(fm.getNbBuffers() == 0, "tab-model buffers cleaned up");

		host.reset();
		fm.beNotifiedOfBufferChange(nullptr, BufferChangeNone);
		c.check(host.lastBuf == nullptr && host.lastMask == BufferChangeNone, "FileManager forwards to host");

		::unlink(filePath.c_str());
		::rmdir(dirPath.c_str());

		return c.r;
	}
}
