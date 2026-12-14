// NppPluginsManager.cpp — the plugin loader (Phase 63).
//
// Windows source: PowerEditor/src/MISC/PluginsManager/PluginsManager.cpp
// (:99-315 loadPluginFromPath + :317-575 loadPlugins). The scan → dlopen →
// register half, mapped for macOS; the header documents each mapping.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later
#include "NppPluginsManager.h"

#include <dirent.h>
#include <dlfcn.h>
#include <sys/stat.h>

#include <cstring>      // strcmp (the plist walk)

#include "NppAppDefaults.h"   // nppAppDefaults()._nppVersionString (the compatibility gate)
#include "NppCommon.h"      // string2wstring, wstring2string, pathAppend, nppPathFindFileName
#include "NppNotepadPlusMsgs.h" // NPPN_SHUTDOWN (the broadcast's stop switch)
#include "NppPluginList.h"      // the Plugins Admin index the compatibility gate reads
#include "NppXml.h"         // the bundle Info.plist read (getLoadedPluginNames)
#include "Parameters.h"     // getPluginCommandList — the PluginCmdShortcut rows
#include "menuCmdID.h"      // IDM_SETTING_PLUGINADM

// The bundle's CFBundleShortVersionString, or "" when the package has no
// readable Info.plist. The reference's counterpart reads the DLL's file version
// (PluginUpdateInfo's ctor, PluginsManager.cpp:841); on macOS the version lives
// in the package's Info.plist (Tier-3, docs/PLATFORM_MAPPING.md).
static std::wstring readBundleShortVersion(const std::wstring& bundlePath)
{
	std::wstring plistPath = bundlePath;
	pathAppend(plistPath, L"Contents");
	pathAppend(plistPath, L"Info.plist");

	NppXml::Document doc = new NppXml::NewDocument();
	if (!NppXml::loadFile(doc, plistPath))
	{
		delete doc;
		return std::wstring();
	}

	// <plist><dict><key>CFBundleShortVersionString</key><string>1.0</string>…
	// — a plist dict is a key/value element sequence.
	std::wstring version;
	const auto textOf = [](const NppXml::Node& node) -> const char* {
		NppXml::Node text = NppXml::firstChild(node);
		return text ? NppXml::getValue(text) : "";
	};

	NppXml::Node plist = NppXml::firstChildElement(doc, "plist");
	NppXml::Node dict = NppXml::firstChildElement(plist, "dict");
	for (NppXml::Node key = NppXml::firstChild(dict); key; key = NppXml::nextSibling(key))
	{
		if (std::strcmp(NppXml::getName(key), "key") != 0)
			continue;
		if (std::strcmp(textOf(key), "CFBundleShortVersionString") != 0)
			continue;

		NppXml::Node value = NppXml::nextSibling(key);
		if (value)
			version = pugi::as_wide(textOf(value));
		break;
	}
	delete doc;
	return version;
}

// PluginsManager.cpp:353-354 — the two incompatibility texts. The reference
// fills them with wsprintf into a 1024-wchar buffer; the port substitutes the
// %s fields directly, and keeps the \r\n pairs, because they are part of the
// text Plugins Admin shows (and the suite pins) — the dialog maps the pair to
// its own control's single line break.
static std::wstring fillPlaceholders(const wchar_t* fmt,
                                     const std::vector<std::wstring>& args)
{
	std::wstring out;
	size_t next = 0;
	for (const wchar_t* p = fmt; *p != L'\0'; ++p)
	{
		if (p[0] == L'%' && p[1] == L's' && next < args.size())
		{
			out += args[next++];
			++p;
			continue;
		}
		out += *p;
	}
	return out;
}

