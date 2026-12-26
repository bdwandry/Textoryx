# Migrating a Windows plugin to the macOS port

**Phase 67.** The contract a Notepad++ plugin has always had — six `extern "C"`
exports, a `FuncItem` table, `NPPM_*` down and `NPPN_*` up — is unchanged here
(`docs/PLUGIN_API.md` §1-§6). What changes is the ground underneath it: the module
is a Mach-O bundle instead of a DLL, the host is an AppKit app instead of a window,
`wchar_t` is 4 bytes instead of 2, and there is no window procedure to fan `WM_*`
messages out of.

This document is the whole migration, in the order an author meets it. Every
claim in it is compiled and executed, not inferred:

| proof | what it is |
|---|---|
| `TestFixtures/plugins-winstyle/` | a plugin written the way a **Windows** plugin is written — `<windows.h>`, `TEXT()`, `TCHAR`, `::SendMessage`, `__declspec(dllexport)`, a `DllMain` — carried over with **only** the edits below. Each edit is marked `STEP A`…`STEP G` in the source, and each `STEP` is a section here. |
| the `NppWinStylePlugin` target | builds it through exactly one special setting: `NppCore/include/wincompat/` on the header search path. That is the entire build-side migration (§3, §12). |
| the suite's `p67:` block | 35 checks that load the built bundle through the **real** loader and ask the host what the plugin did to it — the menu, the ids, the accelerators, the document, the status bar, the settings file. |
| `qa/phase67/run.sh` | installs that very package into the real plugin root, photographs seven modes, and refuses to call the run good unless the user's plugin tree and `session.xml` are byte-identical afterwards. |

Read `docs/PLUGIN_API.md` first if you have never written a plugin at all; this
file assumes you have, and only talks about what moves.

---

## 1. The diff, in one table

