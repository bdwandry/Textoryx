// NppShortcut.h — the key-combination model: a named command with an optional
// Ctrl/Alt/Shift + key assignment (Phase 44).
//
// Windows sources:
//   PowerEditor/src/WinControls/shortcut/shortcut.h:26      (menuItemStrLenMax)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:33-45   (keyTranslate)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:61-66   (KeyCombo)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:69-176  (Shortcut)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:184-206 (CommandShortcut)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:209-277 (ScintillaKeyMap)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:307-314 (MacroShortcut)
//   PowerEditor/src/WinControls/shortcut/shortcut.h:316-342 (UserCommand, PluginCmdShortcut)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:30-222  (namedKeyArray)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:223-294 (mapOemVirtualKeys)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:295-309 (Shortcut::toString)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:311-336 (Shortcut::setName)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:339-424 (ScintillaKeyMap)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:425-452 (getKeyStrFromVal)
//   PowerEditor/src/WinControls/shortcut/shortcut.cpp:1431-1474 (CommandShortcut)
//
// This is the *model* half of `shortcut.h`. The reference's `Shortcut` derives
// from `StaticDialog` — the same object is the data and the "Shortcut" popup
// (name field, the three modifier checkboxes, the key dropdown, OK/Cancel) —
// because Win32 dialogs are classes. The port splits the two (Tier-2): this
// header is the data, `NppShortcutDialog` (Sources/App) is the popup, and it
// edits a `Shortcut&` exactly the way `Shortcut::run_dlgProc` edits `this`
// (shortcut.cpp:534-700). `Shortcut::doDialog()` is therefore not part of the
// model: `addCurrentMacro` (the only caller that matters for macros,
// Notepad_plus.cpp:5954-5993) runs the popup and reads its result.
//
// The key model is the Windows VK_* code space, not macOS key codes: `KeyCombo`
// values are what shortcuts.xml stores (`Key="83"` = VK_S), what the recorded
// macro `<Action>` ids live alongside, and what a Windows install of the same
// file expects. keys.h / WindowsVKCodes.h carry the codes; the macOS-side step
// is the display-name mapping below and the VK → Cocoa modifier/key mapping the
// accelerator layer performs.
//
// Win32 → macOS mapping (docs/PLATFORM_MAPPING.md):
//   * `MapVirtualKeyW(vk, MAPVK_VK_TO_CHAR)` (shortcut.cpp:249) → **Tier-3**:
//     `UCKeyTranslate` on the current keyboard layout, through a documented
//     VK → macOS virtual-key table for the keys Windows can localize (the
//     VK_OEM_* row + the numeric-keypad row). Keys with no macOS counterpart
//     yield "", which is also what Windows returns for them, so they stay out of
//     the dropdown either way.
//   * `LOWORD(GetKeyboardLayout(0)) == 0x0409` (the en-US "`" → "~" rename) →
//     **Tier-3**: the current input source's keyboard-layout id being
//     `com.apple.keylayout.US` (the same "this is the plain US layout" fact).
//   * `lstrcpynA` (shortcut.cpp:313) → a bounded copy that always terminates
//     (StrCpyNA's documented semantics), the port's `nppLstrcpynA`.
//   * `Shortcut::updateConflictState()` / `NPPM_INTERNAL_FINDKEYCONFLICTS`
//     (shortcut.cpp:516-533, NppBigSwitch.cpp:1956-1974) → the popup asks the
//     open Shortcut Editor (or a stand-alone probe, the reference's
//     `new ShortcutMapper` branch) through `NppShortcutMapper::findKeyConflicts`,
//     reached from the App layer via `-[NppCommandDispatcher findKeyConflicts:…]`.
//     Both popups' `IDC_CONFLICT_STATIC` are live (Phase 45).
//   * `Accelerator` / `ScintillaAccelerator` (shortcut.h:349-401) → **Tier-3**:
//     the port's accelerator layer is the Cocoa key-equivalent table the
//     dispatcher walks (`NppAcceleratorUpdate()` / `NppAcceleratorCommandForEvent`
//     in NppCommandDispatcher.mm), rebuilt from the same four lists in the same
//     order; `ScintillaAccelerator::updateKeys()` is the same function calling
//     SCI_CLEARALLCMDKEYS + SCI_ASSIGNCMDKEY on the live Scintilla views, and the
//     menu-text rewrite of `updateMenuItemByCommand`/`updateMenuItemByID` is the
//     key equivalent AppKit draws on the menu item. See PLATFORM_MAPPING.
//   * `CommandShortcut::setCategoryFromMenu(HMENU)` (shortcut.cpp:1431-1474) →
//     **Tier-2**: the id-range rules are copied verbatim; the `HMENU` is only
//     used to read the top-level menu's title (via
//     `NativeLangSpeaker::getMainMenuEntryName` → `GetMenuString(MF_BYPOSITION)`),
//     which the port takes from its own in-window menu-bar titles.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#include <cstring>
#include <string>
#include <vector>