// PluginsManager.cpp:374-425 — is this package's version acceptable to this
// Notepad++, according to the index? A rejected package is not loaded, and its
// index record (with the version the package actually has and the matching
// warning as its description) is handed to the Incompatible list.
static bool isPluginCompatible(const std::wstring& folderName,
                               const std::wstring& packagePath,
                               const NppPluginViewList* pluginUpdateInfoList,
                               NppPluginViewList* pluginIncompatibleList,
                               const NppVersion& nppVer)
{
	static const wchar_t* incompatibleWarning =
		L"%s's version %s is not compatible to this version of Notepad++ (v%s).\r\n"
		L"As a result the plugin cannot be loaded.";
	static const wchar_t* incompatibleWarningWithSolution =
		L"%s's version %s is not compatible to this version of Notepad++ (v%s).\r\n"
		L"As a result the plugin cannot be loaded.\r\n\r\n"
		L"Go to Updates section and update your plugin to %s for solving the compatibility issue.";

	// The reference's gate is inside `if (pluginUpdateInfoList)` (:377) — no
	// index, no opinion.
	if (!pluginUpdateInfoList)
		return true;

	int index = 0;
	NppPluginUpdateInfo* pui = pluginUpdateInfoList->findPluginInfoFromFolderName(folderName, index);
	if (!pui)
		return true;

	NppVersion v;
	v.setVersionFrom(packagePath);

	if (v == pui->_version)
	{
		const bool isCompatible = nppVer.isCompatibleTo(pui->_nppCompatibleVersions.first,
		                                                pui->_nppCompatibleVersions.second);
		if (!isCompatible && pluginIncompatibleList)
		{
			NppPluginUpdateInfo* incompatiblePlg = new NppPluginUpdateInfo(*pui);
			incompatiblePlg->_version = v;
			incompatiblePlg->_description = fillPlaceholders(incompatibleWarning,
				{ incompatiblePlg->_displayName, v.toString(), nppVer.toString() });
			pluginIncompatibleList->pushBack(incompatiblePlg);
		}
		return isCompatible;
	}

	if (v < pui->_version && // If dll version is older, and _oldVersionCompatibility is valid (not empty), we search in "_oldVersionCompatibility"
		!(pui->_oldVersionCompatibility.first.first.empty() && pui->_oldVersionCompatibility.first.second.empty()) && // first version interval is valid
		!(pui->_oldVersionCompatibility.first.second.empty() && pui->_oldVersionCompatibility.second.second.empty())) // second version interval is valid
	{
		if (v.isCompatibleTo(pui->_oldVersionCompatibility.first.first,
		                     pui->_oldVersionCompatibility.first.second)) // dll older version found
		{
			const bool isCompatible = nppVer.isCompatibleTo(
				pui->_oldVersionCompatibility.second.first,
				pui->_oldVersionCompatibility.second.second);

			if (!isCompatible && pluginIncompatibleList)
			{
				NppPluginUpdateInfo* incompatiblePlg = new NppPluginUpdateInfo(*pui);
				incompatiblePlg->_version = v;
				incompatiblePlg->_description = fillPlaceholders(incompatibleWarningWithSolution,
					{ incompatiblePlg->_displayName, v.toString(), nppVer.toString(),
					  pui->_version.toString() });
				pluginIncompatibleList->pushBack(incompatiblePlg);
			}
			return isCompatible;
		}
	}

	return true;
}

// The package suffix the scan recognises, and the dylib's home inside it.
static const wchar_t kBundleSuffix[] = L".bundle";
static const size_t kBundleSuffixLen = 7;   // wcslen(kBundleSuffix)

PluginInfo::~PluginInfo()
{
	// PluginsManager.h:50-57 — the reference DestroyMenu's the per-plugin HMENU
	// (the integration phase) + FreeLibrary's the module; the port dlclose's
	// the dlopen handle.
	if (_hLib)
		dlclose(_hLib);
}

NppPluginsManager::~NppPluginsManager()
{
	clearPlugins();
}

void NppPluginsManager::clearPlugins()
{
	// Releasing the unique_ptrs runs each PluginInfo's dtor (dlclose). The
	// reference keeps its list for the process lifetime; the port clears it so
	// the suite can re-run the loader against redirected dirs.
	_pluginInfos.clear();
	_loadedDlls.clear();
	_loadErrors.clear();
	// The flat command list is part of what a load builds, so it goes with the
	// load. The reference never unloads anything — it has no clearPlugins() at all
	// — so there _pluginsCommands can only ever grow and nothing in it can go
	// stale; here the port added the unload and this list was left behind. Every
	// entry is a RAW function pointer into the module being dlclose'd — the
	// `emplace_back` in addInMenuFromPMIndex — so keeping them means
	// runPluginCommand(i) calls freed memory, and that a second load appends to the
	// stale rows instead of replacing them, which also shifts the flat indices the
	// menu's cmdIDs (ID_PLUGINS_CMD + index) and the Shortcut Editor's rows are
	// built from. Measured 2026-12-14: the Phase-67 self-test's unload-then-reload
	// road died of exactly this, SIGBUS at an address inside the reloaded bundle's
	// __DATA_CONST (DiagnosticReports/Notepad++-2026-12-14-123944.ips, lr in
	// runPluginCommand()); it had passed twenty runs first because dyld reused the
	// old address and the stale pointer landed on equivalent code. A use-after-free
	// that works by luck is still a use-after-free.
	_pluginsCommands.clear();
	// _menuInitialized is left alone, and that is a decision rather than an
	// oversight. It gates the leading separator and Plugins Admin row of initMenu;
	// no road reaches this with a manager anybody can still look at, because every
	// clearPlugins() call site is a self-test or a seam on a borrowed manager and
	// the boot manager is never unloaded. Whoever adds a reload the user can reach
	// resets it with this list, or the reloaded menu loses its leading rows: the
	// reference's _hPluginsMenu outlives every load, so its once-only guard never
	// had to be undone.
}