| Windows plugin | the port | section |
|---|---|---|
| `#include <windows.h>`, `"PluginInterface.h"`, `"Notepad_plus_msgs.h"` | the same three names, resolved by the opt-in `NppCore/include/wincompat/` layer | §3 |
| `::SendMessage(nppData._nppHandle, …)` | a 3-line global `SendMessage()` that forwards to `NppData::_sendMessage` — every existing call site keeps compiling | §4 |
| `DllMain(hInst, DLL_PROCESS_ATTACH/DETACH, …)` | `__attribute__((constructor))` / `__attribute__((destructor))` | §5.1 |
| a `.def` file, or `__declspec(dllexport)` on the six | `extern "C"` + default visibility; the `.def` is deleted and `__declspec(x)` is a no-op macro | §5.2 |
| `GetModuleFileName(hInst, …)`, `\` separators, `_tfopen`, `wchar_t` handed to the C library | `dladdr` / `NPPM_GETPLUGINHOMEPATH` + the module name, `/`, `fopen` on a UTF-8 path, and an explicit `wchar_t` → UTF-8 step | §5.3 |
| `<tchar.h>`, `lstrcmpi`, `CharLower`, `_stricmp` | only the pure helpers are mapped (`lstrcpy`/`lstrlen`/`lstrcat`/`lstrcmp` → the `wcs*` twins); the **linguistic** comparisons are deliberately absent | §5.4 |
| `foo.dll` in `NPPM_MSGTOPLUGIN`, the Debug Info list and `shortcuts.xml` | `foo.bundle` — the package's file name, in every one of those places | §5.5 |
| the DLL's file-version resource | `CFBundleShortVersionString` in the bundle's `Info.plist` | §5.6 |
| `SCI_*` with a `TCHAR` buffer | UTF-8 `char*` — Scintilla's API is byte-based on **both** platforms, and the template's own comment says so | §5.7 |
| `MessageBox`, `SetTimer`, `GetTempPath`, `ShellExecute`, … | no shim: the compiler stops at the name, and §5.8 maps it | §5.8 |
| `WM_COMMAND`, `WM_COPYDATA`, `WM_TIMER`, `WM_DROPFILES` in `messageProc` | exactly three things arrive; the rest have no counterpart and their names are left undefined so a `case` for one is a compile error | §6 |
| dark-mode subclassing, modeless-dialog registration, an external lexer, a Windows version number | the host's own surfaces, or nothing to answer; the `NPPM_*` are relayed and answer `0`. The menu (`HMENU`) and docking are served since Phases 87 and 88 | §7 |
| `swprintf(buf, n, L"…%s…", wideArg)` | `%ls`, ASCII-only literals, and the return value checked — Darwin's `swprintf` fails on both counts | §8 |
| `ShortcutKey{true,true,false,'S'}` | the same struct, the same fields, rendered ⌘⌥S — and ⌘⌥S is already Save As | §9 |
| `NPPN_*` | unchanged, and 31 of the 32 fire here | §10 |
| `NPPM_SETSTATUSBAR` | the same six parts, clipped to the part like `DrawText` clips | §11 |
| the VS project | a `type: bundle` target (or any dylib build) + `cp -R` into the plugin root | §12 |

Nothing else in a plugin needs to change. The structs, the field names and order,
the message ids, the notification codes, the `&` mnemonic in `_itemName`, the
`NULL`-`_pFunc` separator row, the `MAX_PATH`-sized buffers: all of it is the
reference's, byte for byte.

---

## 2. What does not change (the contract)

`NppCore/include/NppPluginInterface.h` is the reference's `PluginInterface.h:28-72`
with the field names, the field order and the `typedef` shapes kept, so a plugin's
source compiles against it unchanged:

```c++
struct NppData
{
	HWND _nppHandle = nullptr;              // HWND _nppHandle
	HWND _scintillaMainHandle = nullptr;    // HWND _scintillaMainHandle
	HWND _scintillaSecondHandle = nullptr;  // HWND _scintillaSecondHandle
	LRESULT (*_sendMessage)(HWND handle, UINT msg, WPARAM wParam, LPARAM lParam) = nullptr;
};
```

`HWND`, `UINT`, `WPARAM` and `LPARAM` are the port's own typedefs in
`NppPluginInterface.h` — `void*`, `unsigned int`, `uintptr_t`, `intptr_t` — and the
wincompat layer (`§3`) typedefs the same four again, identically, which is what lets
a translation unit include both headers.

The three handles are `void*` instead of `HWND`, and `_sendMessage` is the one
field the port adds. Everything else on that list — `FuncItem` (`_itemName[64]`,
`_pFunc`, `_cmdID`, `_init2Check`, `_pShKey`), `ShortcutKey` (`_isCtrl`, `_isAlt`,
`_isShift`, `_key`), the six exports and their signatures, `CommunicationInfo` —
is the same object with the same layout.

The numbers are the same numbers. The reference derives everything from `WM_USER`
(1024): `NPPMSG` is `WM_USER + 1000` = **2024**, so `NPPM_MENUCOMMAND` is 2072 and
`NPPM_GETCURRENTSCINTILLA` is 2028. The port spells the base as
`kNppPluginMsgBase 0x0400` in `NppNotepadPlusMsgs.h` because there is no
`<windows.h>` to take it from, and keeps every offset: the same 2072, the same
2028. `NPPN_FIRST` is 1000, so `NPPN_READY` is 1001 and `NPPN_BUFFERACTIVATED` is
1010 on both. `ID_PLUGINS_CMD` is 22000 on both, and the host hands out the plugin
rows from it in the reference's order.

**Of the reference's 118 `NPPM_*` ids the port answers 98 and relays the other 20**
(§7, and `docs/PLUGIN_API.md` §7.8 for the group-by-group reasons). A relayed
message still reaches every plugin's `messageProc` and the sender gets `0`, which
is what a plugin sees today on Windows for a message nobody handles. **Of the 32
`NPPN_*` codes 31 fire here** (§10).

---

## 3. Getting the headers to resolve

A Windows plugin's first three lines are usually

```c++
#include <windows.h>
#include "PluginInterface.h"
#include "Notepad_plus_msgs.h"
```

`NppCore/include/wincompat/` makes those three names resolve, so the file's first
lines never have to change. It is **opt-in by construction**: nothing in the port's
own build puts that directory on its header search path, and a plugin rewritten the
native way (`SamplePlugin/`) includes `NppPluginInterface.h` directly and never
sees it.

| wincompat header | what it is |
|---|---|
| `windows.h` | the decorations (`__cdecl`, `__stdcall`, `WINAPI`, `__declspec(x)`, the SAL annotations) as nothing at all; the message scalars (`HWND`→`void*`, `UINT`, `DWORD`, `WPARAM`, `LPARAM`, `LRESULT`, `BOOL` with `TRUE`/`FALSE`); `TCHAR` = `wchar_t` and `TEXT(x)` → `L##x`; `MAX_PATH` 260; `WM_USER` 0x0400 and `WM_COMMAND` 0x0111; and four pure helpers — `lstrcpy`/`lstrlen`/`lstrcat`/`lstrcmp`, which in a Unicode Windows build *are* `wcscpy`/`wcslen`/`wcscat`/`wcscmp` |
| `PluginInterface.h` | an alias for `NppPluginInterface.h`, plus the six `extern "C"` declarations the reference's own file carries (`PluginInterface.h:65-72`) |
| `Notepad_plus_msgs.h` | an alias for `NppNotepadPlusMsgs.h` (all 118 ids + `CommunicationInfo`), plus `enum LangType` from `NppConstants.h:256` and the three enums the reference's file also declares (`ExternalLexerAutoIndentMode`, `winVer`, `Platform`) so a plugin that merely names them still compiles |

`menuCmdID.h` and `Scintilla.h` need no alias — the port ships its own copies with
the same values, on the same search path.

**What the layer refuses to provide, and why.** It satisfies compile-time *names*
that provably carry no Win32 behaviour. It does not provide:

* **any Win32 function.** `MessageBox`, `GetModuleFileName`, `SetTimer`,
  `PostMessage`, `LoadLibrary`, `GetTempPath`, `FindFirstFile`, `_tfopen`,
  `ShellExecute`, `CreateProcess`, `GetEnvironmentVariable` — a plugin that calls
  one gets a compile error naming the function, and §5.8 maps that name. That is
  the whole migration surface, enumerated by the compiler rather than by a grep
  the author might get wrong.
* **`WM_*` ids the port does not deliver.** Defining `WM_COPYDATA` or `WM_TIMER`
  would let a `case` compile that can never fire — a silent bug instead of a
  compile error. §6 is the honest list of what a `messageProc` sees.
* **the window-manager types** (`WNDCLASS`, `MSG`, `PAINTSTRUCT`, `HFONT`, `HDC`,
  `HMENU`). A plugin holding one of those is holding a window it no longer has;
  §7 says what replaced it.
* **`lstrcmpi`.** Win32's is a linguistic, locale-dependent compare that
  `wcscasecmp` only approximates. Case-insensitive matching is a decision, not a
  rename, so the name stays undefined and the author has to make it.
* **`DllMain`'s vocabulary** (`LPVOID`, `DLL_PROCESS_ATTACH`). A `DllMain` that
  compiles and is never called is the worst possible outcome of a migration, so
  §5.1's guard is the reference's own `_WIN32`, not a fake.

---

## 4. The `::SendMessage` seam