#include "NppBaseTypes.h"	// UCHAR
#include "NppCommon.h"		// string2wstring (the reference's CP_UTF8 default)
#include "keys.h"		// VK_* (the ported winuser.h subset + VK_0-9/VK_A-Z/VK_NULL)
#include "NppMacro.h"		// Macro (MacroShortcut carries the command chain)

// winuser.h:1665-1669 — the accelerator flag bits (the ACCEL::fVirt values).
// Data only: the port's accelerator layer maps the same three booleans to Cocoa
// modifier flags, but the value is the number the reference stores, so it is
// ported as data rather than invented. `BYTE` is spelled `unsigned char` (the
// port's scalar bridge does not carry the Win32 typedef).
//
// The #undef pair is not decoration: macOS' <sys/param.h> (which Foundation
// pulls into every app translation unit) also defines FSHIFT — as the
// fixed-point fraction width 11 — an unrelated constant that would otherwise
// both warn and win. The Windows meaning is the one this header's users need.
#undef FVIRTKEY
#define FVIRTKEY  0x01
#undef FSHIFT
#define FSHIFT    0x04
#undef FCONTROL
#define FCONTROL  0x08
#undef FALT
#define FALT      0x10

// shortcut.h:26 — verbatim.
constexpr int menuItemStrLenMax = 64 + 64;	// Add 64 "units" more for being compatible to the current localization file. See:
											// https://github.com/notepad-plus-plus/notepad-plus-plus/issues/13556#issuecomment-1518197329

// shortcut.h:61-66 — verbatim.
struct KeyCombo {
	bool _isCtrl = false;
	bool _isAlt = false;
	bool _isShift = false;
	UCHAR _key = 0;
};

// shortcut.h:33-45 — verbatim: the Windows virtual key → Scintilla key code
// translation `ScintillaKeyMap::toKeyDef` needs before handing a combo to
// SCI_ASSIGNCMDKEY (shortcut.h:220-224). The codes are Scintilla's own (the
// vendored SCK_* set), and the keys not listed pass through, which is how a
// plain 'A' or '1' reaches Scintilla as its own ASCII code.
//
// SCK_* / the VK_* pair are both platform-neutral numbers here — no Win32 call
// is involved — so this one is a straight copy rather than a Tier-3 mapping.
static size_t keyTranslate(size_t keyIn) {
	switch (keyIn) {
		case VK_DOWN:		return SCK_DOWN;
		case VK_UP:			return SCK_UP;
		case VK_LEFT:		return SCK_LEFT;
		case VK_RIGHT:		return SCK_RIGHT;
		case VK_HOME:		return SCK_HOME;
		case VK_END:		return SCK_END;
		case VK_PRIOR:		return SCK_PRIOR;
		case VK_NEXT:		return SCK_NEXT;
		case VK_DELETE:		return SCK_DELETE;
		case VK_INSERT:		return SCK_INSERT;
		case VK_ESCAPE:		return SCK_ESCAPE;
		case VK_BACK:		return SCK_BACK;
		case VK_TAB:		return SCK_TAB;
		case VK_RETURN:		return SCK_RETURN;
		case VK_ADD:		return SCK_ADD;
		case VK_SUBTRACT:	return SCK_SUBTRACT;
		case VK_DIVIDE:		return SCK_DIVIDE;
		case VK_OEM_2:		return '/';
		case VK_OEM_3:		return '`';
		case VK_OEM_4:		return '[';
		case VK_OEM_5:		return '\\';
		case VK_OEM_6:		return ']';
		default:			return keyIn;
	}
}