// PluginsManager.cpp:317-575 — enumerate <dir> for the <Name>.bundle packages,
// skipping "." / ".." / "Config" / "disabled" (:356-359; "Config" holds plugin
// settings, "disabled" the plugins Plugins Admin moved out), then load each.
// The reference duplicates its per-entry body verbatim (once for the first
// FindFirstFile hit, again inside the FindNextFile loop); one loop covers both.
// Returns the reference's "the folder was scanned" answer — a missing folder is
// its FindFirstFile == INVALID_HANDLE_VALUE branch.
bool NppPluginsManager::loadPlugins(const std::wstring& dir,
                                    const NppPluginViewList* pluginUpdateInfoList,
                                    NppPluginViewList* pluginIncompatibleList)
{
	if (_isDisabled)
		return false;

	// PluginsManager.cpp:344-348 — Notepad++'s own version, the left-hand side of
	// every compatibility test below. Tier-3: the reference reads it out of
	// notepad++.exe's file-version resource; the port reads the version string the
	// app publishes for itself (the same value NPPM_GETNPPVERSION answers).
	NppVersion nppVer;
	nppVer.setVersionFromString(nppAppDefaults()._nppVersionString);

	const std::string dirUtf8 = wstring2string(dir);
	DIR* d = opendir(dirUtf8.c_str());
	if (!d)
		return false;

	std::vector<std::wstring> bundlePaths;
	while (const dirent* ent = readdir(d))
	{
		const std::wstring name = string2wstring(std::string(ent->d_name));
		if (name == L"." || name == L"..")
			continue;
		if (_wcsicmp(name.c_str(), L"Config") == 0)
			continue;
		if (_wcsicmp(name.c_str(), L"disabled") == 0)
			continue;

		// Only a <Name>.bundle DIRECTORY is a package — the reference looks for
		// the <Name>\<Name>.dll pair and rejects a directory where the DLL
		// should be (and a plain file where the folder should be).
		if (name.size() <= kBundleSuffixLen)
			continue;
		if (name.compare(name.size() - kBundleSuffixLen, kBundleSuffixLen, kBundleSuffix) != 0)
			continue;

		std::wstring full = dir;
		pathAppend(full, name);

		struct stat st{};
		if (stat(wstring2string(full).c_str(), &st) == 0 && S_ISDIR(st.st_mode))
		{
			// PluginsManager.cpp:374-425 — the index's version gate, on the folder
			// name the reference matches against (Windows: the package folder,
			// macOS: the bundle's name without its suffix).
			const std::wstring folderName = name.substr(0, name.size() - kBundleSuffixLen);
			if (isPluginCompatible(folderName, full, pluginUpdateInfoList,
			                       pluginIncompatibleList, nppVer))
				bundlePaths.push_back(full);
		}
	}
	closedir(d);

	// The reference collects every candidate first, then loads them in order.
	for (const auto& bundlePath : bundlePaths)
		loadPluginFromPath(bundlePath);

	return true;
}

// PluginsManager.cpp:99-315 — the package's dylib path, the already-loaded
// guard, dlopen, then the export sequence.
int NppPluginsManager::loadPluginFromPath(const std::wstring& bundlePath)
{
	// PluginsManager.cpp:101-103 — pluginFileName is the module file's own name
	// (Windows: <Name>.dll; macOS: <Name>.bundle), and a name already loaded is
	// skipped without a diagnostic.
	const std::wstring bundleFileName = nppPathFindFileName(bundlePath);
	if (isInLoadedDlls(bundleFileName))
		return 0;

	// The dylib lives at <Name>.bundle/Contents/MacOS/<Name>.
	std::wstring dylibPath = bundlePath;
	pathAppend(dylibPath, L"Contents");
	pathAppend(dylibPath, L"MacOS");
	pathAppend(dylibPath, bundleFileName.substr(0, bundleFileName.size() - kBundleSuffixLen));

	// PluginsManager.cpp:131-139 — LoadLibraryEx's failure throws GetLastError-
	// AsString's text (or the missing-runtime-library hint); dlerror() is the
	// macOS answer. RTLD_LOCAL keeps a plugin's symbols out of the global
	// namespace, which is what LoadLibrary's private namespace gives.
	void* hLib = dlopen(wstring2string(dylibPath).c_str(), RTLD_NOW | RTLD_LOCAL);
	if (!hLib)
	{
		const char* err = dlerror();
		recordLoadFailure(bundleFileName, bundlePath,
		                  err ? string2wstring(std::string(err))
		                      : L"Load Library has failed.");
		return -1;
	}

	return registerPlugin(hLib, [hLib](const char* name) { return dlsym(hLib, name); },
	                      bundleFileName, bundlePath);
}

