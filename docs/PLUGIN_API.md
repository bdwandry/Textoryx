# PLUGIN_API.md — the Notepad++ plugin API, and its macOS-port design

**Status: Phase 65 — design + guide ✅, loader live ✅, host live ✅, plugin
config + index + Plugins Admin live ✅.** This document is the *design* of how the
Windows Notepad++ plugin system maps onto the native macOS port, and the reference
for what a plugin is. The **loader** (scan → `dlopen` → register → disable) landed
in **Phase 63**, the **menu/message integration** (the live handles, the Plugins
popup, the `NPPM_*` switch, the `NPPN_*` fan-out) in **Phase 64**, and the
**config dirs + the plugin index + the compatibility gate + the Plugins Admin
dialog + the importer** in **Phase 65** — §7.7 says what ships today, §7.8 groups
what the port does not serve and says which kind of "not served" each one is. A
sample plugin + harness is **Phase 66**; this guide is finalized for plugin authors
in **Phase 67**. Phase 86 served most of what §7.8 used to call "portable".

Everything here is grounded in the reference source
(`PowerEditor/src/MISC/PluginsManager/`), read verbatim; the macOS mappings are
the port's documented Tier model (`docs/PLATFORM_MAPPING.md`).

---

## 1. What a plugin is

A Notepad++ plugin is a **native shared library** that Notepad++ discovers,
loads, and calls through a tiny, stable C ABI. The whole system is six exported
functions plus two message channels:

- **Inbound (host → plugin):** the host calls the plugin's six exports
  (`setInfo`, `getName`, `getFuncsArray`, `beNotified`, `messageProc`,
  `isUnicode`) — `PluginInterface.h:65-72`.
- **Outbound (plugin → host):** the plugin sends an `NPPM_*` message to the
  host's main window and/or receives an `NPPN_*` notification through
  `beNotified` — `Notepad_plus_msgs.h`.

There is no COM, no registration, no manifest beyond the library itself. The
plugin's "menu" is whatever `getFuncsArray` returns; the plugin's "settings"
are whatever it writes into its config directory (`NPPM_GETPLUGINSCONFIGDIR`).

Reference inventory (exact lines):

| Piece | File | Lines |
|---|---|---|
| The six exports + `NppData`/`FuncItem`/`ShortcutKey` | `PluginInterface.h` | 28-72 |
| `NPPM_*` message ids (+ per-message signature comments) | `Notepad_plus_msgs.h` | 53-1090 |
| `NPPN_*` notification ids | `Notepad_plus_msgs.h` | 1092-1288 |
| `PluginsManager` (load/menu/notify/relay) | `PluginsManager.{h,cpp}` | — |
| Command-id / marker / indicator ranges | `resource.h` | 457-485 |
| Plugin root + config dirs | `Parameters.cpp` | 1329-1361 |
| Boot: `init` + `loadPlugins` + `initMenu` | `Notepad_plus.cpp` | 536-540, 695 |

---

## 2. Plugin layout & discovery (Windows)

`PluginsManager::loadPlugins` (`PluginsManager.cpp:317-360`):

- **Root:** `<nppPath>/plugins` (`Parameters.cpp:1329-1330`), subject to a
  3rd-priority override: in *local* (portable) mode the user path collapses to
  the install dir and the config dir is `<root>/Config`; otherwise the user
  path is `%APPDATA%\Notepad++` and the config dir is
  `<userPath>/plugins/Config` (`Parameters.cpp:1332-1358`).
- **Scan:** enumerate the root's sub-directories, **skipping** `"."`, `".."`,
  `"Config"` and `"disabled"` (`PluginsManager.cpp:356-359`). For each kept
  folder `<Name>` the manager looks for exactly **`<Name>\<Name>.dll`**
  (`PluginsManager.cpp:361-365`) — the DLL is named after its folder.
- **Load:** `LoadLibraryEx` (`PluginsManager.cpp:131`) with the
  `LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS` flags
  when the platform knows `AddDllDirectory` (`:130`), then `GetProcAddress` for
  each of the six exports (`:141-165`) plus the optional Lexilla lexer exports
  (`:176-200`) for external-lexer plugins.
- **Disable:** the Plugins Admin dialog deactivates a plugin by **moving its
  folder to `<root>/disabled`** (hence the skip) — re-enabling moves it back.

---

## 3. The ABI — the six exports (`PluginInterface.h`)

```c
// PluginInterface.h:28-72 — verbatim shapes.
typedef const wchar_t* (__cdecl *PFUNCGETNAME)();
struct NppData {
    HWND _nppHandle;               // the main Notepad++ window
    HWND _scintillaMainHandle;     // primary editor
    HWND _scintillaSecondHandle;   // secondary editor (split view)
};
typedef void (__cdecl *PFUNCSETINFO)(NppData);
typedef void (__cdecl *PFUNCPLUGINCMD)();
typedef void (__cdecl *PBENOTIFIED)(SCNotification *);
typedef LRESULT (__cdecl *PMESSAGEPROC)(UINT, WPARAM, LPARAM);

struct ShortcutKey { bool _isCtrl, _isAlt, _isShift; UCHAR _key; };
const int menuItemSize = 64;
struct FuncItem {
    wchar_t _itemName[menuItemSize];
    PFUNCPLUGINCMD _pFunc;         // NULL  ⇒  a separator row
    int _cmdID;                    // filled in by the host (ID_PLUGINS_CMD + n)
    bool _init2Check;              // start checked
    ShortcutKey *_pShKey;          // optional accelerator
};
typedef FuncItem* (__cdecl *PFUNCGETFUNCSARRAY)(int*);

extern "C" __declspec(dllexport) void          setInfo(NppData);
extern "C" __declspec(dllexport) const wchar_t*getName();
extern "C" __declspec(dllexport) FuncItem*     getFuncsArray(int*);
extern "C" __declspec(dllexport) void          beNotified(SCNotification*);
extern "C" __declspec(dllexport) LRESULT       messageProc(UINT, WPARAM, LPARAM);
extern "C" __declspec(dllexport) BOOL          isUnicode();   // always TRUE
```

Resolution order at load (`PluginsManager.cpp:141-172`): `isUnicode`, `setInfo`,
`getName`, `beNotified`, `messageProc`, then **`setInfo(_nppData)` is called**,
then `getFuncsArray` — so the *calls* the plugin actually receives land as
`isUnicode()` → `getName()` → `setInfo()` → `getFuncsArray()`, and
`beNotified`/`messageProc` are called from then on. **All six are
required:** the manager null-checks every pointer before use and *rejects* the
plugin on a missing one — `Missing "setInfo" function`, `Missing "getName"
function`, … — and a missing `isUnicode` (or one answering `FALSE`) is its
"This ANSI plugin is not compatible with your Unicode Notepad++." (`:141-143`). The
port records the same rejection with its own name in it —
`This ANSI plugin is not compatible with your Unicode Textoryx.` — because the
sentence names the application that refused, and that is this one
(`NppCore/include/NppProductName.h`).
`getFuncsArray` must also return a non-empty `FuncItem` array (`:171-172`).

---

## 4. The message channel — `NPPM_*`

`NPPMSG = WM_USER + 1000` (`Notepad_plus_msgs.h:53`); every message is
`#define NPPM_<NAME> (NPPMSG + <n>)` with a signature comment. A plugin sends
one with `::SendMessage(nppData._nppHandle, NPPM_<NAME>, wParam, lParam)` and
gets an `LRESULT` back. The host handles them in the big switch
(`NppBigSwitch.cpp`) and **relays** unknown ones to other plugins
(`PluginsManager::relayNppMessages` / `relayPluginMessages`,
`PluginsManager.cpp:739-795`).