// shortcut.cpp:30-34 — verbatim. The array is the dropdown's content: one row
// per Windows virtual key, in the reference's order, with "" for the codes that
// no keyboard this build knows about (they are filtered out of the dropdown).
struct KeyIDNAME {
	const char * name = nullptr;
	UCHAR id = 0;
};

extern KeyIDNAME namedKeyArray[];
extern const size_t nbKeys;

// shortcut.cpp:230-231 — the dropdown's row → VK map (only the rows whose name
// is non-empty are shown) and the localized names, both filled by
// mapOemVirtualKeys().
extern std::vector<UCHAR> oemVkUsedIDs;

// shortcut.cpp:232-294 — localize the VK_OEM_* + numeric-keypad names once per
// process (the reference's `static bool isMapped` guard is kept).
void mapOemVirtualKeys();

// shortcut.cpp:555-570 — the name the dropdown shows for the namedKeyArray row
// `index`: the localized name when mapOemVirtualKeys() produced one (including
// the empty one, which hides the row), else the array's static name.
const char* getKeyNameAtIndex(size_t index);

// shortcut.cpp:425-452 — verbatim: the name of a key value (the "Unlisted"
// fallback for a value outside namedKeyArray is the reference's).
void getKeyStrFromVal(UCHAR keyVal, std::string& str);

// shortcut.h:69-176 — the model half (see the header note for the dialog).
class Shortcut {
public:
	// shortcut.h:71-78 — verbatim.
	Shortcut(): _canModifyName(false) {
		setName("");
		_keyCombo._isCtrl = false;
		_keyCombo._isAlt = false;
		_keyCombo._isShift = false;
		_keyCombo._key = 0;
	}

	// shortcut.h:80-94 — verbatim (the `if (name)` test is the reference's: a
	// null name means "leave _name as it is", which for a freshly constructed
	// object is the empty string it just wrote).
	Shortcut(const char* name, bool isCtrl, bool isAlt, bool isShift, UCHAR key) : _canModifyName(false) {
		_name[0] = '\0';
		if (name) {
			setName(name);
		} else {
			setName("");
		}
		_keyCombo._isCtrl = isCtrl;
		_keyCombo._isAlt = isAlt;
		_keyCombo._isShift = isShift;
		_keyCombo._key = key;
	}

	// shortcut.h:96-101 — verbatim.
	Shortcut(const Shortcut & sc) {
		setName(sc.getMenuName(), sc.getName());
		_keyCombo = sc._keyCombo;
		_canModifyName = sc._canModifyName;
	}

	// shortcut.h:103-112 — verbatim, including the "no empty names" rule: an
	// empty own name is always overwritten, a non-empty own name survives a
	// source with an empty one.
	Shortcut & operator=(const Shortcut & sc) {
		//Do not allow setting empty names
		//So either we have an empty name or the other name has to be set
		if (_name[0] == 0 || sc._name[0] != 0) {
			setName(sc.getMenuName(), sc.getName());
		}
		_keyCombo = sc._keyCombo;
		this->_canModifyName = sc._canModifyName;
		return *this;
	}

	// shortcut.h:114-120 — verbatim.
	// PORT NOTE (Tier-2, docs/PLATFORM_MAPPING.md): the reference spells no
	// destructor at all — it inherits a virtual one from StaticDialog
	// (StaticDialog.h:57 `~StaticDialog() override`, on Window's virtual
	// dtor), so every class below is polymorphic with a virtual destructor.
	// The port's Shortcut is the model without the dialog base, so the same
	// destructor is spelled here: without it `std::vector<CommandShortcut>`
	// and friends would be vectors of polymorphic elements with a non-virtual
	// destructor (-Wdelete-non-abstract-non-virtual-dtor).
	virtual ~Shortcut() = default;