// PluginsManager.cpp:107-313 — the export sequence, verbatim in order and in
// message text. Every failure is recorded (the reference throws, the caller
// boxes it) and the plugin is skipped: the unique_ptr's dtor dlclose's whatever
// opened. On success the package is recorded as loaded and the index returned.
int NppPluginsManager::registerPlugin(void* hLib, const SymbolLookup& findSymbol,
                                      const std::wstring& moduleFileName,
                                      const std::wstring& fullPath)
{
	auto pi = std::make_unique<PluginInfo>();
	pi->_hLib = hLib;
	pi->_moduleName = moduleFileName;
	pi->_bundlePath = fullPath;

	pi->_pFuncIsUnicode = reinterpret_cast<PFUNCISUNICODE>(findSymbol("isUnicode"));
	if (!pi->_pFuncIsUnicode || !pi->_pFuncIsUnicode())
	{
		recordLoadFailure(moduleFileName, fullPath, L"This ANSI plugin is not compatible with your Unicode Notepad++.");
		return -1;
	}

	pi->_pFuncSetInfo = reinterpret_cast<PFUNCSETINFO>(findSymbol("setInfo"));
	if (!pi->_pFuncSetInfo)
	{
		recordLoadFailure(moduleFileName, fullPath, L"Missing \"setInfo\" function");
		return -1;
	}

	pi->_pFuncGetName = reinterpret_cast<PFUNCGETNAME>(findSymbol("getName"));
	if (!pi->_pFuncGetName)
	{
		recordLoadFailure(moduleFileName, fullPath, L"Missing \"getName\" function");
		return -1;
	}
	pi->_funcName = pi->_pFuncGetName();

	pi->_pBeNotified = reinterpret_cast<PBENOTIFIED>(findSymbol("beNotified"));
	if (!pi->_pBeNotified)
	{
		recordLoadFailure(moduleFileName, fullPath, L"Missing \"beNotified\" function");
		return -1;
	}

	pi->_pMessageProc = reinterpret_cast<PMESSAGEPROC>(findSymbol("messageProc"));
	if (!pi->_pMessageProc)
	{
		recordLoadFailure(moduleFileName, fullPath, L"Missing \"messageProc\" function");
		return -1;
	}

	// PluginsManager.cpp:163 — the host hands the plugin its handles here, and
	// the plugin may install its own message hook from inside this call.
	pi->_pFuncSetInfo(_nppData);

	pi->_pFuncGetFuncsArray = reinterpret_cast<PFUNCGETFUNCSARRAY>(findSymbol("getFuncsArray"));
	if (!pi->_pFuncGetFuncsArray)
	{
		recordLoadFailure(moduleFileName, fullPath, L"Missing \"getFuncsArray\" function");
		return -1;
	}

	pi->_funcItems = pi->_pFuncGetFuncsArray(&pi->_nbFuncItem);
	if (!pi->_funcItems || pi->_nbFuncItem <= 0)
	{
		recordLoadFailure(moduleFileName, fullPath, L"Missing \"FuncItems\" array, or the nb of Function Item is not set correctly");
		return -1;
	}

	// PluginsManager.cpp:271-273 — recorded only once the plugin is live.
	addInLoadedDlls(fullPath, moduleFileName);
	_pluginInfos.push_back(std::move(pi));
	return static_cast<int>(_pluginInfos.size()) - 1;
}

// ---------------------------------------------------------------------------
// The integration half (Phase 64) — PluginsManager.cpp:524-611 (menu),
// :643-789 (command running + notification fan-out + relays), :799-849
// (the allocators + the Debug Info plugin list) and PluginsManager.h:92-107
// (the two alert boxes).
// ---------------------------------------------------------------------------