The reference's host **is** a window, so a plugin's
`::SendMessage(nppData._nppHandle, NPPM_x, w, l)` is an ordinary OS call. Here the
host is an `NSObject` with no window procedure to message, and `setInfo` handed over
a function pointer instead.

The whole fix is one global function — which is what lets the `::` spelling, and
every existing call site, keep working:

```c++
// TestFixtures/plugins-winstyle/NppWinStylePlugin.cpp, STEP B
inline LRESULT SendMessage(HWND h, UINT m, WPARAM w, LPARAM l)
{
	return nppData._sendMessage != nullptr ? nppData._sendMessage(h, m, w, l) : (LRESULT)0;
}
```

`::SendMessage` looks the name up in the global namespace, which is where this is.
Three lines, and both of a plugin's channels work through it: the host handle and
the two **view** handles, because the trampoline dispatches on the handle it is
given — `_nppHandle` enters the same switch the built-in menu drives, and a view
handle enters Scintilla.

Two habits worth keeping from the template: check `_sendMessage` before calling it
(a plugin's command can in principle run before `setInfo`), and treat the return
value as the reference does — `NPPM_GET*` messages answer `TRUE`/`FALSE` or a
length, and `0` means "nobody answered".

---

## 5. The mechanical edits

### 5.1 `DllMain` → the constructor/destructor pair

```c++
// Windows
BOOL WINAPI DllMain(HINSTANCE hinstDLL, DWORD fdwReason, LPVOID lpvReserved)
{
	if (fdwReason == DLL_PROCESS_ATTACH)  pluginInit();
	else if (fdwReason == DLL_PROCESS_DETACH) pluginCleanUp();
	return TRUE;
}
```
```c++
// the port — same two moments, run by dyld on dlopen / dlclose
__attribute__((constructor)) static void loaded()   { pluginInit(); }
__attribute__((destructor))  static void unloading() { pluginCleanUp(); }
```

Keep the pair behind the `_WIN32` guard the fixture keeps, so the same file still
builds on Windows. `DLL_THREAD_ATTACH`/`DLL_THREAD_DETACH` have no twin and no
meaning: a Mach-O constructor runs once per image, and a plugin that wants thread
notification owns the threads.

**Nothing in either of them may talk to the host.** `setInfo` has not run when the
constructor fires, and by the time the destructor runs `NPPN_SHUTDOWN` has already
been delivered — the reference's own latch (`PluginsManager.cpp:726-730`) means the
host stops delivering notifications after it. The fixture's destructor writes its
settings file, which is the one thing that still works, and the suite pins both
halves: the file is rewritten on unload, and the next `dlopen` reads it back in
`setInfo`.

### 5.2 The `.def` file and `__declspec(dllexport)`

Delete the `.def`. A Mach-O dylib exports its default-visibility C symbols by
itself, and the host resolves them by name with `dlsym` — in the reference's order
(`isUnicode` → `setInfo` → `getName` → `beNotified` → `messageProc` →
`getFuncsArray`, `PluginsManager.cpp:141-172`), and **all six are required**: a
missing one is the same load failure the reference records
(`Missing "messageProc" function`), not a warning. `__declspec(dllexport)` survives
as the no-op macro it must be, so the Windows spelling can stay in the source.

`isUnicode()` must answer `TRUE`. The port is Unicode-only, as the reference has
been since 8.0; answering `FALSE` earns the reference's rejection, word for word
except for the name of the program doing the refusing:
`This ANSI plugin is not compatible with your Unicode Textoryx.`

### 5.3 Paths: the two folders, `/`, and the `wchar_t` → UTF-8 step

`NPPM_GETPLUGINSCONFIGDIR` and `NPPM_GETPLUGINHOMEPATH` answer the same two
folders with the same two-call contract (first call `lParam == 0` for the count of
`wchar_t`, second call with a buffer of that + 1 for the copy, `TRUE` back "for the
retro-compatibility"):

| message | Windows | the port |
|---|---|---|
| `NPPM_GETPLUGINSCONFIGDIR` | `%APPDATA%\Notepad++\plugins\Config` | `~/Library/Application Support/Textoryx/plugins/Config` |
| `NPPM_GETPLUGINHOMEPATH` | `<install dir>\plugins` | `~/Library/Application Support/Textoryx/plugins` |

The plugin root is per-user here because a macOS `.app` is code-sealed — you cannot
drop a package inside it after signing (`docs/PLATFORM_MAPPING.md`, `docs/PLUGIN_API.md`
§7.1). The Config folder exists before your `setInfo` runs: the host creates both
at boot.

Then the three things that are not the same:

1. **Separators are `/`.** Anywhere the reference appends `L'\\'`, append `L'/'`.
2. **The C library takes bytes.** `fopen`, `open`, `stat`, `mkdir` all take a
   `char*`, so the `wchar_t` path the host answered has to be converted. `wcstombs`
   is the C-library answer and it works in the C locale — which means it answers
   `(size_t)-1` for a path it cannot encode, so check the value instead of trusting
   it (the family of trap §8 documents).
3. **`MAX_PATH` is a Windows habit, not a limit.** The port keeps the literal
   because plugins size their buffers with it and the host's own code keeps it too
   (`NppConstants.h:323`, `:389`); nothing here truncates at 260.

The fixture's `settingsPath()` is the whole recipe, and `qa/phase67/run.sh` pins it
against the **real** user paths: the file it writes names both folders the host
answered, character for character.

### 5.4 `<tchar.h>` and the comparisons

`TCHAR` is always `wchar_t` in a Unicode-only build, and `TEXT()`/`_T()` expand to
`L##x` here — which is why a whole file can stay in Windows idiom. `_tcslen`,
`_tcscpy`, `_tcscat`, `_tcsncmp` and `_stprintf` are mapped to their wide twins,
exactly as `<tchar.h>` maps them on Windows.

One difference matters and is not hidden: **`wchar_t` is 4 bytes here, 2 there.**
A plugin that treats a `wchar_t` buffer as UTF-16 — walking it in `uint16_t` steps,
handing it to a UTF-16 API, or measuring it in code units — is wrong here in a way
no compiler warning will catch. Treat it as a sequence of code points, which is
what it is.

And `lstrcmpi` is deliberately undefined (§3): a linguistic compare is a decision.

### 5.5 The module name: `.dll` → `.bundle`

The module name is the package's **file name**, and it is the address three things
route on:

* `NPPM_MSGTOPLUGIN` — the host matches `CommunicationInfo::srcModuleName`-style
  names against it, so `mimeTools.dll` becomes `mimeTools.bundle`;
* the `Debug Info` list, which prints it (without the suffix) plus the version;
* the `<PluginCommands>` rows of `shortcuts.xml`, which name the module.

`getName()` is a different thing and stays whatever it was: the popup's title. The
reference's own plugins have the two differ (MIME Tools: `Notepad++ MIME Tools` vs
`mimeTools.dll`), and the fixture keeps that shape on purpose
(`NppWinStyle Migrated` vs `NppWinStylePlugin.bundle`).

### 5.6 The version resource → `CFBundleShortVersionString`

The Debug Info line the reference builds from the DLL's file-version resource is
built here from the bundle's `CFBundleShortVersionString` — so in an Xcode build,
`MARKETING_VERSION` is what a plugin's version line says. The fixture sets
`MARKETING_VERSION 2.0.0` and the suite pins the exact string the host prints:

```
\r\n    NppWinStylePlugin (2.0.0)
```

This is a plugin-visible value only in Debug Info; a plugin that wants to tell
another plugin its version keeps its own constant, as the fixture does.

### 5.7 Scintilla's messages are byte-based — on both platforms

The template's own comment on its `SCI_SETTEXT` line is the authority:

> `// Scintilla control has no Unicode mode, so we use (char *) here`

`SCI_SETTEXT` and friends take UTF-8 `char*`. That is not a port quirk; it is
Scintilla's API on Windows too. What the port changes is only how easy it is to get
wrong: `LPARAM` swallows any pointer, so passing a `TCHAR` buffer **compiles**, and
Scintilla then reads it as bytes and stops at the first NUL. The fixture did that on
its first run and the document came back containing the single character `N`.

```c++
const std::string textUtf8 = toUtf8(text);            // wchar_t -> UTF-8
::SendMessage(view, SCI_SETTEXT, 0, reinterpret_cast<LPARAM>(textUtf8.c_str()));
```

The rule: **`NPPM_*` payloads are `wchar_t*`, `SCI_*` payloads are UTF-8 `char*`.**
`NPPM_SETSTATUSBAR`, `NPPM_GETPLUGINHOMEPATH`, `NPPM_GETCURRENTLANGUAGENAME` and the
rest of the host's family take wide buffers; every `SCI_*` message takes bytes, and
the port's `_sendMessage` passes `uptr_t`/`sptr_t` straight through, so the raw-`SCI_*`
codecs (`NPPM_ENCODESCI`/`NPPM_DECODESCI`) have nothing to marshal here: they are served,
and each answers the encoding its buffer ended at rather than rewriting text the port
never holds in a code page (§7.8).

### 5.8 The Win32 calls, mapped

The wincompat layer leaves these undefined on purpose. This is the map, and each
row is the same mapping the port's own host code uses (the `docs/PLATFORM_MAPPING.md`
column cites the phase that proved it):

