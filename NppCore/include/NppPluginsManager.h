// NppPluginsManager.h — the plugin loader (Phase 63).
//
// Windows source: PowerEditor/src/MISC/PluginsManager/PluginsManager.{h,cpp}.
// The scan → dlopen → register half of the reference PluginsManager, mapped for
// macOS:
//   * the reference enumerates <root>\<Name>\<Name>.dll with FindFirstFile; the
//     port enumerates <root>/<Name>.bundle with opendir/readdir (the same
//     walk nppGetMatchedFileNames is built on) and dlopen's the Mach-O at
//     <Name>.bundle/Contents/MacOS/<Name>.
//   * LoadLibraryEx + GetProcAddress → dlopen + dlsym (Tier-2).
//   * the six exports are resolved in the reference's exact order
//     (PluginsManager.cpp:141-172): isUnicode (must answer true), setInfo,
//     getName, beNotified, messageProc, then setInfo(_nppData) is CALLED, then
//     getFuncsArray (which must return a non-empty FuncItem array).
//   * the reference's architecture gate (getBinaryArchitectureType, :56-97) is
//     dropped: dlopen fails on an arch mismatch by itself, so there is nothing
//     to pre-check (the failure text becomes dlerror()'s).
//   * the Lexilla external-lexer branch (:176-270) is Tier-4 for this port —
//     the port's lexers are linked in, not loaded from a plugin.
//   * the per-plugin crash/exception boxes (pluginExceptionAlert /
//     pluginCrashAlert, PluginsManager.h:92-107) + the "remove this plugin?"
//     prompt are the integration phase: this loader RECORDS each failure in
//     loadErrors() and skips the plugin, so the suite can pin the texts without
//     a window. The notify/relay/runPluginCommand/initMenu half is Phase 64.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <functional>
#include <memory>
#include <string>
#include <vector>

#include "NppBaseTypes.h"        // _wcsicmp (the dedup's case-insensitive compare)
#include "NppDynamicCommandIds.h" // the plugin command/marker/indicator ranges
#include "NppIdAllocator.h"      // the plugin id/marker/indicator ranges
#include "NppPluginInterface.h"

// NppPluginList.h — the Plugins Admin index model the loader's compatibility
// gate reads (PluginsManager.cpp:374-424, Phase 65).
class NppPluginViewList;

// PluginsManager.h:39-45 — one command row of the flat command list the menu
// ids index into (cmdID = ID_PLUGINS_CMD + the index into this list).
struct PluginCommand
{
	std::wstring _pluginName;
	int _funcID = 0;
	PFUNCPLUGINCMD _pFunc = nullptr;
	PluginCommand(const std::wstring& pluginName, int funcID, PFUNCPLUGINCMD pFunc)
		: _pluginName(pluginName), _funcID(funcID), _pFunc(pFunc) {}
};

// The device seam for the reference's ::InsertMenu / ::CheckMenuItem calls
// (PluginsManager.cpp:580-611) — the same target-struct pattern the Phase-61
// localization pass uses. NppCore builds the rows; the app draws them.
struct PluginsMenuTarget
{
	virtual ~PluginsMenuTarget() = default;

	// The Plugins menu itself (the reference's _hPluginsMenu). Returns the new
	// submenu's handle, which the per-plugin calls below then target.
	virtual void* insertPopupAt(size_t pos, const std::wstring& title) = 0;
	virtual void insertSeparatorAt(size_t pos) = 0;
	virtual void insertItemAt(size_t pos, int cmdID, const std::wstring& title) = 0;

	// One plugin's submenu (the reference's _pluginInfos[i]->_pluginMenu).
	virtual void insertSeparatorIn(void* popup, size_t pos) = 0;
	virtual void insertItemIn(void* popup, size_t pos, int cmdID,
	                          const std::wstring& title) = 0;

	// CheckMenuItem(_hPluginsMenu, cmdID, MF_BYCOMMAND | MF_CHECKED).
	virtual void checkItem(int cmdID) = 0;
};

// PluginsManager.h:48-57 — one loaded plugin. The reference's _pluginMenu is a
// Win32 HMENU (the integration phase); the macOS handle is the dlopen result.
struct PluginInfo
{
	~PluginInfo();