// The reference's USERMSG (PluginsManager.cpp:53-54), verbatim.
static const wchar_t kUserMsg[] =
	L" is not compatible with the current version of Notepad++.\n\n"
	L"Do you want to remove this plugin from the plugins directory to prevent "
	L"this message from the next launch?";

void NppPluginsManager::pluginCrashAlert(const std::wstring& pluginName,
                                         const std::wstring& funcSignature)
{
	std::wstring msg = pluginName;
	msg += L" just crashed in\r";
	msg += funcSignature;
	if (_alertHandler)
		_alertHandler(msg, L"Plugin Crash");
}

void NppPluginsManager::pluginExceptionAlert(const std::wstring& pluginName, const std::exception& e)
{
	std::wstring msg = L"An exception occurred due to plugin: ";
	msg += pluginName;
	msg += L"\r\n\r\nException reason: ";
	msg += string2wstring(std::string(e.what()));   // the reference's CP_UTF8 pair
	if (_alertHandler)
		_alertHandler(msg, L"Plugin Exception");
}

// PluginsManager.cpp:280-297 — the reason, a blank line, the module name and
// USERMSG, titled with the full path, MB_YESNO. The port keeps the raw reason
// in loadErrors() (its headless seam) and only touches the package when the
// host says so.
void NppPluginsManager::recordLoadFailure(const std::wstring& moduleFileName,
                                          const std::wstring& bundlePath,
                                          const std::wstring& reason)
{
	_loadErrors.push_back(reason);

	std::wstring msg = reason;
	msg += L"\n\n";
	msg += moduleFileName;
	msg += kUserMsg;
	if (_removeConfirmHandler && _removeConfirmHandler(msg, bundlePath))
		disablePluginPackage(bundlePath);
}

// The reference's ::DeleteFile(pluginFilePath) (:295). Tier-3 equivalent: move
// the package into <root>/disabled, which the scan skips (PluginsManager.cpp:358)
// — same "this box never comes back" outcome, without destroying the user's file.
void NppPluginsManager::disablePluginPackage(const std::wstring& bundlePath)
{
	// The package's own directory is the scan root.
	const size_t sep = bundlePath.find_last_of(L'/');
	if (sep == std::wstring::npos || sep == 0)
		return;

	std::wstring disabledDir = bundlePath.substr(0, sep);
	pathAppend(disabledDir, L"disabled");
	::mkdir(wstring2string(disabledDir).c_str(), 0755);

	std::wstring dest = disabledDir;
	pathAppend(dest, bundlePath.substr(sep + 1));
	::rename(wstring2string(bundlePath).c_str(), wstring2string(dest).c_str());
}

// PluginsManager.cpp:614-641 — the Plugins menu. The reference's
// if (!_hPluginsMenu) guard makes the leading block once-only while the
// per-plugin loop runs unconditionally; both are kept, quirks included: the
// separator inserted at position 0 ends up AFTER the plugin submenus, because
// each popup is inserted at its own index (0, 1, …) on top of it.
void NppPluginsManager::initMenu(PluginsMenuTarget& target, bool enablePluginAdmin)
{
	_menuTarget = &target;
	const size_t nbPlugin = _pluginInfos.size();

	if (!_menuInitialized)
	{
		if (nbPlugin > 0)
			target.insertSeparatorAt(0);

		if (enablePluginAdmin)
		{
			// The Plugins Admin row (IDM_SETTING_PLUGINADM) — its dialog is
			// Phase 68, and the reference only ever passes true when its
			// plugin-list JSON loaded, so this branch is inert today.
			target.insertItemAt(1, IDM_SETTING_PLUGINADM, L"Plugins Admin...");
			target.insertSeparatorAt(2);
		}
		_menuInitialized = true;
	}

	for (size_t i = 0; i < nbPlugin; ++i)
		addInMenuFromPMIndex(target, static_cast<int>(i));
}