| the plugin calls | what to write here |
|---|---|
| `MessageBox(NULL, text, caption, MB_OK)` | `NSAlert` in a `.mm` — caption → `messageText`, text → `informativeText`, `MB_OK` → one **OK** (`SamplePlugin/NppSamplePlugin.mm` is the five-line version). ✅19 ✅20 |
| `GetModuleFileName(hInst, buf, n)` | `dladdr((const void *)&someFunctionInThisImage, &info)` for the package path, or `NPPM_GETPLUGINHOMEPATH` + the module name for the location the host loaded it from. There is no module handle. |
| `SetTimer` / `KillTimer` | `dispatch_source_t` on the main queue, or an `NSTimer` — the port's own snapshot timer is the same substitution. ✅24 |
| `PostMessage(hwnd, WM_APP+n, …)` (defer work to the pump) | `dispatch_async(dispatch_get_main_queue(), ^{ … })` |
| `GetTempPath` | `NSTemporaryDirectory()`, or `confstr(_CS_DARWIN_USER_TEMP_DIR, …)` from C |
| `FindFirstFile` / `FindNextFile` | `opendir`/`readdir` + `stat` (the port's own walker is `nppGetMatchedFileNames`). ✅28 |
| `_tfopen(p, L"r")` | `fopen` on the UTF-8 form of `p` (§5.3) |
| `ShellExecute` a URL / reveal a file | `NSWorkspace openURL:` / `activateFileViewerSelectingURLs:`. ✅13 ✅31 |
| `CreateProcess` | `posix_spawn`, or `NSWorkspace` for "open it the way Finder does" |
| `LoadLibrary` / `GetProcAddress` / `FreeLibrary` | `dlopen` / `dlsym` / `dlclose` |
| `GetEnvironmentVariable` | `getenv` |
| `OutputDebugString` | `NSLog` / `os_log`. ✅ |
| `CreateMutex` / `WaitForSingleObject` / `CRITICAL_SECTION` | `std::mutex` / `std::condition_variable` |
| `GetCurrentThreadId` | `std::this_thread::get_id`, or `pthread_self` |
| `GetLastError` / `FormatMessage` | `errno` / `strerror` |

A plugin that touches none of these — most of them, for a plugin that only drives
the editor and writes a settings file — needs nothing from this table.

---

## 6. What `messageProc` actually receives

On Windows a plugin's `messageProc` is wired into the main window's message pump,
so it sees `WM_COMMAND` and everything else that is relayed. Here there is no pump
to tap, and exactly three things arrive:

| arrives | when | reference |
|---|---|---|
| `NPPM_MSGTOPLUGIN` (2071) | the host already matched the module name, so only the named plugin is called — and **the sender is not skipped**, which makes a self-send a working round trip | `NppBigSwitch.cpp:3406-3409`, `PluginsManager.cpp:764-800` |
| `WM_COMMAND` (0x0111) | an id from the range `NPPM_ALLOCATECMDID` handed out was run | `NppCommands.cpp:4411-4413` |
| every `NPPM_*` the host does **not** answer | the broadcast tail of the message dispatch, to every plugin, the sender included; the sender gets `0` | `NppBigSwitch.cpp:4599` |

That is the whole list. No `WM_COPYDATA`, no `WM_TIMER`, no `WM_DROPFILES`, no
`WM_SETTINGCHANGE`, no `WM_SIZE`: there is no window procedure to fan them out of.
A plugin that used `WM_COMMAND` for its own `NPPM_ALLOCATECMDID` ids keeps working;
a plugin that used it for something else will see only the dynamic-range ids, and
`NPPM_MSGTOPLUGIN`'s own messages still arrive because they are named by number.

The fixture counts all three kinds and reports them through its settings file, and
the suite drives one of each: a targeted `NPPM_MSGTOPLUGIN` (and one to a module
name nothing is loaded under, which must answer `FALSE` and must not call the
callee), an un-answered `NPPM_*` (`NPPM_GETWINDOWSVERSION` — relayed, §7), and a fresh
`NPPM_ALLOCATECMDID` id run through the host's command dispatch.

`messageProc` returning a value matters only for `NPPM_MSGTOPLUGIN`, where the
sender sees it. Everything else on the broadcast tail is discarded.

---

## 7. The window-shaped families

Every `NPPM_*` this port does not serve touches a window, and each one assumes an
addressable `HWND` or `HMENU` a plugin created and the host agreed to name. They are
recognised here and **relayed**: the sender gets `0`, exactly what a plugin sees today
for a message nobody handles, and the id still reaches every plugin's `messageProc`.
`docs/PLUGIN_API.md` §7.8 has the per-message list with the reason beside each; what
belongs here is what replaces each family, because that is the question a migrating
author asks. Two of the six families this section used to list are served since
Phase 86 — the Document List, and the two `SCI_*` codecs — the menu itself is served
since Phase 87, docking is served since Phase 88, and the dark-mode family is
served on its read side (`NPPM_ISDARKMODEENABLED`, `NPPM_GETDARKMODECOLORS`) and not on
its subclass-and-theme side:

| family | what assumed a window | what replaced it here |
|---|---|---|
| docking (`NPPM_DMMREGASDCKDLG`, `NPPM_DMMVIEWOTHERTAB`, `NPPM_DMMSHOW`, `NPPM_DMMHIDE`, `NPPM_DMMUPDATEDISPINFO`, `NPPM_DMMGETPLUGINHWNDBYNAME`) | a window the plugin created with `DialogBox`, which the container re-parented into itself, and the `HWND` of it as the handle the four show/hide/redraw/lookup messages name the panel by | **answered since Phase 88**, with the plugin's own `NSView *` in the role the `HWND` had. Fill a `DockedWidgetData` (`NppPluginDocking.h`, or `NppCore/include/wincompat/Docking.h` for source that writes the Windows header name), pass it as `NPPM_DMMREGASDCKDLG`'s `lParam` with `hClient` set to your view, and keep that pointer: it is what the other five messages name the panel by and what `NPPM_DMMGETPLUGINHWNDBYNAME` answers. `hIconTab` is an `NSImage *`, `pszModuleName` is required and is your bundle's file name — the key `config.xml`'s `<PluginDlg>` row is written under, which is how your panel comes back in the container the user left it in. The `DMN_*` notifications arrive on the view: answer whichever of the optional `NppPluginDockNotifications` methods you want, and return `NO` from `-panelShouldClose` to veto the close. `qa/phase88/probe/NppDockProbePlugin.mm` is 430 lines that do all of it |
| the menu itself (`NPPM_GETMENUHANDLE`) | an `HMENU` a plugin could walk and extend | **answered since Phase 87**, with the `NSMenu` that *is* the menu: the Plugins popup for `NPPPLUGINMENU`, a bar whose thirteen submenus are the thirteen live popups for `NPPMAINMENU`, the reference's `NULL` for anything else. Walk it with `numberOfItems`/`title`/`submenu`, and read a row's command id off `-tag` — that is `GetMenuItemID`. Two halves do not carry over: rows a plugin inserts do not survive the popup's rebuild before the next open, and a check belongs to `NPPM_SETMENUITEMCHECK`, not to the item's own `state` |
| toolbar icons (`NPPM_ADDTOOLBARICON_FORDARKMODE`, and the deprecated `NPPM_ADDTOOLBARICON_DEPRECATED`) | two `HICON`s for a button the host owner-draws | a plugin's rows come from `getFuncsArray` and its accelerator from `_pShKey`; the icon-set **number** is answered, so `NPPM_GETTOOLBARICONSETCHOICE` works |
| dark-mode theming (`NPPM_DARKMODESUBCLASSANDTHEME`) | subclassing the plugin's window procedure and applying UxTheme to it | `NppDarkMode` styles AppKit controls, and a plugin's window is AppKit's own and follows the appearance automatically |
| modeless dialogs (`NPPM_MODELESSDIALOG`) | a per-dialog accelerator table in the message loop | AppKit owns key handling for a plugin's own window (Tier-4) |
| an external lexer (`NPPM_CREATELEXER`, `NPPM_GETEXTERNALLEXERAUTOINDENTMODE`, `NPPM_SETEXTERNALLEXERAUTOINDENTMODE`) | a lexer compiled as a plugin, its `ILexer*` handed to `SCI_SETILEXER` | the port links its lexers into `LexillaLib` and never loads an external one |
| a Windows version (`NPPM_GETWINDOWSVERSION`) | a version number to branch on | there is no macOS answer, and the port does not invent one: answering `0x0603` would hand a plugin a licence to take a Windows path |

A plugin whose whole feature is one of these cannot be migrated by editing — it
needs the surface it assumed. Everything else a plugin does — drive the editor,
read the document, own menu rows, react to notifications, keep a settings file,
talk to another plugin — is served.

---

## 8. The two `swprintf` traps that cost a whole debugging session

Both are Darwin's C library, not the port, and both fail **silently**: the buffer
is left empty and the only symptom is that the string the plugin wrote is blank.
They were found writing the Phase-66 sample, and the fixture's format strings obey
them too.

1. **A wide argument in a wide format string needs `%ls`, not `%s`.** In
   `swprintf` the format is already wide, so `%s` means *narrow* — the `wchar_t *`
   you pass is read as a `char *`, and you get the first character of it (or
   garbage). `%ls` is the wide one. This is the mirror image of the `wprintf`-after-
   `printf` stream-orientation trap that bit the Phase-67 diagnostic host.
2. **A character the C locale cannot encode fails the whole call.** An em dash in
   a literal makes `swprintf` return `-1` and leave the buffer untouched, so the
   message the plugin meant to show is empty. Keep host-facing format strings in
   ASCII, and do not `setlocale` to work around it — that changes the process for
   every other plugin and for the host.

And the habit that turns either one from a mystery into a visible bug: **check the
return value.** Every `swprintf` in the fixture is inside `if (swprintf(…) > 0)`,
and `migratedHello()` returns early on failure rather than writing an empty
document.

```c++
// STEP F — the three rules in one call
wchar_t text[192] = { L'\0' };
if (swprintf(text, sizeof(text) / sizeof(*text),
             TEXT("NppWinStylePlugin %ls: the Windows source, unchanged"),
             NPP_WINSTYLE_VERSION) <= 0)
	return;
```

---

## 9. Accelerators: the same struct, the ⌘ rule, and the taken letters

`ShortcutKey` is unchanged, and its fields mean what they meant:
`{_isCtrl, _isAlt, _isShift, _key}`. What changed is the rendering rule the port
established in Phase 18 and applies to plugin rows in Phase 63:

| Windows | the plugin's row shows | note |
|---|---|---|
| `Ctrl` | ⌘ | the standing mapping — this is the one migration change a user sees |
| `Alt` | ⌥ | |
| `Shift` | ⇧ | |
| `Ctrl+Alt+Shift+K` | ⌘⌥⇧K | the fixture's `ShortcutKey{true, true, true, 'K'}` |

The port sets a real `keyEquivalent` + `keyEquivalentModifierMask` on the row, so
the shortcut is a native one — validated, conflict-checked and shown by AppKit —
rather than the reference's `"\tCtrl+Alt+Shift+K"` suffix string. The Shortcut
Editor still prints the Windows spelling (`Ctrl+Alt+Shift+K`), like the reference
does, and `shortcuts.xml` stays byte-interchangeable with a Windows install.

**Take a letter from the free set.** These are already bound in the reference's own
built-in table (`Parameters.cpp`, the rows whose `_isCtrl` and `_isAlt` are both
true), and a plugin that claims one takes the built-in's accelerator — the
accelerator table is rebuilt with the plugin rows **last**, so the plugin wins:

| taken | built-in |
|---|---|
| `Ctrl+Alt+S` | Save As… (`IDM_FILE_SAVEAS`, :117) |
| `Ctrl+Alt+I` | Find Increment (`IDM_SEARCH_FINDINCREMENT`, :257) |
| `Ctrl+Alt+B` | Select Matching Braces (`IDM_SEARCH_SELECTMATCHINGBRACES`, :262) |
| `Ctrl+Alt+F` | Fold Current Level (`IDM_VIEW_FOLD_CURRENT`, :363) |
| `Ctrl+Alt+R` / `Ctrl+Alt+L` | RTL / LTR (`IDM_EDIT_RTL`/`LTR`, :405-406) |
| `Ctrl+Alt+U` | Sentence Case Force (`IDM_EDIT_SENTENCECASE_FORCE`) |
| `Ctrl+Alt+Space` | Path completion (`IDM_EDIT_AUTOCOMPLETE_PATH`) |
| `Ctrl+Alt+Enter` | Insert Blank Line Above (`IDM_EDIT_BLANKLINEABOVECURRENT`) |
| `Ctrl+Alt+F3` | Volatile Find Next (`IDM_SEARCH_VOLATILE_FINDNEXT`) |

`Ctrl+Alt+Shift` + a letter is nearly untouched on both platforms, which is why the
sample takes ⌥⇧⌘D/C/W and the fixture takes ⌥⇧⌘K/Q. `qa/phase67/run.sh` checks the
submenu's log line contains `⌥⇧⌘K` and `⌥⇧⌘Q`, so a regression in the mapping is a
harness failure, not a screenshot someone might notice.

Three of the host's own rows are deliberately *not* ⌘-based (`Ctrl+Tab`,
`Ctrl+Alt+F`, `Ctrl+Alt+R/L` render with ⌃, because ⌘Tab is the app switcher and
⌘⇧… would not reach the app — `NppCommandDispatcher.mm:129-135`). Those are the
built-ins' adaptation, not a rule a plugin's `ShortcutKey` can express: the struct
has no way to ask for ⌃⌥, so a plugin asking for `Ctrl+Alt+F` gets ⌘⌥F.