~118 messages. The categories a plugin actually uses (representative, with the
reference's own offset):

| Category | Examples (offset) |
|---|---|
| Scintilla / view | `NPPM_GETCURRENTSCINTILLA` (+4), zoom, `NPPM_ZOOMIN/OUT` |
| Language | `NPPM_GETCURRENTLANGTYPE` (+5), `NPPM_SETCURRENTLANGTYPE` (+6) |
| Files / buffers | `NPPM_GETNBOPENFILES` (+7), `NPPM_GETBUFFERIDFROMPOS`, `NPPM_GETFULLPATHFROMBUFFERID` |
| Session | `NPPM_GETNBSESSIONFILES` (+13), `NPPM_GETSESSIONFILES` (+14), `NPPM_SAVESESSION` (+15) |
| Dialogs | `NPPM_MODELESSDIALOG` (+12, add/remove), `NPPM_DMMREGASDCKDLG` (dock) |
| Menu | `NPPM_GETMENUHANDLE` (+25, `NPPPLUGINMENU`/`NPPMAINMENU`), `NPPM_MENUCOMMAND` (+48), `NPPM_SETMENUITEMCHECK` |
| Status bar | `NPPM_SETSTATUSBAR` (+24) |
| Toolbar | `NPPM_ADDTOOLBARICON_FORDARKMODE` (+101), `NPPM_HIDETOOLBAR` (+70) |
| Config / IDs | `NPPM_GETPLUGINSCONFIGDIR` (+46), `NPPM_ALLOCATECMDID`, `NPPM_ALLOCATEMARKER`, `NPPM_ALLOCATEINDICATOR` |
| Dark mode / lang | `NPPM_ISDARKMODEENABLED`, `NPPM_GETNATIVELANGFILENAME`, `NPPM_INTERNAL_RELOADNATIVELANG` |
| Tab | `NPPM_SETTABCOLOUID` / tab-color + pin messages |

Reserved id ranges the host hands out (`resource.h:457-485`):

| Range | Base | Limit |
|---|---|---|
| Plugin menu commands | `ID_PLUGINS_CMD` 22000 | (one per FuncItem, in load order) |
| Plugin-allocated command ids | `ID_PLUGINS_CMD_DYNAMIC` 23000 | 24999 |
| Scintilla markers | `MARKER_PLUGINS` 1 | 15 |
| Scintilla indicators | `INDICATOR_PLUGINS` 9 | 20 |

---

## 5. The notification channel — `NPPN_*`

`NPPN_FIRST = 1000` (`Notepad_plus_msgs.h:1092`); 32 notifications, each a
`#define NPPN_<NAME> (NPPN_FIRST + <n>)`. The host **broadcasts** each one to
every plugin's `beNotified` as a *copy* of the `SCNotification`
(`PluginsManager::notify`, `PluginsManager.cpp:697-736`); after
`NPPN_SHUTDOWN` no further notification is sent (`_noMoreNotification`,
`:728-730`).

Full list (offset from `NPPN_FIRST`): `READY` +1, `TBMODIFICATION` +2,
`FILEBEFORECLOSE` +3, `FILEOPENED` +4, `FILECLOSED` +5, `FILEBEFOREOPEN` +6,
`FILEBEFORESAVE` +7, `FILESAVED` +8, `SHUTDOWN` +9, `BUFFERACTIVATED` +10,
`LANGCHANGED` +11, `WORDSTYLESUPDATED` +12, `SHORTCUTREMAPPED` +13,
`FILEBEFORELOAD` +14, `FILELOADFAILED` +15, `READONLYCHANGED` +16,
`DOCORDERCHANGED` +17, `SNAPSHOTDIRTYFILELOADED` +18, `BEFORESHUTDOWN` +19,
`CANCELSHUTDOWN` +20, `FILEBEFORERENAME` +21, `FILERENAMECANCEL` +22,
`FILERENAMED` +23, `FILEBEFOREDELETE` +24, `FILEDELETEFAILED` +25,
`FILEDELETED` +26, `DARKMODECHANGED` +27, `CMDLINEPLUGINMSG` +28,
`EXTERNALLEXERBUFFER` +29, `GLOBALMODIFIED` +30, `NATIVELANGCHANGED` +31,
`TOOLBARICONSETCHANGED` +32. (`Notepad_plus_msgs.h:1093-1288`.)

---

## 6. Menu / toolbar / dialog / config integration

- **Menu** (`PluginsManager::initMenu` + `addInMenuFromPMIndex`,
  `PluginsManager.cpp:576-641`): the Plugins popup (`MENUINDEX_PLUGINS` = 10,
  `resource.h:800`) gains a leading separator, then (when the admin dialog is
  enabled) `Plugins Admin...` + a separator; each plugin is inserted as an
  `MF_POPUP` sub-menu titled with its `getName`/module name, and its
  `FuncItem`s become that sub-menu's rows — a `NULL _pFunc` is an
  `MF_SEPARATOR`, a `_pShKey` appends the accelerator text and registers a
  `PluginCmdShortcut`. Each row's command id is `ID_PLUGINS_CMD + n`.
- **Toolbar:** `NPPM_ADDTOOLBARICON_FORDARKMODE` (+101) registers a plugin
  command's icon pair (light + dark); `NPPM_HIDETOOLBAR` (+70) shows/hides.
- **Dialogs:** `NPPM_MODELESSDIALOG` (+12) registers/unregisters a plugin's
  modeless dialog so it still receives Tab/Ctrl-C/Ctrl-V; `NPPM_DMMREGASDCKDLG`
  docks it as a panel (`DockedWidgetData`, old name `tTbData`).
- **Config:** `NPPM_GETPLUGINSCONFIGDIR` (+46) returns the per-user config dir
  (`<userPath>/plugins/Config`, or `<root>/Config` in local mode) — a plugin
  writes its own settings there (typically an `.ini`); the host does not
  interpret them.
- **Crash safety:** every plugin call is wrapped; an exception or fault raises
  `pluginCrashAlert` / `pluginExceptionAlert` (`PluginsManager.h:143-157`)
  instead of taking the host down.

---

## 7. The macOS-port design (Phase 62; §7.7 = what Phases 63-64 shipped, §7.8 = what is not served yet)

The model is a **message-passing C ABI**, not a GUI framework — which is exactly
what ports cleanly. The design keeps the Windows semantics 1:1 and swaps only
the *device* pieces.

### 7.1 Plugin package — `.bundle`

| Windows | macOS port |
|---|---|
| `<root>/<Name>/<Name>.dll` | `<root>/<Name>.bundle/Contents/MacOS/<Name>` (Mach-O dylib) + `Contents/Info.plist` |
| `LoadLibraryEx` + `GetProcAddress` | `dlopen(dylibPath, RTLD_NOW)` + `dlsym` (Tier-2) |
| `__declspec(dllexport)` | `extern "C"` + default visibility (no attribute needed) |
| scan `<root>/*/`, skip `Config`/`disabled` | same walk over `<root>/*.bundle`, skip `Config`/`disabled` |

`<root>` is the port's plugin dir **`<userPath>/plugins`**
(`NppAppDefaults._pluginRootDir`, created at boot when missing). **Tier-3 shift
from the reference:** Windows keeps the packages in the install dir
(`<nppPath>\plugins`, `Parameters.cpp:1329-1330`), but a macOS app bundle is
code-sealed and read-only in `/Applications`, so the packages move to the user
config dir — the folder that already holds `%APPDATA%\Notepad++\plugins` on
Windows (`Parameters.cpp:1352-1358`) and the one Plugins Admin (Phase 68) will
install into. A package moved to `disabled/` is skipped, exactly as on Windows,
and so is `Config`/`config` (case-insensitive, like the reference's `_wcsicmp`).

### 7.2 The six exports — unchanged shapes

The six functions keep their **exact** signatures and call order. On macOS they
are plain `extern "C"` symbols resolved with `dlsym`; `isUnicode` still answers
`TRUE` (the port is Unicode-only, like the reference since the ANSI build died).
`SCNotification`, `FuncItem`, `ShortcutKey`, `NppData` are portable structs —
they cross the boundary unchanged (wide strings stay `wchar_t*`).

### 7.3 `NppData` — opaque handles + a send seam

The three `HWND`s have no Cocoa analogue, so `NppData` carries **opaque
handles** plus the one thing a plugin actually does with them — send a message:

```c
struct NppData {
    void*  _nppHandle;              // opaque: the host's main controller
    void*  _scintillaMainHandle;    // opaque: primary editor
    void*  _scintillaSecondHandle;  // opaque: secondary editor
    LRESULT (*_sendMessage)(void* handle, UINT msg, WPARAM wParam, LPARAM lParam);
};
```

`_sendMessage` **is** `SendMessage` for the port: a plugin calls
`nppData._sendMessage(nppData._nppHandle, NPPM_X, w, l)` where Windows called
`SendMessage(nppData._nppHandle, NPPM_X, w, l)`. The host implements it as a
thin trampoline into the same `NppBigSwitch`-equivalent dispatch the built-in
menu uses (Tier-2). The Scintilla handles stay opaque because a plugin only ever
passes them back through `_sendMessage` (or to Scintilla's own
`SCI_*`/`SCNotification` path, which is already portable).

**As shipped (Phase 64)** — `Sources/App/NppPluginMessages.mm`. The three handles
are the dispatcher and the two `NppEditorView` objects, bridged as `void*`, and
the trampoline routes by **identity**:

| handle | answers |
|---|---|
| `_nppHandle` == the dispatcher | the `NPPM_*` switch (`pluginMessage:handle:wParam:lParam:`) |
| `_scintillaMainHandle` / `_scintillaSecondHandle` == that view | `-execute:withW:withL:` — the whole `SCI_*` surface, so `SCI_GETTEXTLEN` really reads that view |
| anything else | `0`, `DefWindowProc`'s answer |

Matching by identity is not a nicety: `(__bridge id)` on a pointer the host never
handed out (a plugin's own counter, a stale handle) retains garbage and faults,
whereas Windows' `SendMessage` only asks the kernel whether the `HWND` is live.
The pointer comparison is that lookup.

### 7.4 Message ids — a fixed base, same offsets

`WM_USER` is Win32-only, so the port defines its own base and keeps **every
`NPPM_*`/`NPPN_*` offset identical** to the reference, so Windows plugin source
compiles against the port by changing only `SendMessage` → `_sendMessage`:

```c
#define kNppPluginMsgBase 0x0400       // WM_USER — the reference's own value
#define NPPMSG   (kNppPluginMsgBase + 1000)
#define NPPN_FIRST 1000                // unchanged — these are absolute ints
```

The `NPPN_*` values are already absolute (`1000 + n`) and need no base at all.
`kNppPluginMsgBase` is `WM_USER` **itself**, so the choice is not a free one to
make: `NppCore/include/NppNotepadPlusMsgs.h` defines all **118 `NPPM_*`** ids and
all **33 `NPPN_*`** codes with the reference's exact values — including the 12
`RUNCOMMAND_USER`-based ids (`RUNCOMMAND_USER = WM_USER + 3000` = `4024`, so
`NPPM_GETFULLCURRENTPATH` = 4025 … `NPPM_GETCURRENTLINESTR` = 4036) — verified id
by id against `Notepad_plus_msgs.h` (0 mismatches). `kNppWmCommand` (`0x0111`)
and
`LINKTRIGGERED` (`kNppPluginMsgBase + 555`, `NppConstants.h:31`) complete the set
a plugin's `messageProc` can see.

### 7.5 Menu / toolbar / dialog / config — the port's own surfaces

**As shipped (Phase 64)**, except where marked *planned*:

- **Menu:** the Plugins popup (`NppMenuIndexPlugins` = 10) is built from the
  model. `initMenu` runs the registration **once** at boot (the reference's
  `Notepad_plus.cpp:539`), assigning `ID_PLUGINS_CMD + n`, honouring the
  `NULL _pFunc` separator, `_init2Check` and `_pShKey`; the popup itself is
  **re-rendered before every open** (`menuNeedsUpdate:` →
  `-rebuildPluginsMenuRegion:`), the Tier-2 counterpart of the reference keeping
  its `HMENU` alive. Two visible differences, both intentional: the `&`
  mnemonics are consumed the way `InsertMenu` consumes them, and the reference's
  `"\tCtrl+Shift+J"` suffix is dropped because the row carries a real
  `keyEquivalent` AppKit draws in its own column.
- **The menu handles (`NPPM_GETMENUHANDLE`, Phase 87).** The reference answers an
  `HMENU` (`NppBigSwitch.cpp:1899-1907`); this platform has no `HMENU`, and no
  `GetMenuItemCount` to call on one if it had, so the message answers the object
  that *is* the menu — the same decision `NppData::_nppHandle` already makes (§7.3).
  `NPPPLUGINMENU` answers the live Plugins `NSMenu`: the object the menu bar tracks
  when the user opens Plugins, and the counterpart of the `GetSubMenu` call whose
  answer *is* `_hPluginsMenu` (`PluginsManager.cpp:623`). `NPPMAINMENU` answers the bar: one `NSMenu` whose
  thirteen items carry the thirteen live popups as their submenus, so the walk
  `GetSubMenu(hMenu, MENUINDEX_*)` does there works here, and the eleventh submenu
  is the same object as the `NPPPLUGINMENU` answer. Anything else answers the
  reference's `NULL`. A port-native plugin walks the answer with AppKit
  (`numberOfItems`, `title`, `submenu`), and `-tag` is the `IDM_`/`ID_PLUGINS_CMD`
  command id `GetMenuItemID` answers there — which is how a plugin finds the row the
  host assigned it. Two halves of the reference's contract this port does **not**
  match: the reference builds its plugin rows once per process, so an `AppendMenu`
  a plugin makes on the handle survives, while this port rebuilds the popup from the
  model before every open (`-rebuildPluginsMenuRegion:`), so rows a plugin inserts
  last until the next open; and the reference's `NSMenu` counterpart is drawn, while
  the bar object exists to be walked — the bar the user sees is `NppMenuBarView`.
- **Check state:** the manager keeps the checks (`_pluginMenuChecks`, written by
  `_init2Check` and `NPPM_SETMENUITEMCHECK`, read by `validateMenuItem:`), because
  the reference's store for them is the `HMENU` itself (`CheckMenuItem`,
  `PluginsManager.cpp:610`, `NppBigSwitch.cpp:3301-3306`) and this port has no
  persistent menu to write them into. So `NPPM_SETMENUITEMCHECK` is the channel for
  ticking a row even though `NPPM_GETMENUHANDLE` now hands the row out: setting
  `state` on the `NSMenuItem` a plugin walked to is undone by the next validation
  pass. A plugin that uses only `SETMENUITEMCHECK` behaves identically on both.
- **Toolbar / docking:** a plugin's dockable panel is a seam, not a window. The
  plugin hands the host an `NSView *` it created as `hClient`, and the container
  adopts it the way `SetParent` re-parents the reference's child window
  (`DockingCont.cpp:126-136`): the host owns the container, the caption, the tab
  strip and the layout, the plugin draws, sizes and receives events in its own
  view, and its own child controls work. `hIconTab` is an `NSImage *`.
  `NppPluginDocking.h` carries the record and the `NppPluginDockNotifications`
  protocol a plugin's view answers to receive the `DMN_*` notifications the
  reference sends at the plugin's window, and `NppCore/include/wincompat/Docking.h` is the opt-in
  alias for source that writes the Windows header name. All six `NPPM_DMM*`
  messages are answered (Phase 88): the four that name the panel by its handle take
  and answer the plugin's own pointer, `NPPM_DMMREGASDCKDLG` takes the record, and
  `NPPM_DMMVIEWOTHERTAB` takes the name. `qa/phase88` is the worked example.
  `NPPM_ADDTOOLBARICON_FORDARKMODE` is not waiting on anything: the port's toolbar
  draws `NSImage`s it owns, so there is no icon handle for a plugin to hand over
  (§7.8).
- **Dialogs:** `NPPM_MODELESSDIALOG` has no analogue: the port's dialogs are
  `NSWindow`s whose key handling AppKit owns, so there is no per-dialog accelerator
  table to register into, and the parameter is an `HWND` the plugin created (§7.8).
- **Config:** `NPPM_GETPLUGINSCONFIGDIR` answers `<userPath>/plugins/Config` and
  `NPPM_GETPLUGINHOMEPATH` `<userPath>/plugins`, both with the reference's
  length-then-copy semantics (`NppBigSwitch.cpp:3324-3360`: ask for the size, then
  copy into a buffer at least that long, `TRUE` on success). The reference's
  install-side `<nppDir>\plugins\config\` folds into that one user folder — the
  shape its own local mode takes (`Parameters.cpp:1339-1340`, Tier-3). The folder
  is created at boot, and it is where the plugin index
  (`nppPluginList.json`) is copied **if absent**; the host still never interprets
  the contents, same as Windows.
- **Crash safety:** a load failure is recorded in `loadErrors()` and drained into
  one `NSAlert` through the host seam; **"Yes"** moves the bundle to
  `<root>/disabled`, the folder the scan already skips.

### 7.6 Tier map (summary — full rows land in `docs/PLATFORM_MAPPING.md`)

| Mechanism | Tier | macOS equivalent |
|---|---|---|
| The six-export C ABI, `FuncItem`/`ShortcutKey`/`SCNotification` | **2** | verbatim structs + `extern "C"` symbols |
| `LoadLibraryEx`/`GetProcAddress` | **2** | `dlopen`/`dlsym` on the bundle dylib |
| `.dll`-in-a-folder | **2** | `.bundle` (dylib + `Info.plist`) |
| `SendMessage(_nppHandle, NPPM_*, …)` | **2** | `NppData._sendMessage` trampoline |
| `WM_USER + 1000` base | **2** | `kNppPluginMsgBase = 0x0400` — `WM_USER`'s own value, so the ids are value-identical |
| Three `HWND`s in `NppData` | **3** | opaque `void*` handles, routed by identity |
| `__declspec(dllexport)` | **3** | default visibility |
| HMENU menu insertion | **2** | `NSMenu` rebuilt from the model on every open |
| `CheckMenuItem` / the menu's own check state | **2** | the manager's check set + `validateMenuItem:` |
| `GetDlgCtrlID(hwndFrom)` in the synthetic `SCN_PAINTED` | **4** | `idFrom = 0` — no control-id concept |
| `HMENU`/`HICON`-handing APIs (`NPPM_ADDTOOLBARICON_FORDARKMODE`, the `DMM*` panel family) | **4** | no icon handle to accept and no docked window to name: the panel messages are relayed and the icon one is a decision this port states — both in §7.8. `NPPM_GETMENUHANDLE` left this row in Phase 87: it answers the `NSMenu` that is the menu, because an object is what a handle means on this platform (§7.5) |
| `darkMessageBoxW` crash/exception boxes | **1** | `NSAlert` via the host seam |
| `FindFirstFile` scan + `Config`/`disabled` skip | **2** | directory walk, same skips |
| `<nppPath>\plugins` as the scan root | **3** | `<userPath>/plugins` — the bundle is code-sealed (see §7.1) |
| `<plugins>\config\` as the plugin config dir | **3** | `<userPath>/plugins/Config` — one folder for both the reference's config dirs, created at boot |
| `getBinaryArchitectureType` pre-check + the ARM64/32/64-bit messages | **4** | `dlopen` fails an arch mismatch by itself; `dlerror()` is the message |
| The Lexilla external-lexer plugin branch | **4** | the port's lexers are linked into `LexillaLib` |
| ANSI mode / `isUnicode == FALSE` | **4** | dead — Unicode-only, answers `TRUE` |
| Deprecated `NPPM_GETOPENFILENAMES_DEPRECATED` / `NPPM_ADDTOOLBARICON_DEPRECATED` | **4** | kept as no-op aliases for source compat |
| UAC `wingup` elevation for Plugins Admin | **4** | no elevation concept — the dialog's operations are in-process file moves |
| `nppPluginList.dll`'s `IDR_PLUGINLISTJSONFILE` + `nlohmann::json` | **3** | the plain `nppPluginList.json` (the reference's own debug form) shipped in the bundle + `NppMiniJson`, a strict RFC 8259 reader with `at()` throwing like nlohmann |
| `VS_FIXEDFILEINFO` as the package's version | **3** | `CFBundleShortVersionString`; a missing key leaves the version untouched (the reference's `doesFileExist` guard shape) |
| `VERSION_INTERNAL_VALUE` as Notepad++'s version | **3** | `nppReportedVersionString()` — one number for the gate and `NPPM_GETNPPVERSION` |
| The Authenticode chain over `nppPluginList.dll` / `gup.exe` | **4** | nothing to sign or verify; its purpose is served by Install/Update being disabled (§7.7) |
| `gup.exe` — the out-of-process updater | **2** | the moves happen in-process, then `IDM_FILE_EXIT` + an `NSWorkspace` relaunch |
| Install / Update (download + run third-party code) | **4** | **visible but permanently disabled** — the phase's one deliberate deviation |

### 7.7 What Phases 63-66 shipped (the loader, the host, the index + dialog, the example plugin)

`NppCore/include/NppPluginInterface.h` + `NppCore/{include/NppPluginsManager.h,
src/NppPluginsManager.cpp}` implement §7.1-7.3's load path, and the app boots it
where the reference does (`Notepad_plus.cpp:536-540`, `-bootstrapPlugins`):

- **Scan** — `opendir`/`readdir` over `<root>`, `"."`/`".."`/`Config`/`disabled`
  skipped case-insensitively, only a `<Name>.bundle` **directory** is a package,
  candidates collected first then loaded in order (`PluginsManager.cpp:317-360`,
  `:505-509`).
- **Load** — `dlopen(<bundle>/Contents/MacOS/<Name>, RTLD_NOW | RTLD_LOCAL)`;
  `RTLD_LOCAL` is the counterpart of the reference's private `LoadLibrary`
  namespace, and a failure contributes `dlerror()`'s own text.
- **Register** — the six exports in the reference's exact resolution order with
  its **verbatim** rejection texts, then `setInfo(_nppData)`, then
  `getFuncsArray` (non-empty required). `_loadedDlls` + `isInLoadedDlls` give
  the already-loaded guard; `disable()` short-circuits the scan; the dtor
  `dlclose`s (`FreeLibrary`'s counterpart).
- **Failures are recorded, not boxed** — `loadErrors()` holds what the reference
  would have raised; Phase 64 raises it through `NppNotepadPlusHost` (one alert,
  *Yes* = move the bundle to `<root>/disabled`).
- **Two port seams** for testability: `registerPlugin` (a `dlsym` stand-in, so
  every rejection text is pinned without shipping a broken dylib per case) and
  `clearPlugins`.
- **The fixture** — `TestFixtures/plugins/NppTestPlugin.cpp`, built by the
  `NppTestPlugin` **`bundle`** target into a genuine
  `NppTestPlugin.bundle/Contents/{MacOS/NppTestPlugin,Info.plist}`. It exports
  exactly the six symbols plus test-only probes, records the host's call order,
  keeps what `setInfo` handed it, and can answer `isUnicode() == FALSE` or an
  empty command table via `NPP_TEST_PLUGIN_MODE`. It is never linked or
  embedded; the suite copies it into a temp root and loads it for real.

**Phase 64** then made those handles answer (`Sources/App/NppPluginMessages.{h,mm}`
+ the `NppCommandDispatcher` `(Plugins)` category):

- **The handles are live** — `setInfo` now receives the dispatcher and the two
  editor views, and `_sendMessage` reaches the real `NPPM_*` switch and the real
  Scintilla engines (§7.3's routing table).
- **The menu** — `initMenu` / `addInMenuFromPMIndex` / `renderMenuInto` over a
  `PluginsMenuTarget` seam, the reference's id arithmetic and row order
  (`PluginsManager.cpp:575-641`), `runPluginCommand` for the `22000..22999`
  range and the `WM_COMMAND` relay for the dynamic range
  (`NppCommands.cpp:4406-4414`).
- **The messages** — 49 `NPPM_*` cases served: the buffer family (lang/encoding/
  format get+set, id↔tab-pos, current buffer), the `RUNCOMMAND_USER` path family,
  the current view/line/column/word/index queries, the language name/desc pair,
  `MENUCOMMAND`/`MSGTOPLUGIN`/`DOOPEN`/`ACTIVATEDOC`/`SWITCHTOFILE`,
  `GETNBOPENFILES`/`GETBOOKMARKID`/`MAKECURRENTBUFFERDIRTY`/`SETSTATUSBAR`/
  `SAVECURRENTFILE`/`SAVEALLFILES`, the shortcut pair,
  `SETMENUITEMCHECK` and the three allocators (+ `ALLOCATESUPPORTED_DEPRECATED`).
  `GETMENUHANDLE` is *not* in that 49: Phase 64 gave it a `case` that answered the
  reference's failure value for every input, and it has been served since Phase 87 (§7.5).
  `wParam = id` on the dynamic-range `WM_COMMAND`, the `wParam == 0` "buffer is
  large enough" rule, and the relay tail: an unhandled id answers `0` to its
  sender and still reaches every plugin's `messageProc` (`NppBigSwitch.cpp:4599`).
- **The notifications** — `notify` with a per-plugin copy of the `NMHDR` and the
  `_noMoreNotification` latch after `NPPN_SHUTDOWN`; **30 of the 32 codes** fire
  at the reference's own sites with the reference's own payloads; plus the whole
  `WM_NOTIFY` relay, so every `SCN_*` reaches the plugins with its struct body
  before the app's own handler sees it (`NppBigSwitch.cpp:2468-2481`), and the
  synthetic `SCN_PAINTED`/`LINKTRIGGERED`.
- **The rest of the surface** — `getShortcutByCmdID`/`removeShortcutByCmdID`
  (the Shortcut Mapper's plugin page), the marker/indicator/command allocators,
  `getLoadedPluginNames` in Debug Info, the load-failure alert with its
  *disable* button, and `IDM_SETTING_OPENPLUGINSDIR` → the real root.

**Phase 65** added the config + index layer (`NppCore/src/NppMiniJson.cpp`,
`NppPluginList.cpp`, `NppPluginsAdminDialog.{h,mm}`):

- **The dirs** — `<userPath>/plugins/Config` is created at boot, the index is
  copied there from the bundle **only when absent**, and
  `NPPM_GETPLUGINSCONFIGDIR` answers it (§7.5).
- **The index** — the same `nppPluginList.json` the reference ships (version
  1.9.8, 186 plugins), read by `NppMiniJson` into `NppPluginUpdateInfo` records
  with the reference's all-or-nothing rule: a record missing one of the eight
  mandatory properties, or carrying a five-part version, is dropped.
- **The gate** — `NppPluginsManager::loadPlugins(dir, available, incompatible)`
  runs `PluginsManager.cpp:374-425` for every package the scan finds: equal
  version → Notepad++ must sit in `npp-compatible-versions`; older **and** an
  `old-versions-compatibility` pair → the first interval must name the package
  and the second Notepad++. Both rejections land in the **Incompatible** tab with
  the reference's two warning texts verbatim, and the plugin does not load. With
  no index the gate has no opinion and everything loads (`:377`).
- **The dialog** — `Plugins Admin...` in the Plugins popup (the reference's row
  order: Test Plugin, separator, **Plugins Admin**, separator, Open Plugins
  Folder), five tabs, the `switchDialog` matrix, `searchInPlugins`, the
  `describe()` panel, the five builders, and the repository link.
- **The operations** — Deactivate / Activate move the `.bundle` between
  `<root>` and `<root>/disabled`, Remove moves it to the Trash, both end in the
  verbatim `NeedToRestartToLoadPlugins` box and then quit + relaunch.
  **Install and Update stay visible but permanently disabled**: the port does not
  download and execute third-party machine code on the user's behalf, and the
  signature chain that authorises it on Windows has no macOS counterpart. The
  repository link hands the user the release; everything else in the dialog is
  live.
- **The importer** — `Import Plugin(s)...` takes `.bundle` packages through an
  `NSOpenPanel` and applies the reference's rules: flat copy to
  `<root>/<Name>.bundle`, replace the whole package rather than merge it, never
  copy a package onto itself, and the restart box only when something moved.

- **Phase 66 — the example plugin, and the four host rules it proved.**
  `SamplePlugin/` is the official `plugintemplate` ported (§8.1), built as the
  `NppSamplePlugin.bundle` target and installed by `qa/phase66/run.sh` into the
  real plugin root (§8.5). Loading a plugin with a *history* — the same package
  the boot loaded, a host that had already run its shortcut chapters, a menu that
  had already been rebuilt — exposed four things no staged fixture could see:
  **the check store dies with the plugin set** (`-setPluginsManager:` and
  `-runPluginsMenuModelPass` empty it, because the reference's tick is a bit in
  the plugin's own submenu and the submenu dies with it, `NppBigSwitch.cpp:3301-3306`);
  **the plugin relay runs after the host's own pass** over the same notification
  (`NppBigSwitch.cpp:2468-2481` — an `NPPM_SETSTATUSBAR` from an `SCN_UPDATEUI`
  handler must land on top of `updateStatusBar`, `NppNotification.cpp:499-502`);
  **the shortcuts chapter keeps `_pluginCommands`** — `NppParameters::load()`
  touches neither it nor `_pluginCustomizedCmds` (`Parameters.cpp:1675-1729`), so
  clearing them at the port's re-run seam dropped a plugin's own `ShortcutKey`
  rows, its Shortcut Editor rows and its menu accelerators; and **`CommunicationInfo`
  exists** — `NPPM_MSGTOPLUGIN` had no payload struct until the sample answered a
  second plugin's question (`NppNotepadPlusMsgs.h`, §8.4).
- **`NPP_QA_SKIP_SELFTEST=1`** (QA-only) leaves the launch-time suite out. The
  suite exercises the exit path, `NPPN_SHUTDOWN` sets the one-way
  `_noMoreNotification` latch (`PluginsManager.cpp:726-730`), and from then on the
  process delivers nothing to any plugin — so a screenshot harness that wants to
  photograph a plugin's *reaction* has to launch without that history.

### 7.8 The `NPPM_*` the port does not serve

The reference's `process` answers 118 ids; the port serves 104 and **relays the
other 14** — each one still reaches every plugin's `messageProc`, and the sender
gets `0`, exactly what a plugin sees today for a message no one handles. The
per-message list, with a reason beside each, is generated rather than typed:
`qa/phase83/audit.py` parses the same switch this document describes, and
`python3 qa/phase83/release.py docs` writes its verdicts into the api-gap block of
`docs/HANDOVER.md`. So a message that starts or stops being served has to move the
handover's table in the same change, or the gate fails. What belongs here is the
shape of the 14, because "not served" comes in three kinds and they are nowhere near
equally worth waiting for:

| group | ids | what it means for an author |
|---|---|---|
| no value to pass in, and none to hand back | `NPPM_MODELESSDIALOG`, `NPPM_CREATESCINTILLAHANDLE` | the parameter, or the answer, is an `HWND` of a window the plugin made and the host agreed to name. There is no such window here, and a stub that pretended otherwise would answer `TRUE` about a window that does not exist. The four `NPPM_DMM*` messages that used to sit beside these are answered since Phase 88: the handle they name is the `NSView *` the plugin handed over as `hClient`, so the panel a plugin registers is the panel it can show, hide, redraw and look up |
| this port decided it cannot serve it | `NPPM_ADDTOOLBARICON_FORDARKMODE`, `NPPM_DARKMODESUBCLASSANDTHEME`, `NPPM_CREATELEXER`, `NPPM_GETEXTERNALLEXERAUTOINDENTMODE`, `NPPM_SETEXTERNALLEXERAUTOINDENTMODE`, `NPPM_GETWINDOWSVERSION` | **do not wait.** Each is a decision this port made and states in its own words, in `PORT_IMPOSSIBLE` in `qa/phase83/audit.py`; that table is what generates the reason column of the handover's table. `NPPM_GETWINDOWSVERSION` is the one to read first, because it is the one a well-meaning implementer would "fix" by answering `0x0603` — and a version number is a plugin's licence to take a Windows code path this platform cannot walk |
| the reference deprecated it | `NPPM_ADDTOOLBARICON_DEPRECATED`, `NPPM_DESTROYSCINTILLAHANDLE_DEPRECATED`, `NPPM_GETENABLETHEMETEXTUREFUNC_DEPRECATED`, `NPPM_GETOPENFILENAMES_DEPRECATED`, `NPPM_GETOPENFILENAMESPRIMARY_DEPRECATED`, `NPPM_GETOPENFILENAMESSECOND_DEPRECATED` | the reference's own comment says so, and its comment is the authority here rather than this port's judgement. The ids stay defined so Windows plugin source still compiles unchanged |

The four `IS*HIDDEN` queries and the four `HIDE*` toggles used to sit in this
section, and so did the Document List pair, the session and file operations, the
settings-path and native-language queries, `NPPM_ENCODESCI` and `NPPM_DECODESCI`.
Phase 86 served them, which is the whole difference between this section's two
former halves — "portable, and the port has the state already" was a promise about
work, and Phase 86 turned out to be that work rather than a mechanism that had to be
invented first. Phase 87 served `NPPM_GETMENUHANDLE`, which had been the table's
fifth kind: a `case` that answered the reference's failure value for every input, so
a plugin could not tell "this host has no menu" from "this host has no menus at
all". Phase 88 served the last kind that was waiting on work rather than on a
decision — the six `NPPM_DMM*` messages, which needed the seam §7.5 describes before
the handle they name could hold a value at all. What is left above is the three
kinds, and none of them is a `case` that would read as support from the outside: the
reference's own comment deprecates 6, 6 are this port's own rulings written in its own
words, and 2 take or answer an `HWND` the reference's own comment names, which this
platform has no value for. What the three phases did not touch is what is left.

**One notification** has no site here: `NPPN_EXTERNALLEXERBUFFER` needs external
lexers loaded as plugins, which the port does not do (Tier-4 — the external-lexer
group above). `NPPN_CMDLINEPLUGINMSG` used to be the other one, but Phase 69 landed
the `--plugin=` command line and it fires now (`AppDelegate.mm:1112`). Every other
code in the reference's enum fires in the port: **31 of the 32**.

---

## 8. What a plugin author writes (the guide, condensed)

1. Build a dylib that exports the six `extern "C"` functions (§3). At minimum
   `getName` + `getFuncsArray`; the rest may be empty bodies.
2. Package it as `<Name>.bundle/Contents/MacOS/<Name>` + an `Info.plist`
   (§7.1) and drop it in the plugins dir.
3. In `setInfo`, keep the `NppData` (especially `_sendMessage`).
4. Drive the editor: `nppData._sendMessage(nppData._nppHandle, NPPM_*, w, l)`
   (§4). Read state with the `NPPM_GET*` family; change it with `NPPM_SET*` /
   `NPPM_MENUCOMMAND`.
5. React to the world: implement `beNotified` and switch on the `NPPN_*` codes
   (§5) — `NPPN_READY` is the "you may now query the host" gate.
6. Add menu rows by returning them from `getFuncsArray` (`_pFunc` = your
   callback, `_pShKey` = optional accelerator) (§6).
7. Persist settings by writing a file into the dir `NPPM_GETPLUGINSCONFIGDIR`
   returns (§6) — `<userPath>/plugins/Config`, which the host creates at boot, so
   the folder exists before your `setInfo` runs. Ship a default config by reading
   it from your own bundle: the host copies only `nppPluginList.json` there.
8. Allocate your own command ids / markers / indicators with the
   `NPPM_ALLOCATE*` messages so you never collide with the host (§4 ranges).

A Windows plugin needs **only** two changes to build here: `SendMessage(…)` →
`nppData._sendMessage(…)` (or a one-line shim), and the `.dll` → `.bundle`
package. Everything else — the structs, the message ids, the notification codes
— is byte-identical.

### 8.1 The worked example (`SamplePlugin/`)

`SamplePlugin/` is the official template —
[`github.com/npp-plugins/plugintemplate`](https://github.com/npp-plugins/plugintemplate)
— ported, not a port-invented demo. `readme.FIRST`'s four steps keep their
numbers and their files, so an author who knows the template finds the same
places:

| Template | This folder |
|---|---|
| `PluginDefinition.h` — STEP 1 the name, STEP 2 the command number | `SamplePlugin/PluginDefinition.h` |
| `src/PluginDefinition.cpp` — STEP 3 the command bodies, STEP 4 the notification reaction | `SamplePlugin/PluginDefinition.cpp` |
| `NppPluginDemo.cpp` — the plugin template's own file, in the template repo rather than either checkout here — the six exports + `DllMain` | `SamplePlugin/NppSamplePlugin.mm` |

The template's two demo commands behave as they do on Windows: `hello()` sends
`IDM_FILE_NEW`, asks `NPPM_GETCURRENTSCINTILLA` which view is current and puts
`Hello, Textoryx!` in it with `SCI_SETTEXT`; `helloDlg()` is the template's one
`MessageBox(NULL, …, MB_OK)`, which is the only line in the whole folder that
cannot be portable C++ — it goes through a five-line `NSAlert` in the `.mm`
(caption → `messageText`, text → `informativeText`, `MB_OK` → one **OK**).

Three rows are added after them, one per part of the API the template cannot
reach without a dialog of its own: `&Document Info` (the host's getters +
`NPPM_GETNPPVERSION` + `SCI_*`, summarized into `STATUSBAR_DOC_TYPE`),
`&Caret Watcher` (a checked row that keeps reacting: `NPPM_SETMENUITEMCHECK`, a
line marker + `SCI_SETMARGINMASKN`, and the `SCN_UPDATEUI` readout into
`STATUSBAR_CUR_POS`, its `_init2Check` restored from the plugin's own file), and
`&Write Config File` (the two-call `NPPM_GETPLUGINSCONFIGDIR` + a `key=value`
file). So `nbFunc = 6` for five commands plus the `NULL` separator at index 2:
the separator is **counted in `nbFunc` and in the table walk**, and excluded only
from `commandCount()` — the rule that makes `addInMenuFromPMIndex` skip a row
without a function (`PluginsManager.cpp:596-600`).

Two naming facts worth copying deliberately: `getName()` answers
`Textoryx Sample Plugin` while the module is `NppSamplePlugin.bundle` — the
popup title comes from the name and Debug Info + `NPPM_MSGTOPLUGIN` from the
module, and MIME Tools (`mimeTools.dll`) is the reference's own example of the two
differing — and the version Debug Info shows is `CFBundleShortVersionString`, the
Tier-3 counterpart of the DLL's file-version resource, so `MARKETING_VERSION` in
the build file is what a plugin's version line says.

### 8.2 Building and installing a plugin

The plugin is a `type: bundle` target with `PRODUCT_NAME: NppSamplePlugin`, and
the app lists it as a dependency with `link: false, embed: false` — the build
produces the package next to the `.app` without putting it *inside* the `.app`,
which is what makes it installable by hand:

    xcodebuild -project Textoryx.xcodeproj -scheme Textoryx \
      -configuration Debug -destination 'platform=macOS' \
      ENABLE_DEBUG_DYLIB=NO build
    cp -R build/Products/Debug/NppSamplePlugin.bundle \
      "$HOME/Library/Application Support/Textoryx/plugins/"

Xcode's `bundle` product type already lays the package out the way the loader
scans for it — `<Name>.bundle/Contents/MacOS/<Name>` + `Info.plist` (§7.1) — so
the target sets nothing but the name, the identifier and the version. A plugin
**never links the host**: the host's services arrive through the handles
`setInfo` hands over, so the only framework here is AppKit for the `NSAlert`.
Restart the app (the reference does not scan mid-session either); the plugin's
`setInfo` runs before `getFuncsArray`, which is why anything that needs the
config dir — reading a settings file to decide a row's `_init2Check` — belongs in
`setInfo`.

The settings file is the plugin's own: write it into the folder
`NPPM_GETPLUGINSCONFIGDIR` names, and be ready for the host's shutdown
notification and its unload path to arrive in either order — the sample writes
from the command, from `NPPN_SHUTDOWN` **and** from the bundle's destructor.

### 8.3 Two Darwin traps that cost a whole debugging session

Both are invisible on Windows, both come from `swprintf`, and both are in the
sample as comments where an author will meet them:

1. **`%s` in a *wide* format string takes `char*`.** `swprintf(buf, n, L"dir:
   %s", dir.c_str())` with a `std::wstring` compiles and prints garbage; the wide
   argument wants `%ls`. Every host-facing path in the sample uses `%ls`.
2. **A character the C locale cannot encode makes `swprintf` fail and leave the
   buffer empty** — with no return-value check, a plugin just shows an empty
   status bar. An em dash in a `wchar_t` format string is enough. The sample's
   format strings stay ASCII (the same rule the port's own strings follow) and it
   does not call `setlocale`; a plugin that really needs locale-dependent
   formatting must check `swprintf`'s return value, not assume it wrote.

### 8.4 Plugin-to-plugin: `CommunicationInfo`

`NPPM_MSGTOPLUGIN` is the reference's plugin-to-plugin channel, and its payload is
`CommunicationInfo` (`NppNotepadPlusMsgs.h`, at the message):

```c
struct CommunicationInfo {
    long internalMsg;        // a private id, the two plugins' own agreement
    const wchar_t *srcModuleName;  // who is asking, its module name
    void *info;              // the payload — a pointer both sides agree on
};
```

The host looks at **none** of the numbers: it matches `wParam`'s module name
against its loaded plugins' `_moduleName` (exact match, case-sensitive — the
bundle's file name, *not* `getName()`), passes `lParam` through **untouched** —
unlike `beNotified`, which gets a copy of the `SCNotification`, this channel hands
the callee the sender's own pointer, which is what lets it write a reply back
through `info` — and answers TRUE if the call was delivered. The callee's
return value is ignored, which is why the sample answers a private
`kSampleMessageGetVersion` by filling `info` and returning nothing: delivery and
success are different questions on Windows too. An unknown module name answers
FALSE, the callee is not called at all, and a plugin must not touch `info` after
its `beNotified` returns (`PluginsManager.cpp:757-789`).

### 8.5 Proving a plugin: `qa/phase66/run.sh`

The harness is the install test, and it is deliberately not a suite: it installs
the real package into the real `<userPath>/plugins`, launches once per mode
(`NPP_QA_PHASE66=<mode>`), photographs what each mode leaves on screen, asserts
the `.ini` round-trips **across** launches, then uninstalls and refuses to call
the run good unless the plugin tree and `session.xml` are byte-identical to the
snapshots it took first. Run `./qa/phase66/run.sh` and read
`qa/phase66/README.md` for the ten modes. It is also the pattern for any later
plugin phase, including the two rules it needs: launch with
`NPP_QA_SKIP_SELFTEST=1` (§7.7's latch note), and stop the snapshot timer before
photographing dirty documents.

### 8.6 Migrating a Windows plugin: `docs/PLUGIN_MIGRATION.md`

§8 is the guide for writing a plugin **here**. The guide for bringing one **from
Windows** is its own document, `docs/PLUGIN_MIGRATION.md` (Phase 67), because the
questions are different: not "what is the API" but "what has to change in a file
that already works". It is proved, not written on assumptions —
`TestFixtures/plugins-winstyle/` is a plugin written in Windows idiom
(`<windows.h>`, `TEXT()`, `TCHAR`, `::SendMessage`, `__declspec(dllexport)`, a
`DllMain`) carried over with only the edits the guide lists, built through one
special setting (`NppCore/include/wincompat/` on the header search path), loaded by
the suite's `p67:` block (35 checks) and photographed by `qa/phase67/run.sh`
(7 modes) after a real `cp -R` install.

The summary, for someone deciding whether to bother:

| | |
|---|---|
| the compile-time names | the opt-in `wincompat/` layer answers `<windows.h>`, `PluginInterface.h` and `Notepad_plus_msgs.h` — decorations, the message scalars, `TCHAR`/`TEXT()`, and the four pure `lstr*` helpers. It provides **no** Win32 function, so the compiler enumerates the real migration surface (§3) |
| the one call that changes | `::SendMessage` — a 3-line global function forwarding to `NppData::_sendMessage` keeps every call site working, for the host **and** the two view handles (§4) |
| the mechanical list | `DllMain` → constructor/destructor, the `.def` deleted, `\` → `/` + `wchar_t` → UTF-8, `.dll` → `.bundle`, the version resource → `CFBundleShortVersionString`, and `SCI_*` wanting UTF-8 `char*` on both platforms (§5) |
| what `messageProc` gets | three things: `NPPM_MSGTOPLUGIN`, `WM_COMMAND` for the `NPPM_ALLOCATECMDID` range, and the relay tail of every un-answered `NPPM_*` (§6) |
| what has no answer | the six window-shaped families (§7), and the Tier-4 list (§14) |

Two facts from that document belong here too, because they are host behaviour
rather than author advice: `NppData::_sendMessage` dispatches on the handle it is
given, so one seam serves the host's `NPPM_*` switch and Scintilla; and
`NPPM_SETSTATUSBAR` text is **clipped to its part**, as `DrawText` clips it on
Windows — the port drew part text unclipped until Phase 67, so a long plugin string
overprinted the neighbouring parts (`docs/PLATFORM_MAPPING.md`, `StatusBar.cpp:125-128`
+ `:156`).

---

## 9. Phase roadmap (where this is heading)

| Phase | Delivers |
|---|---|
| 62 | the design + this guide |
| **63 ✅** | `PluginsManager` port — scan / `dlopen` / register / disable (`NppPluginInterface.h`, `NppPluginsManager.{h,cpp}`, the boot wiring, the `NppTestPlugin.bundle` fixture + the suite's 54 checks — see §7.7) |
| **64 ✅** | plugin menu + `NPPM_*`/`NPPN_*` integration — the live handles, `initMenu`/`addInMenuFromPMIndex`/`renderMenuInto`, `runPluginCommand`, the 49-case `NPPM_*` switch + the relay tail, the fan-out at 30 codes + the `SCN_*` relay, the id/marker/indicator allocators, `getLoadedPluginNames`, the load-failure alert (+48 checks — see §7.7, §7.8) |
| **65 ✅** | plugin config + import/index — `NppMiniJson` + `NppPluginList` (the index, `NppVersion`, the interval parsers, `describe()`, `NppPluginViewList`'s two views), the `:374-425` compatibility gate with both verbatim warnings, `NppPluginsAdminDialog` (five tabs, `switchDialog`, the search, the five builders, the in-process Deactivate/Activate/Remove + relaunch, Install/Update disabled by design), the importer + `NeedToRestartToLoadPlugins`, `plugins/Config` created + the index copied if absent, `NPPM_GETPLUGINSCONFIGDIR` (+125 checks — see §7.7) |
| **66 ✅** | the example plugin + the install harness — `SamplePlugin/` (the `plugintemplate` ported: 4 STEPS, 5 commands + the `NULL` separator, `nbFunc = 6`, `⌥⇧⌘D/C/W`, the `NppSamplePlugin.ini` round-trip + `_init2Check` restore) as the `NppSamplePlugin.bundle` target, `CommunicationInfo` at `NPPM_MSGTOPLUGIN`, the four host rules the sample exposed (check-store lifetime, the `WM_NOTIFY` tail order, `_pluginCommands` surviving the shortcut chapters, the Phase-64 suite's restore), `qa/phase66/run.sh` (install → 10 modes → `.ini` → uninstall → tree + `session.xml` verified) (+55 checks — see §7.7, §8.1-8.5) |
| **67 ✅** | the migration guide — `docs/PLUGIN_MIGRATION.md` (14 sections, every claim executed), the opt-in `NppCore/include/wincompat/` name layer (`windows.h` / `PluginInterface.h` / `Notepad_plus_msgs.h`), `TestFixtures/plugins-winstyle/` + the `NppWinStylePlugin.bundle` target (a Windows-idiom plugin with only the guide's `STEP A`-`STEP G` edits), the suite's 35 `p67:` checks, `qa/phase67/run.sh` (install → 7 modes → `.ini` → uninstall → tree + `session.xml` verified), and the `NPPM_SETSTATUSBAR` part clip (`StatusBar.cpp:125-128` + `:156`) — see §8.6 |
| **86 ✅** | the messages nobody answered — 48 new `NPPM_*` cases (the four `IS*HIDDEN` queries, the four `HIDE*` toggles, the Document List pair, the session and file operations, the settings-path and native-language queries, `NPPM_ENCODESCI`/`NPPM_DECODESCI` and the rest), the surface from 49 to 97 of 118, and the audit's per-message reason column that generates HANDOVER's api-gap table |
| **87 ✅** | `NPPM_GETMENUHANDLE` — the live Plugins `NSMenu` and a durable bar whose thirteen items carry the thirteen live popups, with the reference's `NULL` for any other choice, proved by a plugin that walks what it was handed (`qa/phase87`) |
| **88 ✅** | the plugin-hosted dockable panel — `NppCore/include/NppPluginDocking.h` (the record, the `CONT_*` ids, the `NppPluginDockNotifications` protocol) + the `NppCore/include/wincompat/Docking.h` alias, `NppPluginDockPanel` as the host's adapter, the six `NPPM_DMM*` cases, the `DMN_*` notifications delivered to the plugin's own view, and `qa/phase88` (register → read back → float → re-dock → close both ways → the `<PluginDlg>` round trip) — see §7.5 |

Nothing in §7.8 is left waiting on work: 104 of the 118 are answered, and the 14
that are not are unanswered by a decision the audit states per message — the
reference's own comment deprecates 6, 6 are this port's own rulings written in its own
words, and 2 take or answer an `HWND` the reference's own comment names.
`NPPM_GETMENUHANDLE`
was answered by Phase 87 with the menu itself — the `NSMenu` the bar tracks, where
the reference hands out the `HMENU` (`NppBigSwitch.cpp:1899-1907`), so a plugin can
walk the Plugins popup and the thirteen top-level menus through the answer — and the
six `NPPM_DMM*` messages by Phase 88 with the plugin's own `NSView *` as the handle
they name.

## 9. The bridged road — Windows PE plugins, carried in-app (Phase 110)

The six exports above are the ABI a *native* plugin answers. The owner's
commission of 2026-12-25 adds a second road beside it: a Windows PE plugin
runs, unmodified, inside a Wine helper process, and the application carries
its calls as a second provider (`NppPluginBridge`, Phase 110; the shape was
measured on real plugins in Phase 109, `qa/phase109`).

* **The stub** (`qa/phase109/stubhost.c`, shipped in the bundle as
  `Resources/bridge/stubhost.exe`) resolves the same six exports from the PE
  image, hands the plugin an `NppData` whose handles are the stub's own hidden
  windows, and forwards every Win32-range message the plugin sends — `NPPM_*`
  or Scintilla — over a loopback socket as a raw code. It announces its plugin
  path with `HELLO` at connect, because connection order is not spawn order.
* **The app** answers those codes against the LIVE editor: Scintilla codes go
  into the active `NppEditorView` — the buffer the user is typing in — and the
  `NPPM` model answers what it can, logging the rest as `UNIMPL` so the
  missing surface is a measurement, not a guess.
* **The heap rule** for string-returning messages: the bridge sends the string
  by value (`STR <text>`), the stub allocates the UTF-16 copy on the Wine heap,
  the plugin frees it with its own `free()`. No pointer crosses the boundary.
  `NPPM_GETPLUGINSCONFIGDIR` — the message a plugin page-faulted on in Phase
  109 when it received a zero — is answered by it, verified by that plugin
  surviving the call (`qa/phase110`, `heap-rule crash=0`).
* **Isolation** is a process boundary by design: a stub that dies — a faulted
  plugin, Wine's own temper — is marked down and logged; the app, the document
  and the other stubs do not feel it. Proven by a real page fault in Phase 109
  and re-proven in the app in Phase 110.
* **The native road is untouched by law.** `NppPluginsManager` keeps loading
  Mach-O bundles exactly as before; the bridge is a second provider beside it,
  named in `<settingsDir>/bridge.json`, and a missing Wine or bridge.json
  leaves the native path carrying on alone. A plugin is native-first,
  bridged-second, never bridged by default.
* **Wine ships inside the artifact** (the owner's amendment of 2026-12-25):
  `tools/embed_wine.py` extracts the pinned official build into the bundle's
  `Resources/wine` with its manifest and the LGPL notice beside it, and the
  directory stays replaceable by the owner. The repository does not carry the
  binary.

What the bridged road does not yet carry: command completion against a real
host surface (a plugin's command that waits on the menu/host model waits —
Phase 111's routing), Plugins Admin provenance and the install road
(Phase 112), and dialog islands under the app's window discipline
(Phase 113). Each is named in `docs/PLUGIN_BRIDGE_PLAN.md` with its gates.