	void* _hLib = nullptr;                  // the dlopen handle (the reference's HINSTANCE)

	PFUNCSETINFO       _pFuncSetInfo = nullptr;
	PFUNCGETNAME       _pFuncGetName = nullptr;
	PBENOTIFIED        _pBeNotified = nullptr;
	PFUNCGETFUNCSARRAY _pFuncGetFuncsArray = nullptr;
	PMESSAGEPROC       _pMessageProc = nullptr;
	PFUNCISUNICODE     _pFuncIsUnicode = nullptr;

	FuncItem* _funcItems = nullptr;
	int _nbFuncItem = 0;
	std::wstring _moduleName;               // the package's file name (<Name>.bundle)
	std::wstring _funcName;                 // getName()'s answer
	std::wstring _bundlePath;               // the package's full path (port-side: the
	                                        // reference re-derives it from _moduleName)
};

// PluginsManager.h:76-85 — a plugin folder already seen this process, so the
// same DLL is never loaded twice (the reference dedups the 2nd/3rd scan roots).
struct LoadedDllInfo
{
	std::wstring _fullFilePath;
	std::wstring _fileName;
	std::wstring _displayName;              // the module's name, without the suffix

	LoadedDllInfo(const std::wstring& fullFilePath, const std::wstring& fileName)
		: _fullFilePath(fullFilePath), _fileName(fileName),
		  _displayName(fileName.substr(0, fileName.find_last_of('.')))
	{}
};

// PluginsManager.h:87-167 — the scan → dlopen → register loader.
class NppPluginsManager
{
public:
	NppPluginsManager() = default;
	~NppPluginsManager();

	// PluginsManager.h:96-99 — the handles setInfo receives (the reference's
	// _nppData, handed over by Notepad_plus.cpp:536).
	void init(const NppData& nppData) { _nppData = nppData; }

	// PluginsManager.cpp:317-575 — enumerate <dir> for the <Name>.bundle
	// packages (skipping "." / ".." / "Config" / "disabled", :356-359), dlopen
	// each one's dylib, resolve + register the six exports. Returns true when
	// the folder was scanned (the reference's answer); a plugin that fails to
	// load is skipped and recorded in loadErrors(), never fatal to the others.
	//
	// The two index arguments are the reference's compatibility gate
	// (:374-424, Phase 65): pluginUpdateInfoList answers "what does the plugin
	// index say about this folder", and every package the index says is too old
	// or too new for this Notepad++ is NOT loaded — instead a copy of its index
	// record, with the "…is not compatible to this version of Notepad++…"
	// description, lands in pluginIncompatibleList for Plugins Admin's
	// Incompatible tab. Either may be null, which is the reference's own
	// no-index branch (:377): everything is compatible.
	bool loadPlugins(const std::wstring& dir,
	                 const NppPluginViewList* pluginUpdateInfoList = nullptr,
	                 NppPluginViewList* pluginIncompatibleList = nullptr);

	// PluginsManager.h:125 — the whole-system disable (the reference's).
	void disable() { _isDisabled = true; }
	bool isDisabled() const { return _isDisabled; }

	bool hasPlugins() const { return !_pluginInfos.empty(); }   // PluginsManager.h:126
	size_t size() const { return _pluginInfos.size(); }
	const PluginInfo& getPluginInfo(size_t i) const { return *_pluginInfos[i]; }

	// The per-plugin failure texts this run recorded (the reference raises a
	// box per failure; the loader records them, so the suite pins the texts and
	// the integration phase raises them through the host's NSAlert seam).
	const std::vector<std::wstring>& loadErrors() const { return _loadErrors; }

	// ---- the integration half (Phase 64) -------------------------------------

	// PluginsManager.h:96-99 + Notepad_plus.cpp:695 — the menu pass, run once:
	// the leading separator (and, when Plugins Admin is enabled, its row + a
	// second separator), then one submenu per plugin.
	void initMenu(PluginsMenuTarget& target, bool enablePluginAdmin = false);