A row with `_pShKey == nullptr` still registers: it gets a disabled
`PluginCmdShortcut` row, "so it can still be mapped" — the reference's own comment
(`PluginsManager.cpp:606-610`). The suite pins both halves.

---

## 10. The notifications that fire here

`beNotified` is unchanged, including the detail that the reference passes a **copy**
of the `SCNotification` ("to avoid the plugin change the data", `PluginsManager.cpp:689-719`)
— so mutating it is safe but pointless. 31 of the 32 codes fire in the port. The one
that does not:

| code | why not |
|---|---|
| `NPPN_EXTERNALLEXERBUFFER` | external lexers are not loaded as plugins here (Tier-4) |

`NPPN_CMDLINEPLUGINMSG` used to be in that table too: it needed the `--plugin=` command
line, and Phase 69 landed it.

Two facts about the sequence that a migrated plugin can rely on, because both are
the reference's:

* **`setInfo` runs at load, before `NPPN_READY`.** Anything that needs the views
  waits for `NPPN_READY`, exactly as on Windows.
* **`NPPN_SHUTDOWN` is a one-way latch.** After it, the host delivers nothing to
  any plugin for the rest of the process (`PluginsManager.cpp:726-730`). Save your
  state there, and also in the destructor, because the two paths have no
  guaranteed order and only one of them may be reachable — a plugin killed with
  SIGKILL gets neither, which is why the fixture's settings file is written by its
  write command too.