	friend inline bool operator==(const Shortcut & a, const Shortcut & b) {
		return ((strcmp(a.getMenuName(), b.getMenuName()) == 0) &&
			(a._keyCombo._isCtrl == b._keyCombo._isCtrl) &&
			(a._keyCombo._isAlt == b._keyCombo._isAlt) &&
			(a._keyCombo._isShift == b._keyCombo._isShift) &&
			(a._keyCombo._key == b._keyCombo._key)
			);
	}

	friend inline bool operator!=(const Shortcut & a, const Shortcut & b) {
		return !(a == b);
	}

	// shortcut.h:127-138 — verbatim. A key-less combo is "valid" (it is simply
	// not assigned); the letter/digit/space/capslock/backspace/enter rows need a
	// Ctrl or Alt to be assignable at all.
	virtual bool isValid() const { //valid should only be used in cases where the shortcut isEnabled().
		if (_keyCombo._key == 0)
			return true;	//disabled _keyCombo always valid, just disabled

		//These keys need a modifier, else invalid
		if (((_keyCombo._key >= 'A') && (_keyCombo._key <= 'Z')) || ((_keyCombo._key >= '0') && (_keyCombo._key <= '9')) || _keyCombo._key == VK_SPACE || _keyCombo._key == VK_CAPITAL || _keyCombo._key == VK_BACK || _keyCombo._key == VK_RETURN) {
			return ((_keyCombo._isCtrl) || (_keyCombo._isAlt));
		}
		// the remaining keys are always valid
		return true;
	}

	virtual bool isEnabled() const {	//true if _keyCombo != 0, false if _keyCombo == 0, in which case no accelerator should be made
		return (_keyCombo._key != 0);
	}

	// shortcut.cpp:295-309 — "Ctrl+Alt+Shift+K" ("" when not assigned).
	virtual std::string toString() const;					//the hotkey part

	// shortcut.h:142-149 — the menu row's text: the label, then a tab and the
	// hotkey when assigned (the reference's Win32 menu text format, which the
	// port renders as the item's own accelerator text).
	std::string toMenuItemString() const {					//std::wstring suitable for menu
		std::string str = _menuName;
		if (isEnabled())
		{
			str += "\t";
			str += toString();
		}
		return str;
	}

	// shortcut.h:146-150 — the Win32 ACCEL fVirt flags (FVIRTKEY | FCONTROL |
	// FALT | FSHIFT), spelled with the port's scalar type.
	unsigned char getAcceleratorModifiers() {
		return static_cast<unsigned char>( FVIRTKEY | (_keyCombo._isCtrl?FCONTROL:0) | (_keyCombo._isAlt?FALT:0) | (_keyCombo._isShift?FSHIFT:0) );
	}

	const KeyCombo & getKeyCombo() const {
		return _keyCombo;
	}

	void setKeyCombo(const KeyCombo& kc) { _keyCombo = kc; }

	const char* getName() const {
		return _name;
	}

	const char* getMenuName() const {
		return _menuName;
	}

	// shortcut.h:159-165 — verbatim.
	void clear(){
		_keyCombo._isCtrl = false;
		_keyCombo._isAlt = false;
		_keyCombo._isShift = false;
		_keyCombo._key = 0;
		return;
	}

	// shortcut.h:157 — macros may rename themselves, built-in commands may not;
	// the popup reads it to decide whether the name field is editable and
	// whether OK requires a non-empty name.
	bool canModifyName() const { return _canModifyName; }

	// shortcut.cpp:311-336 — verbatim: _menuName keeps the ampersands (the
	// Windows quick keys), _name is the same text with them resolved.
	void setName(const char* menuName, const char* shortcutName = NULL);

protected :
	KeyCombo _keyCombo;
	bool _canModifyName = false;
	char _name[menuItemStrLenMax] {};		//normal name is plain text (for display purposes)
	char _menuName[menuItemStrLenMax] {};	//menu name has ampersands for quick keys
};