	// PluginsManager.cpp:576-612 — one plugin's submenu: the popup, its rows
	// (a NULL _pFunc is the separator), the command-id assignment, the
	// PluginCmdShortcut rows and the _init2Check state.
	void addInMenuFromPMIndex(PluginsMenuTarget& target, int i);

	// The port's Tier-2 counterpart of the reference's persistent HMENU: the
	// in-window menu bar rebuilds its Plugins menu on every open, so the rows
	// are re-rendered from the model `initMenu` built. Pure rendering — no
	// command ids are handed out and no shortcut rows are added twice.
	void renderMenuInto(PluginsMenuTarget& target) const;

	// The menu the target seam installs (the reference keeps _hPluginsMenu; the
	// port only needs it to answer getMenuHandle()).
	void setMenuTarget(PluginsMenuTarget* target) { _menuTarget = target; }

	// PluginsManager.cpp:643-700 — run a command by its flat-list index (the
	// menu id is ID_PLUGINS_CMD + index, NppCommands.cpp:4405-4408).
	void runPluginCommand(size_t i);
	// PluginsManager.cpp:661-687 — run it by module name + the plugin's own id
	// (NPPM_MSGTOPLUGIN and the shortcuts.xml <PluginCommands> rows).
	void runPluginCommand(const std::wstring& pluginName, int commandID);

	// PluginsManager.cpp:689-719 / :721-733 — beNotified to one plugin, and the
	// broadcast (stopped for good once NPPN_SHUTDOWN has been sent).
	void notify(size_t indexPluginInfo, const SCNotification* notification);
	void notify(const SCNotification* notification);

	// PluginsManager.cpp:735-755 / :757-789 — an NPPM_* (or the WM_COMMAND the
	// dynamic id range relays) to every plugin, and to the one named plugin.
	void relayNppMessages(UINT message, WPARAM wParam, LPARAM lParam);
	bool relayPluginMessages(UINT message, WPARAM wParam, LPARAM lParam);

	// PluginsManager.cpp:524-548 / :550-575 — the shortcut of a plugin command
	// (NPPM_GETSHORTCUTBYCMDID) and its removal (NPPM_REMOVESHORTCUTBYCMDID).
	static bool getShortcutByCmdID(int cmdID, ShortcutKey* sk);
	static bool removeShortcutByCmdID(int cmdID);

	// PluginsManager.cpp:799-834 + PluginsManager.h:133-139 — the three plugin
	// ranges (NPPM_ALLOCATECMDID / ALLOCATEMARKER / ALLOCATEINDICATOR) and the
	// dynamic-id test the command dispatch runs (NppCommands.cpp:4409).
	bool allocateCmdID(int numberRequired, int* start);
	bool allocateMarker(int numberRequired, int* start);
	bool allocateIndicator(int numberRequired, int* start);
	bool inDynamicRange(int id) const { return _dynamicIDAlloc.isInRange(id); }

	// PluginsManager.cpp:836-849 — the Debug Info dialog's plugin list
	// (Notepad_plus.cpp:812). "displayName (version)" per line; the reference
	// reads the DLL's file version, the port reads the bundle's
	// CFBundleShortVersionString (Tier-3, docs/PLATFORM_MAPPING.md).
	std::wstring getLoadedPluginNames() const;

	// PluginsManager.h:160-164 — every plugin folder this process has seen. The
	// reference's member is public and PluginsAdminDlg's Installed tab walks it
	// directly (pluginsAdmin.cpp:1048-1089); the port keeps it private and hands
	// out the same read-only view (Phase 65).
	const std::vector<LoadedDllInfo>& loadedDlls() const { return _loadedDlls; }

	size_t commandCount() const { return _pluginsCommands.size(); }
	const PluginCommand& getPluginCommand(size_t i) const { return _pluginsCommands[i]; }

	// The reference raises pluginExceptionAlert / pluginCrashAlert
	// (PluginsManager.h:92-107, darkMessageBoxW) on every plugin call that
	// throws. The port hands those two texts to the host's NSAlert seam
	// (NppNotepadPlusHost::messageBoxOk); the suite installs a recorder.
	using AlertHandler = std::function<void (const std::wstring& message,
	                                         const std::wstring& title)>;
	void setAlertHandler(const AlertHandler& handler) { _alertHandler = handler; }