// PluginsManager.cpp:576-612 — one plugin's submenu, and the two model side
// effects the menu ids and the Shortcut Editor index: the flat command list
// (cmdID = ID_PLUGINS_CMD + index) and the PluginCmdShortcut rows (a row with
// no ShortcutKey still gets one, disabled, "so it can still be mapped" — the
// reference's own comment).
void NppPluginsManager::addInMenuFromPMIndex(PluginsMenuTarget& target, int i)
{
	PluginInfo& info = *_pluginInfos[i];
	void* popup = target.insertPopupAt(static_cast<size_t>(i), info._funcName);

	std::vector<PluginCmdShortcut>& pluginCmdSCList = NppParameters::getInstance().getPluginCommandList();

	for (unsigned short j = 0; j < static_cast<unsigned short>(info._nbFuncItem); ++j)
	{
		if (info._funcItems[j]._pFunc == nullptr)
		{
			target.insertSeparatorIn(popup, j);
			continue;
		}

		_pluginsCommands.emplace_back(info._moduleName, j, info._funcItems[j]._pFunc);

		const int cmdID = ID_PLUGINS_CMD + static_cast<int>(_pluginsCommands.size()) - 1;
		info._funcItems[j]._cmdID = cmdID;
		std::wstring itemName = info._funcItems[j]._itemName;
		const std::string moduleName = wstring2string(info._moduleName);

		if (info._funcItems[j]._pShKey)
		{
			ShortcutKey& sKey = *info._funcItems[j]._pShKey;
			PluginCmdShortcut pcs(Shortcut(wstring2string(itemName).c_str(), sKey._isCtrl,
			                               sKey._isAlt, sKey._isShift, sKey._key),
			                      cmdID, moduleName.c_str(), j);
			pluginCmdSCList.push_back(pcs);
			itemName += L"\t";
			itemName += string2wstring(pcs.toString());
		}
		else
		{
			// No ShortcutKey provided: still a disabled row (VK_NULL and
			// everything off), so the Shortcut Editor can map it later and the
			// toolbar indexing does not funk out.
			Shortcut sc(wstring2string(itemName).c_str(), false, false, false, 0x00);
			PluginCmdShortcut pcs(sc, cmdID, moduleName.c_str(), j);
			pluginCmdSCList.push_back(pcs);
		}
		target.insertItemIn(popup, j, cmdID, itemName);

		if (info._funcItems[j]._init2Check)
			target.checkItem(cmdID);
	}
}

// The port's Tier-2 counterpart of the reference's persistent HMENU (the
// in-window menu bar rebuilds the Plugins menu on every open, Phase 44+). The
// rows are the ones initMenu handed out, so no id is assigned twice and no
// shortcut row is duplicated.
void NppPluginsManager::renderMenuInto(PluginsMenuTarget& target) const
{
	if (_pluginInfos.empty())
		return;

	// The leading separator, then the submenus — the state initMenu produced.
	target.insertSeparatorAt(0);
	for (size_t i = 0; i < _pluginInfos.size(); ++i)
	{
		const PluginInfo& info = *_pluginInfos[i];
		void* popup = target.insertPopupAt(i, info._funcName);
		for (int j = 0; j < info._nbFuncItem; ++j)
		{
			if (info._funcItems[j]._pFunc == nullptr)
			{
				target.insertSeparatorIn(popup, static_cast<size_t>(j));
				continue;
			}
			std::wstring itemName = info._funcItems[j]._itemName;
			if (const ShortcutKey* sk = info._funcItems[j]._pShKey)
			{
				Shortcut sc(wstring2string(itemName).c_str(), sk->_isCtrl, sk->_isAlt,
				            sk->_isShift, sk->_key);
				if (sc.isEnabled())
				{
					itemName += L"\t";
					itemName += string2wstring(sc.toString());
				}
			}
			target.insertItemIn(popup, static_cast<size_t>(j), info._funcItems[j]._cmdID, itemName);
			if (info._funcItems[j]._init2Check)
				target.checkItem(info._funcItems[j]._cmdID);
		}
	}
}

// PluginsManager.cpp:643-660 — the reference's two catches. std::exception is
// the "Plugin Exception" box; anything else is a crash, whose funcInfo string
// is the reference's own, verbatim.
void NppPluginsManager::runPluginCommand(size_t i)
{
	if (i >= _pluginsCommands.size())
		return;

	if (_pluginsCommands[i]._pFunc == nullptr)
		return;

	try {
		_pluginsCommands[i]._pFunc();
	}
	catch (std::exception& e)
	{
		// The reference boxes this one through MessageBoxA with its own title
		// (PluginsManager.cpp:654) — an inconsistency of its own, kept.
		if (_alertHandler)
		{
			_alertHandler(string2wstring(std::string(e.what())),
			              L"PluginsManager::runPluginCommand Exception");
		}
	}
	catch (...)
	{
		static constexpr size_t bufSize = 128;
		wchar_t funcInfo[bufSize] = { '\0' };
		swprintf(funcInfo, bufSize, L"runPluginCommand(size_t i : %zu)", i);
		pluginCrashAlert(_pluginsCommands[i]._pluginName, funcInfo);
	}
}