// shortcut.h:184-206 — verbatim.
class CommandShortcut : public Shortcut {
public:
	CommandShortcut(const Shortcut& sc, long id, bool isDuplicated = false) : Shortcut(sc), _id(id) {
		_shortcutName = string2wstring(getName());	// the reference's CP_UTF8 arg is the port's only codepage
		if (isDuplicated) _nth = 1;
	}

	// shortcut.h:191 + shortcut.cpp:1466-1473 — verbatim. This is NOT
	// Shortcut::operator=: it copies the plain name and the combo and nothing
	// else (see the .cpp for what that means for _menuName/_canModifyName).
	CommandShortcut& operator = (const Shortcut& sct);

	// shortcut.h:192 + shortcut.cpp:1431-1474 — fills the Shortcut Editor's
	// Category column (the .cpp documents the Tier-2 note on the HMENU).
	void setCategoryFromMenu();

	unsigned long getID() const { return _id; }
	void setID(unsigned long id) { _id = id;}
	int getNth() const { return _nth; }
	const wchar_t* getCategory() const { return _category.c_str(); }
	const wchar_t* getShortcutName() const { return _shortcutName.c_str(); }

private :
	unsigned long _id = 0;
	std::wstring _category;
	std::wstring _shortcutName;
	int _nth = 0; // Allow several shortcuts for the same command (_id).
	              // If there is the 2nd identical command in winKeyDefs array, the value of _nth will be 1.
	              // This variable member allows the application to distinguish the different shortcuts assigned to the same command.
};

// shortcut.h:209-277 — the model half of the Scintilla key map: one Scintilla
// command (its SCI_* id, optionally redirected through a Notepad++ menu
// command) with an ordered list of key combinations; the first one decides
// whether the command is bound at all (`isEnabled()` is overridden to read
// `_keyCombos[0]`, because the ctor pushes the inherited single combo into the
// list and zeroes it — shortcut.h:212-217).
//
// The reference's other half — `doDialog()`, `run_dlgProc`,
// `applyToCurrentIndex`, `validateDialog`, `showCurrentSettings`,
// `updateListItem` (shortcut.cpp:1175-1429) — is this row's "Shortcut" popup,
// ported as `NppScintillaKeyDialog` (Tier-2). The popup keeps the reference's
// scratch "current settings" combo (`Shortcut::_keyCombo`, see the comment at
// shortcut.cpp:1175) as a local instead of the inherited protected member, and
// drives the model through the public API below; `isValid()` is the base's
// (virtual, not overridden) so it is the scratch's validity, exactly as
// `validateDialog` reads it.
class ScintillaKeyMap : public Shortcut {
public:
	// shortcut.h:212-217 — verbatim, plus the static_cast the reference does not
	// need: `_menuCmdID` is an int while the ctor's id is an unsigned long (the
	// redirect command id of scintKeyDefs), and the port builds warning-free.
	ScintillaKeyMap(const Shortcut& sc, unsigned long scintillaKeyID, unsigned long id): Shortcut(sc), _scintillaKeyID(scintillaKeyID), _menuCmdID(static_cast<int>(id)) {
		_keyCombos.clear();
		_keyCombos.push_back(_keyCombo);
		_keyCombo._key = 0;
		_size = 1;
	}

	unsigned long getScintillaKeyID() const { return _scintillaKeyID; }
	int getMenuCmdID() const { return _menuCmdID; }

	// shortcut.h:219-223 — verbatim: the SCI_ASSIGNCMDKEY wParam — the
	// Scintilla-side key code plus the SCMOD_* set in the high word.
	size_t toKeyDef(size_t index) const {
		KeyCombo kc = _keyCombos[index];
		size_t keymod = (kc._isCtrl ? SCMOD_CTRL : 0) | (kc._isAlt ? SCMOD_ALT : 0) | (kc._isShift ? SCMOD_SHIFT : 0);
		return keyTranslate(kc._key) + (keymod << 16);
	}