For `SCNotification`-carrying notifications the `updated` mask of `SCN_UPDATEUI`
travels in `SCNotification::position`, not in `nmhdr.position` — the same quirk as
on Windows, and the Phase-66 sample's caret watcher depends on it.

---

## 11. `NPPM_SETSTATUSBAR`, and the field it writes

The six part ids (`STATUSBAR_DOC_TYPE`, `…_DOC_SIZE`, `…_CUR_POS`,
`…_EOF_FORMAT`, `…_UNICODE_TYPE`, `…_TYPING_MODE`) are defined in
`NppNotepadPlusMsgs.h:75-80` with the reference's numbers, and `wParam` is the part
index. An empty string or a null pointer is refused with `FALSE`, as in the
reference.

Text longer than the part is **clipped at the part's right edge**. The reference
hands `DrawText` the part rect with `borders.between` added to the left and
`borders.vertical` taken off the right (`StatusBar.cpp:125-128`, `:156`), and
`DrawText` clips to what it is given; a plugin writing a long sentence to
`STATUSBAR_DOC_TYPE` is therefore truncated by the field, not painted over the
the next part's text. The port drew with `drawAtPoint:` and no clip, so a long plugin
string overprinted its neighbours — fixed in this phase, with the same inset and the
same `borders.vertical` the divider already uses. The shots are the proof: in
`qa/phase67/port-hello.png` the plugin's sentence ends at the divider and the parts
after it are clean, and so is `qa/phase66/port-docinfo.png`, re-shot after the fix
(the un-clipped version is what the first `port-hello.png` of this phase showed, and
what Phase 66 first put on film).