// PluginsManager.cpp:662-687 — by module name + the plugin's own command id
// (NPPM_MSGTOPLUGIN's delivery and the shortcuts.xml <PluginCommands> rows).
void NppPluginsManager::runPluginCommand(const std::wstring& pluginName, int commandID)
{
	for (size_t i = 0, len = _pluginsCommands.size(); i < len; ++i)
	{
		if (_wcsicmp(_pluginsCommands[i]._pluginName.c_str(), pluginName.c_str()) != 0)
			continue;

		if (_pluginsCommands[i]._funcID != commandID)
			continue;

		try {
			_pluginsCommands[i]._pFunc();
		}
		catch (std::exception& e)
		{
			pluginExceptionAlert(_pluginsCommands[i]._pluginName, e);
		}
		catch (...)
		{
			static constexpr size_t bufSize = 128;
			wchar_t funcInfo[bufSize] = { '\0' };
			swprintf(funcInfo, bufSize,
			         L"runPluginCommand(const wchar_t *pluginName : %s, int commandID : %d)",
			         pluginName.c_str(), commandID);
			pluginCrashAlert(_pluginsCommands[i]._pluginName, funcInfo);
		}
	}
}

// PluginsManager.cpp:689-719 — beNotified, on a COPY of the notification ("to
// avoid the plugin change the data in SCNotification", the reference's comment).
void NppPluginsManager::notify(size_t indexPluginInfo, const SCNotification* notification)
{
	if (indexPluginInfo >= _pluginInfos.size())
		return;

	if (!_pluginInfos[indexPluginInfo]->_hLib)
		return;

	SCNotification scNotif = *notification;
	try {
		_pluginInfos[indexPluginInfo]->_pBeNotified(&scNotif);
	}
	catch (std::exception& e)
	{
		pluginExceptionAlert(_pluginInfos[indexPluginInfo]->_moduleName, e);
	}
	catch (...)
	{
		static constexpr size_t bufSize = 256;
		wchar_t funcInfo[bufSize] = { '\0' };
		swprintf(funcInfo, bufSize,
		         L"notify(SCNotification *notification) : \r"
		         L" notification->nmhdr.code == %d\r"
		         L" notification->nmhdr.hwndFrom == %p\r"
		         L" notification->nmhdr.idFrom == %lu",
		         scNotif.nmhdr.code, scNotif.nmhdr.hwndFrom,
		         static_cast<unsigned long>(scNotif.nmhdr.idFrom));
		pluginCrashAlert(_pluginInfos[indexPluginInfo]->_moduleName, funcInfo);
	}
}

// PluginsManager.cpp:721-733 — the broadcast, stopped for good once
// NPPN_SHUTDOWN has gone out.
void NppPluginsManager::notify(const SCNotification* notification)
{
	if (_noMoreNotification)
		return;
	_noMoreNotification = notification->nmhdr.code == NPPN_SHUTDOWN;

	for (size_t i = 0, len = _pluginInfos.size(); i < len; ++i)
		notify(i, notification);
}

// PluginsManager.cpp:735-755 — every plugin's messageProc.
void NppPluginsManager::relayNppMessages(UINT message, WPARAM wParam, LPARAM lParam)
{
	for (size_t i = 0, len = _pluginInfos.size(); i < len; ++i)
	{
		if (!_pluginInfos[i]->_hLib)
			continue;

		try {
			_pluginInfos[i]->_pMessageProc(message, wParam, lParam);
		}
		catch (std::exception& e)
		{
			pluginExceptionAlert(_pluginInfos[i]->_moduleName, e);
		}
		catch (...)
		{
			static constexpr size_t bufSize = 128;
			wchar_t funcInfo[bufSize] = { '\0' };
			swprintf(funcInfo, bufSize,
			         L"relayNppMessages(UINT Message : %u, WPARAM wParam : %lu, LPARAM lParam : %ld)",
			         message, static_cast<unsigned long>(wParam), static_cast<long>(lParam));
			pluginCrashAlert(_pluginInfos[i]->_moduleName, funcInfo);
		}
	}
}