	KeyCombo getKeyComboByIndex(size_t index) const;
	void setKeyComboByIndex(int index, KeyCombo combo);
	void removeKeyComboByIndex(size_t index);

	// shortcut.h:230-234 — verbatim: drop every combination but the first (the
	// file reader calls this before replaying a <ScintKey>'s own keys).
	void clearDups() {
		if (_size > 1)
			_keyCombos.erase(_keyCombos.begin()+1, _keyCombos.end());
		_size = 1;
	}

	int addKeyCombo(KeyCombo combo);
	bool isEnabled() const override;
	size_t getSize() const;

	std::string toString() const override;					//shortcut.cpp:339-350
	std::string toString(size_t index) const;				//shortcut.cpp:352-370

	// shortcut.h:245-262 — verbatim: only the combinations compare, never the
	// name or the ids (the Shortcut Editor's "did the user change this row?"
	// test, ShortcutMapper.cpp:1075).
	friend inline bool operator==(const ScintillaKeyMap & a, const ScintillaKeyMap & b) {
		bool equal = a._size == b._size;
		if (!equal)
			return false;
		size_t i = 0;
		while (equal && (i < a._size))
		{
			equal = 
				(a._keyCombos[i]._isCtrl	== b._keyCombos[i]._isCtrl) && 
				(a._keyCombos[i]._isAlt		== b._keyCombos[i]._isAlt) && 
				(a._keyCombos[i]._isShift	== b._keyCombos[i]._isShift) && 
				(a._keyCombos[i]._key		== b._keyCombos[i]._key);
			++i;
		}
		return equal;
	}

	friend inline bool operator!=(const ScintillaKeyMap & a, const ScintillaKeyMap & b) {
		return !(a == b);
	}

private:
	unsigned long _scintillaKeyID;
	int _menuCmdID;
	std::vector<KeyCombo> _keyCombos;
	size_t _size;
};

// shortcut.h:307-314 — verbatim (the NppParameters friend is the Shortcut
// Editor's rewrite of the list, Phase 45).
class MacroShortcut : public CommandShortcut {
	friend class NppParameters;	// shortcut.h:308 — insertMacro writes the file from _macro
public:
	MacroShortcut(const Shortcut& sc, const Macro& macro, int id) : CommandShortcut(sc, id), _macro(macro) { _canModifyName = true; }
	Macro& getMacro() { return _macro; }
private:
	Macro _macro;
};


// shortcut.h:316-322 — verbatim: a Run-menu command. The shell command line is
// the <Command> element's text in shortcuts.xml, and the row may be renamed
// from the Shortcut Editor's popup (_canModifyName).
class UserCommand : public CommandShortcut {
friend class NppParameters;
public:
	UserCommand(const Shortcut& sc, const char *cmd, int id) : CommandShortcut(sc, id), _cmd(cmd) { _canModifyName = true; }
	const char* getCmd() const { return _cmd.c_str(); }
private:
	std::string _cmd;
};

// shortcut.h:324-342 — verbatim. A plugin owns the command, so a row is only
// assignable when it knows both its module name and its plugin-side id; the
// list itself is filled by the plugin loader (Phase 59+), which is why the
// Shortcut Editor's "Plugin commands" tab is empty today.
class PluginCmdShortcut : public CommandShortcut {
//friend class NppParameters;
public:
	PluginCmdShortcut(const Shortcut& sc, int id, const char*moduleName, unsigned short internalID) :
		CommandShortcut(sc, id), _id(id), _moduleName(moduleName), _internalID(internalID) {}
	bool isValid() const override {
		if (!Shortcut::isValid())
			return false;
		if ((!_moduleName[0]) || (_internalID == -1))
			return false;
		return true;
	}
	const char* getModuleName() const { return _moduleName.c_str(); }
	int getInternalID() const { return _internalID; }
	unsigned long getID() const { return _id; }

private :
	unsigned long _id;
	std::string _moduleName;
	int _internalID;
};