Write to `STATUSBAR_DOC_TYPE` for one-shot messages and `STATUSBAR_CUR_POS` for a
readout you keep refreshing (the sample's caret watcher), which is what the
reference's own plugins do.

---

## 12. The build and the install

Two files and one folder:

```
MyPlugin/
  MyPlugin.mm            (or .cpp — .mm only if the plugin itself uses AppKit)
  Info.plist             (or GENERATE_INFOPLIST_FILE: YES)
```

```yaml
# XcodeGen, the way the two fixtures are built
  MyPlugin:
    type: bundle
    platform: macOS
    sources: [ MyPlugin ]
    settings:
      base:
        PRODUCT_NAME: MyPlugin
        PRODUCT_BUNDLE_IDENTIFIER: com.example.myplugin
        GENERATE_INFOPLIST_FILE: "YES"
        MARKETING_VERSION: "1.0.0"
        CODE_SIGNING_ALLOWED: "NO"
        HEADER_SEARCH_PATHS:
          - $(SRCROOT)/NppCore/include/wincompat   # §3 — only for a Windows-idiom source
          - $(SRCROOT)/NppCore/include
          - $(SRCROOT)/Vendor/scintilla/include
          - $(SRCROOT)/Vendor/lexilla/include
```

* `type: bundle` lays the package out the way the loader scans for it:
  `MyPlugin.bundle/Contents/MacOS/MyPlugin` + `Contents/Info.plist`.
* A plugin **never links the host**. The host's services arrive through the handles
  `setInfo` hands over, so the only framework worth linking is AppKit, and only if
  the plugin shows an `NSAlert`.
* Signing is not required for a locally built plugin; an unsigned bundle loads from
  the plugin root like any other.
* The app target lists the plugin as a dependency with `link: false, embed: false` —
  the build produces the package **next to** the `.app` instead of inside it, which
  is what keeps it installable by hand.

Install is a copy, and the plugin is picked up by the next launch's boot scan:

```sh
cp -R build/Products/Debug/MyPlugin.bundle \
  "$HOME/Library/Application Support/Textoryx/plugins/"
```

Both fixtures' build files are the reference for this section: `SamplePlugin/` is
the native shape and `TestFixtures/plugins-winstyle/` is the migrated one, and the
only difference between their two targets is the `wincompat` header path.

---

## 13. Proving a migration

Three levels, in the order to run them:

1. **`./qa/phase67/run.sh`** — the honest one. It installs the built package into
   the real plugin root, launches once per mode (`menu`, `submenu`, `ready`,
   `hello`, `ping`, `config`, `config2`), photographs what each leaves on screen,
   checks the log lines, pins the plugin's settings file across two launches, then
   removes the package and **refuses to pass unless the user's plugin tree and
   `session.xml` are byte-identical to before**. `qa/phase67/README.md` documents
   the modes and what each shot shows.
2. **the suite's `p67:` block** — 35 checks on a throwaway plugin root and a
   redirected Config dir, against the host the block installs itself. It asserts
   the guide's claims: the six exports resolve, the `TEXT()` name and captions
   arrive, `nbFunc` counts the separator and the flat command list does not, the
   ids are `ID_PLUGINS_CMD`-based, the ⌘⌥⇧ mapping renders, the seam drives both
   the host and a view, the paths survive the UTF-8 conversion, `messageProc` gets
   the three things, and the destructor runs on unload.
3. **a standalone host**, when you are debugging a plugin and 150-second suite runs
   are too slow: a 60-line `main()` that `dlopen`s the bundle, calls `setInfo` with
   an `NppData` whose `_sendMessage` is a logging stub, and calls `getFuncsArray` +
   the command functions directly. That is how the fixture's `SCI_SETTEXT` bug
   (§5.7) was found in one run instead of one suite run per guess.

Two things to know before you point a QA run at a real install:

* **Skip the suite in a screenshot run** (`NPP_QA_SKIP_SELFTEST=1`). The suite
  exercises the exit path, and `NPPN_SHUTDOWN`'s latch (§10) leaves that process's
  plugin host deaf — every later plugin reaction is silently dropped.
* **Stop the snapshot timer before leaving a dirty document on screen.** The port's
  periodic `backupDocument` worker will back an unscheduled scratch document into
  the user's `backup/` and record it in their `session.xml`. `qa/phase67/run.sh`
  verifies `session.xml` is unchanged precisely because an early run of the
  Phase-66 hook once did exactly that.

---

## 14. What has no answer here

Saying this plainly is part of the guide. A Windows plugin that needs any of the
following cannot be migrated by editing; it needs a feature of its own. Two of the
four used to be here as gaps and are served now — a dockable panel since Phase 88,
the menu since Phase 87 — and what is left is what the last two bullets name:

* **a Win32 window the host themes, focus-tracks or re-parents** — there is no
  `HWND` to hand out and no window procedure to hook. The dockable case is answered
  without one: the plugin hands the host an `NSView *` and the container docks it
  (§7), and the plugin's view follows the system appearance on its own;
* **an `HMENU` to extend, or a toolbar button to own-draw** — the menu is readable
  since Phase 87 (`NPPM_GETMENUHANDLE` answers the `NSMenu` that *is* the menu), but
  its rows are built from the command table and the accelerator table, so a row a
  plugin inserts into the menu object does not survive the next rebuild, and a
  toolbar button is the host's to draw;
* **an external-lexer plugin** (`NPPN_EXTERNALLEXERBUFFER`, `NPPM_CREATELEXER`) —
  the port links its lexers into `LexillaLib` and never loads an external lexer;
* **a Windows version, a drive letter, a UNC path, or the settings-on-cloud path**
  (`NPPM_GETWINDOWSVERSION`, `NPPM_GETSETTINGSONCLOUDPATH`) — Tier-4: there is no
  macOS answer, and the port does not invent one.

Everything else in the plugin API is served, relayed with a documented `0`, or
listed above with the reason.

## 7. The bridged road — when a recompile is not possible (Phase 110)

Everything above in this guide assumes the plugin has source, or that its
owner will provide a build. Some do not: closed-source plugins, abandoned
repos, binaries whose owners are unreachable. The owner's commission of
2026-12-25 adds a road for exactly those: the plugin runs **unmodified**, as a
PE image inside a Wine helper, with the application carrying its calls as a
second provider (`NppPluginBridge`, Phase 110; measured on real plugins in
Phase 109, `qa/phase109`).

What that means for a migration decision:

* **The six-export ABI is unchanged.** The bridge resolves the same
  `setInfo / getName / getFuncsArray / beNotified / messageProc / isUnicode`
  from the PE image; nothing about the contract in §2 moves.
* **The `::SendMessage` seam of §4 becomes a socket hop.** A plugin's calls to
  the host — and its Scintilla messages — arrive at the stub's hidden windows
  and are forwarded as raw codes; the app answers Scintilla against the live
  editor. String-returning messages obey the heap rule: the string crosses by
  value and the stub allocates on the Wine heap the plugin frees.
* **What the bridged road does not reproduce yet:** command completion against
  a real host surface (Phase 111), menu/toolbar provenance and the install
  road (Phase 112), dialog islands under the app's window discipline
  (Phase 113). A plugin whose behavior depends on those waits on those phases.
* **The native road remains the first choice.** A plugin with source still
  migrates by the edits above; the bridge is for the plugins that have none.
  The two roads sit side by side and the app knows which kind of plugin it is
  talking to.

The decision record, the architecture and the phase gates live in
`docs/PLUGIN_BRIDGE_PLAN.md`; the harness that measures the road is
`qa/phase110`.