// PluginsManager.cpp:757-789 — the one plugin whose module name is wParam
// (NPPM_MSGTOPLUGIN, NppBigSwitch.cpp:3407). True when a loaded plugin got it.
bool NppPluginsManager::relayPluginMessages(UINT message, WPARAM wParam, LPARAM lParam)
{
	const auto* moduleName = reinterpret_cast<wchar_t*>(wParam);
	if (!moduleName || !moduleName[0] || !lParam)
		return false;

	for (size_t i = 0, len = _pluginInfos.size(); i < len; ++i)
	{
		if (_pluginInfos[i]->_moduleName != moduleName)
			continue;

		if (!_pluginInfos[i]->_hLib)
			continue;

		try {
			_pluginInfos[i]->_pMessageProc(message, wParam, lParam);
		}
		catch (std::exception& e)
		{
			pluginExceptionAlert(_pluginInfos[i]->_moduleName, e);
		}
		catch (...)
		{
			static constexpr size_t bufSize = 128;
			wchar_t funcInfo[bufSize] = { '\0' };
			swprintf(funcInfo, bufSize,
			         L"relayPluginMessages(UINT Message : %u, WPARAM wParam : %lu, LPARAM lParam : %ld)",
			         message, static_cast<unsigned long>(wParam), static_cast<long>(lParam));
			pluginCrashAlert(_pluginInfos[i]->_moduleName, funcInfo);
		}
		return true;
	}
	return false;
}

// PluginsManager.cpp:524-548 — NPPM_GETSHORTCUTBYCMDID.
bool NppPluginsManager::getShortcutByCmdID(int cmdID, ShortcutKey* sk)
{
	if (cmdID == 0 || !sk)
		return false;

	const std::vector<PluginCmdShortcut>& pluginCmdSCList =
		NppParameters::getInstance().getPluginCommandList();

	for (size_t i = 0, len = pluginCmdSCList.size(); i < len; ++i)
	{
		if (pluginCmdSCList[i].getID() != static_cast<unsigned long>(cmdID))
			continue;

		const KeyCombo& kc = pluginCmdSCList[i].getKeyCombo();
		if (kc._key == 0x00)
			return false;

		sk->_isAlt = kc._isAlt;
		sk->_isCtrl = kc._isCtrl;
		sk->_isShift = kc._isShift;
		sk->_key = kc._key;
		return true;
	}
	return false;
}

// PluginsManager.cpp:550-575 — NPPM_REMOVESHORTCUTBYCMDID. The reference's
// accelerator-table refresh is Tier-2 here: the port's accelerators are the
// Cocoa key equivalents the menu rebuild reads, so clearing the row is the
// whole removal (the editor's next rebuild picks it up).
bool NppPluginsManager::removeShortcutByCmdID(int cmdID)
{
	if (cmdID == 0)
		return false;

	NppParameters& nppParam = NppParameters::getInstance();
	std::vector<PluginCmdShortcut>& pluginCmdSCList = nppParam.getPluginCommandList();

	for (size_t i = 0, len = pluginCmdSCList.size(); i < len; ++i)
	{
		if (pluginCmdSCList[i].getID() != static_cast<unsigned long>(cmdID))
			continue;

		pluginCmdSCList[i].clear();
		nppParam.setShortcutDirty();
		break;
	}
	return true;
}

// PluginsManager.cpp:799-834 — the three ranges. Note the two spellings the
// reference uses: allocateCmdID/Marker clear *start and return false on
// exhaustion, allocateIndicator leaves *start untouched and only returns false.
bool NppPluginsManager::allocateCmdID(int numberRequired, int* start)
{
	bool retVal = true;

	*start = _dynamicIDAlloc.allocate(numberRequired);

	if (*start == -1)
	{
		*start = 0;
		retVal = false;
	}
	return retVal;
}

bool NppPluginsManager::allocateMarker(int numberRequired, int* start)
{
	bool retVal = true;
	*start = _markerAlloc.allocate(numberRequired);
	if (*start == -1)
	{
		*start = 0;
		retVal = false;
	}
	return retVal;
}

bool NppPluginsManager::allocateIndicator(int numberRequired, int* start)
{
	bool retVal = false;
	int possibleStart = _indicatorAlloc.allocate(numberRequired);
	if (possibleStart != -1)
	{
		*start = possibleStart;
		retVal = true;
	}
	return retVal;
}

// PluginsManager.cpp:836-849 — the Debug Info dialog's plugin list (its
// "Loaded plugins:" line, Notepad_plus.cpp:812). The reference reads each DLL's
// file version; the port reads the bundle's CFBundleShortVersionString (Tier-3).
std::wstring NppPluginsManager::getLoadedPluginNames() const
{
	std::wstring pluginPaths;
	for (const auto& dll : _loadedDlls)
	{
		pluginPaths += L"\r\n    ";
		pluginPaths += dll._displayName;
		pluginPaths += L" (";
		pluginPaths += readBundleShortVersion(dll._fullFilePath);
		pluginPaths += L")";
	}
	return pluginPaths;
}