	// The load-failure box's MB_YESNO twin: the host answers whether the plugin
	// is moved out of the scan root. Unset (the suite) means "no" — a plugin is
	// never touched without a host.
	using RemoveConfirmHandler = std::function<bool (const std::wstring& message,
	                                                const std::wstring& title)>;
	void setRemoveConfirmHandler(const RemoveConfirmHandler& handler) { _removeConfirmHandler = handler; }

	// PORT SEAM — resolves + registers the six exports on an already-open
	// handle, through a caller-supplied dlsym stand-in. loadPluginFromPath is
	// the thin dlopen/dlsym wrapper around it; the suite drives every rejection
	// text with a fake symbol table, so no broken dylib has to ship per case.
	using SymbolLookup = std::function<void*(const char*)>;
	int registerPlugin(void* hLib, const SymbolLookup& findSymbol,
	                   const std::wstring& moduleFileName, const std::wstring& fullPath);

	// PORT SEAM — the suite re-runs the loader against redirected dirs; this
	// releases every loaded plugin + clears the records (the reference builds
	// the list once per process and never reloads).
	void clearPlugins();

private:
	int loadPluginFromPath(const std::wstring& bundlePath);   // PluginsManager.cpp:99-315

	bool isInLoadedDlls(const std::wstring& fn) const {       // PluginsManager.h:158-160
		for (const auto& dll : _loadedDlls)
			if (_wcsicmp(fn.c_str(), dll._fileName.c_str()) == 0)
				return true;
		return false;
	}
	void addInLoadedDlls(const std::wstring& fullPath, const std::wstring& fn) {
		_loadedDlls.emplace_back(fullPath, fn);               // PluginsManager.h:162-164
	}

	// PluginsManager.h:92-107 — the two darkMessageBoxW boxes every plugin call
	// runs into when it throws. The port hands the same texts to the host's
	// NSAlert seam (NppNotepadPlusHost::messageBoxOk); nothing is raised when no
	// handler is installed (the suite).
	void pluginCrashAlert(const std::wstring& pluginName, const std::wstring& funcSignature);
	void pluginExceptionAlert(const std::wstring& pluginName, const std::exception& e);

	// The load-failure box (PluginsManager.cpp:280-297): the reason, the module
	// name and USERMSG, offered with MB_YESNO, and DeleteFile on IDYES. The port
	// records the reason in loadErrors() (the suite's seam), then asks the host;
	// "yes" moves the package to <root>/disabled — the port's Tier-3 counterpart
	// of deleting the DLL (the scan skips disabled/, so the box cannot recur, and
	// no user file is destroyed).
	void recordLoadFailure(const std::wstring& moduleFileName, const std::wstring& bundlePath,
	                       const std::wstring& reason);
	static void disablePluginPackage(const std::wstring& bundlePath);

	NppData _nppData;
	std::vector<std::unique_ptr<PluginInfo>> _pluginInfos;
	std::vector<LoadedDllInfo> _loadedDlls;
	std::vector<std::wstring> _loadErrors;
	std::vector<PluginCommand> _pluginsCommands;   // PluginsManager.h:141
	bool _isDisabled = false;

	PluginsMenuTarget* _menuTarget = nullptr;     // the reference's _hPluginsMenu
	bool _menuInitialized = false;                // the if (!_hPluginsMenu) guard
	bool _noMoreNotification = false;             // PluginsManager.h:166

	IDAllocator _dynamicIDAlloc{ID_PLUGINS_CMD_DYNAMIC, ID_PLUGINS_CMD_DYNAMIC_LIMIT};
	IDAllocator _markerAlloc{MARKER_PLUGINS, MARKER_PLUGINS_LIMIT};
	// PluginsManager.h:91 — the reference passes LIMIT + 1, so indicator 20 is
	// still allocatable (allocate() needs nextID + quantity <= maximumID).
	IDAllocator _indicatorAlloc{INDICATOR_PLUGINS, INDICATOR_PLUGINS_LIMIT + 1};

	AlertHandler _alertHandler;
	RemoveConfirmHandler _removeConfirmHandler;
};
