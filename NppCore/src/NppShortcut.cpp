// NppShortcut.cpp — see NppShortcut.h.
//
// The namedKeyArray table below is copied verbatim from
// PowerEditor/src/WinControls/shortcut/shortcut.cpp:35-222 — row order, names,
// virtual-key ids, the placeholder rows for codes no keyboard has, and the
// reference's own formatting. The order is the "Shortcut" popup's dropdown order
// and the ids are the shortcuts.xml `Key` values, so neither may drift from the
// Windows file; the port's only addition is `nbKeys` (the reference's
// `#define nbKeys sizeof(…)/sizeof(…)` at shortcut.cpp:223, as a constexpr).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).

#include "NppShortcut.h"

#include <algorithm>	// std::find (shortcut.cpp:245)
#include <cstdio>	// snprintf (the reference's sprintf_s)
#include <map>
#include <vector>

#include <CoreFoundation/CoreFoundation.h>
#include <Carbon/Carbon.h>	// TISCopyCurrentKeyboardLayoutInputSource, UCKeyTranslate

#include "NppDynamicMenu.h"
#include "menuCmdID.h"		// the IDM_* / IDC_* ranges of CommandShortcut::setCategoryFromMenu

// ---------------------------------------------------------------------------
// namedKeyArray — shortcut.cpp:30-222 verbatim (the KeyIDNAME struct itself is
// declared in the header).
// ---------------------------------------------------------------------------

KeyIDNAME namedKeyArray[] = {
{"None", VK_NULL},

{"Backspace", VK_BACK},
{"Tab", VK_TAB},
{"Enter", VK_RETURN},
{"Esc", VK_ESCAPE},
{"Spacebar", VK_SPACE},

{"Page up", VK_PRIOR},
{"Page down", VK_NEXT},
{"End", VK_END},
{"Home", VK_HOME},
{"Left", VK_LEFT},
{"Up", VK_UP},
{"Right", VK_RIGHT},
{"Down", VK_DOWN},

{"INS", VK_INSERT},
{"DEL", VK_DELETE},

{"0", VK_0},
{"1", VK_1},
{"2", VK_2},
{"3", VK_3},
{"4", VK_4},
{"5", VK_5},
{"6", VK_6},
{"7", VK_7},
{"8", VK_8},
{"9", VK_9},
{"A", VK_A},
{"B", VK_B},
{"C", VK_C},
{"D", VK_D},
{"E", VK_E},
{"F", VK_F},
{"G", VK_G},
{"H", VK_H},
{"I", VK_I},
{"J", VK_J},
{"K", VK_K},
{"L", VK_L},
{"M", VK_M},
{"N", VK_N},
{"O", VK_O},
{"P", VK_P},
{"Q", VK_Q},
{"R", VK_R},
{"S", VK_S},
{"T", VK_T},
{"U", VK_U},
{"V", VK_V},
{"W", VK_W},
{"X", VK_X},
{"Y", VK_Y},
{"Z", VK_Z},

{"Numpad 0", VK_NUMPAD0},
{"Numpad 1", VK_NUMPAD1},
{"Numpad 2", VK_NUMPAD2},
{"Numpad 3", VK_NUMPAD3},
{"Numpad 4", VK_NUMPAD4},
{"Numpad 5", VK_NUMPAD5},
{"Numpad 6", VK_NUMPAD6},
{"Numpad 7", VK_NUMPAD7},
{"Numpad 8", VK_NUMPAD8},
{"Numpad 9", VK_NUMPAD9},
{"Num *", VK_MULTIPLY},
{"Num +", VK_ADD},
// {"Num Enter"), VK_SEPARATOR},	//this one doesn't seem to work: see below
{"Num -", VK_SUBTRACT},
{"Num .", VK_DECIMAL},
{"Num /", VK_DIVIDE},
{"F1", VK_F1},
{"F2", VK_F2},
{"F3", VK_F3},
{"F4", VK_F4},
{"F5", VK_F5},
{"F6", VK_F6},
{"F7", VK_F7},
{"F8", VK_F8},
{"F9", VK_F9},
{"F10", VK_F10},
{"F11", VK_F11},
{"F12", VK_F12},

{"F13", VK_F13},
{"F14", VK_F14},
{"F15", VK_F15},
{"F16", VK_F16},
{"F17", VK_F17},
{"F18", VK_F18},
{"F19", VK_F19},
{"F20", VK_F20},
{"F21", VK_F21},
{"F22", VK_F22},
{"F23", VK_F23},
{"F24", VK_F24},

{"~", VK_OEM_3},
{"-", VK_OEM_MINUS},
{"=", VK_OEM_PLUS},
{"[", VK_OEM_4},
{"]", VK_OEM_6},
{";", VK_OEM_1},
{"'", VK_OEM_7},
{"\\", VK_OEM_5},
{",", VK_OEM_COMMA},
{".", VK_OEM_PERIOD},
{"/", VK_OEM_2},

{"<>", VK_OEM_102},

// add placeholders for the VirtualKeys that aren't on the standard en-US keyboard
{"", VK_OEM_8},	// VK_OEM_8 not on US keyboards, despite being named
{"", VK_SEPARATOR}, // used for the ',' in "1,234,567.89", but it's not on most keyboards, so keep it in the custom section
{"", 0x88},		// RESERVED
{"", 0x89},		// RESERVED
{"", 0x8A},		// RESERVED
{"", 0x8B},		// RESERVED
{"", 0x8C},		// RESERVED
{"", 0x8D},		// RESERVED
{"", 0x8E},		// RESERVED
{"", 0x8F},		// RESERVED
{"", 0x92},		// OEM SPECIFIC
{"", 0x93},		// OEM SPECIFIC
{"", 0x94},		// OEM SPECIFIC
{"", 0x95},		// OEM SPECIFIC
{"", 0x96},		// OEM SPECIFIC
{"", 0x97},		// UNASSIGNED
{"", 0x98},		// UNASSIGNED
{"", 0x99},		// UNASSIGNED
{"", 0x9A},		// UNASSIGNED
{"", 0x9B},		// UNASSIGNED
{"", 0x9C},		// UNASSIGNED
{"", 0x9D},		// UNASSIGNED
{"", 0x9E},		// UNASSIGNED
{"", 0x9F},		// UNASSIGNED
{"", 0xB8},		// RESERVED
{"", 0xB9},		// RESERVED
{"", 0xC1},		// RESERVED: ABNT_C1
{"", 0xC2},		// RESERVED: ABNT_C2
{"", 0xC3},		// RESERVED
{"", 0xC4},		// RESERVED
{"", 0xC5},		// RESERVED
{"", 0xC6},		// RESERVED
{"", 0xC7},		// RESERVED
{"", 0xC8},		// RESERVED
{"", 0xC9},		// RESERVED
{"", 0xCA},		// RESERVED
{"", 0xCB},		// RESERVED
{"", 0xCC},		// RESERVED
{"", 0xCD},		// RESERVED
{"", 0xCE},		// RESERVED
{"", 0xCF},		// RESERVED
{"", 0xD0},		// RESERVED
{"", 0xD1},		// RESERVED
{"", 0xD2},		// RESERVED
{"", 0xD3},		// RESERVED
{"", 0xD4},		// RESERVED
{"", 0xD5},		// RESERVED
{"", 0xD6},		// RESERVED
{"", 0xD7},		// RESERVED
{"", 0xD8},		// RESERVED
{"", 0xD9},		// RESERVED
{"", 0xDA},		// RESERVED
{"", 0xE0},		// RESERVED
{"", 0xE1},		// OEM SPECIFIC
{"", 0xE3},		// OEM SPECIFIC
{"", 0xE4},		// OEM SPECIFIC
{"", 0xE6},		// OEM SPECIFIC
{"", 0xE8},		// UNASSIGNED
{"", 0xE9},		// OEM SPECIFIC
{"", 0xEA},		// OEM SPECIFIC
{"", 0xEB},		// OEM SPECIFIC
{"", 0xEC},		// OEM SPECIFIC
{"", 0xED},		// OEM SPECIFIC
{"", 0xEE},		// OEM SPECIFIC
{"", 0xEF},		// OEM SPECIFIC
{"", 0xF0},		// OEM SPECIFIC
{"", 0xF1},		// OEM SPECIFIC
{"", 0xF2},		// OEM SPECIFIC
{"", 0xF3},		// OEM SPECIFIC
{"", 0xF4},		// OEM SPECIFIC
{"", 0xF5},		// OEM SPECIFIC
};


// shortcut.cpp:223 — the same sizeof arithmetic, as a constant.
const size_t nbKeys = sizeof(namedKeyArray) / sizeof(KeyIDNAME);

// shortcut.cpp:230 — the dropdown's row → VK map, verbatim as a global. The
// reference fills it in Shortcut::run_dlgProc's WM_INITDIALOG (shortcut.cpp:
// 555-576) and reads it back in the same dialog's CBN_SELCHANGE handler
// (shortcut.cpp:684-693); on the port both roles live in the popup
// (Sources/App/NppShortcutDialog.mm), and the vector stays here next to the
// array its rows index into.
std::vector<UCHAR> oemVkUsedIDs;

// ---------------------------------------------------------------------------
// The keyboard-layout-dependent names (shortcut.cpp:225-294).
// ---------------------------------------------------------------------------

namespace
{
	// shortcut.cpp:226-227 — `map<UCHAR, char[MAX_MAPSTR_CHARS + 1]>`. The port
	// stores std::string (Tier-2: no fixed buffer to size, no sprintf_s); the
	// distinction that matters is *present with an empty name* versus *absent*,
	// and std::map::find keeps it exactly as the reference's does.
	std::map<UCHAR, std::string> oemVirtualKeyMap;

	// Carbon's kVK_* codes for the keys Windows lets a keyboard layout rename
	// (shortcut.cpp:246: the VK_OEM_* row, i.e. everything at or above 0xA0, plus
	// the numeric-keypad row). Tier-3 table: the PC and Mac ANSI keyboards agree
	// on these physical positions, so the same layout character is what a user
	// sees on both platforms. Codes absent here have no Mac counterpart, which is
	// reported as "" — the same answer MapVirtualKeyW gives on Windows for a key
	// the active layout does not have, and the row is skipped on both platforms.
	struct VkMacKey { UCHAR _vk; UInt32 _macKey; };
	const VkMacKey vk2macKey[] = {
		{ VK_OEM_1,      kVK_ANSI_Semicolon },		// 0xBA  ";:"
		{ VK_OEM_2,      kVK_ANSI_Slash },			// 0xBF  "/?"
		{ VK_OEM_3,      kVK_ANSI_Grave },			// 0xC0  "`~"
		{ VK_OEM_4,      kVK_ANSI_LeftBracket },	// 0xDB  "[{"
		{ VK_OEM_5,      kVK_ANSI_Backslash },		// 0xDC  "\|"
		{ VK_OEM_6,      kVK_ANSI_RightBracket },	// 0xDD  "]}"
		{ VK_OEM_7,      kVK_ANSI_Quote },			// 0xDE  "'\""
		{ VK_OEM_8,      0 },						// 0xDF  no Mac key (Windows: 0 too)
		{ VK_OEM_102,    0 },						// 0xE2  the ISO extra key — ANSI Mac keyboards have none
		{ VK_OEM_MINUS,  kVK_ANSI_Minus },			// 0xBD  "-_"
		{ VK_OEM_PLUS,   kVK_ANSI_Equal },			// 0xBB  "=+"
		{ VK_OEM_COMMA,  kVK_ANSI_Comma },			// 0xBC  ",<"
		{ VK_OEM_PERIOD, kVK_ANSI_Period },			// 0xBE  ".>"
		{ VK_MULTIPLY,   kVK_ANSI_KeypadMultiply },	// 0x6A
		{ VK_ADD,        kVK_ANSI_KeypadPlus },		// 0x6B
		{ VK_SEPARATOR,  0 },						// 0x6C  the keypad Enter/separator: no Mac key
		{ VK_SUBTRACT,   kVK_ANSI_KeypadMinus },	// 0x6D
		{ VK_DECIMAL,    kVK_ANSI_KeypadDecimal },	// 0x6E
		{ VK_DIVIDE,     kVK_ANSI_KeypadDivide },	// 0x6F
	};

	// shortcut.cpp:249 — MapVirtualKeyW(vk, MAPVK_VK_TO_CHAR): the unshifted
	// glyph of the key on the current layout. UCKeyTranslate with
	// kUCKeyActionDisplay and zero modifiers is the same question; dead keys are
	// resolved to their base character (kUCKeyTranslateNoDeadKeysBit), which is
	// what the reference's `v2c & 0x1FFFFF` mask accomplishes on the Windows side
	// (MapVirtualKeyW flags a dead key in the codepoint's high bits).
	UInt32 macKeyCodeForVk(UCHAR vk)
	{
		for (const VkMacKey& m : vk2macKey)
		{
			if (m._vk == vk)
				return m._macKey;	// 0 = "no Mac key", the reference's "no character"
		}
		return 0;
	}

	std::string translateGlyph(UInt32 macKey)
	{
		// macKeyCodeForVk()'s "this virtual key has no Mac key" answer is 0, and 0
		// is also kVK_ANSI_A — translating it would name every unmapped row "a".
		// The reference's MapVirtualKeyW(MAPVK_VK_TO_CHAR) answers 0 for a key with
		// no character (:251-258), which becomes the empty name that hides the row
		// (:563-566), so the port answers "no character" here too.
		if (macKey == 0)
			return "";

		TISInputSourceRef source = TISCopyCurrentKeyboardLayoutInputSource();
		if (!source)
			return "";

		// The returned data is owned by the input source, not released here.
		CFDataRef layoutData = static_cast<CFDataRef>(
			const_cast<void*>(TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)));
		if (!layoutData)
		{
			CFRelease(source);
			return "";
		}

		const UCKeyboardLayout* keyLayout =
			reinterpret_cast<const UCKeyboardLayout*>(CFDataGetBytePtr(layoutData));
		if (!keyLayout)
		{
			CFRelease(source);
			return "";
		}

		UniCharCount len = 0;
		UniChar chars[4] = { 0, 0, 0, 0 };
		UInt32 deadKeyState = 0;	// UnicodeUtilities.h: "initialized to zero"
		// keyboardType 0 = the layout data's own type — the documented way to call
		// this without the Carbon-internal LMGetKbdType().
		const OSStatus err = UCKeyTranslate(keyLayout, static_cast<UInt16>(macKey),
		                                   static_cast<UInt16>(kUCKeyActionDisplay), 0, 0,
		                                   kUCKeyTranslateNoDeadKeysBit, &deadKeyState,
		                                   static_cast<UniCharCount>(sizeof(chars) / sizeof(chars[0])),
		                                   &len, chars);
		CFRelease(source);
		if (err != noErr || len <= 0)
			return "";

		// The reference widens a codepoint above 0x7F to UTF-8 (shortcut.cpp:262-271)
		// because its map holds char*; the port's names are UTF-8 strings too, so the
		// same widening happens here — via CFString, which handles surrogate pairs.
		CFStringRef str = CFStringCreateWithCharacters(kCFAllocatorDefault, chars, len);
		if (!str)
			return "";
		char bytes[16]{};
		const bool ok = CFStringGetCString(str, bytes, sizeof(bytes), kCFStringEncodingUTF8);
		CFRelease(str);
		return ok ? std::string(bytes) : std::string();
	}

	// shortcut.cpp:236 + :273 — `LOWORD(GetKeyboardLayout(0)) == 0x0409` (the
	// en-US keyboard). Tier-3: the current input source's keyboard-layout id,
	// which is the macOS statement of "this is the plain US layout". The three ids
	// below are the US layouts whose grave key is `~` when shifted — the reference
	// renames "`" to "~" on en-US "because that's what's historically been shown".
	bool isUSKeyboardLayout()
	{
		TISInputSourceRef source = TISCopyCurrentKeyboardLayoutInputSource();
		if (!source)
			return false;
		CFStringRef sourceId = static_cast<CFStringRef>(
			const_cast<void*>(TISGetInputSourceProperty(source, kTISPropertyInputSourceID)));
		bool us = false;
		if (sourceId)
		{
			static const char* const kUSIds[] = {
				"com.apple.keylayout.US",
				"com.apple.keylayout.USExtended",
				"com.apple.keylayout.ABC",
			};
			char id[128]{};
			if (CFStringGetCString(sourceId, id, sizeof(id), kCFStringEncodingUTF8))
			{
				for (const char* const candidate : kUSIds)
					if (std::strcmp(id, candidate) == 0)
						us = true;
			}
		}
		CFRelease(source);
		return us;
	}
} // namespace

// shortcut.cpp:232-294 — verbatim in structure: the once-per-process guard, the
// "only the localizable rows" filter, the map write, then the three naming edge
// cases in the reference's order.
void mapOemVirtualKeys()
{
	// this function should only be called once, so update the flag
	static bool isMapped = false;
	if (isMapped) return;

	// determine the active keyboard "language" (Tier-3: the input source id)
	const bool isEnUs = isUSKeyboardLayout();

	const std::vector<UCHAR> localizableNumpad{VK_MULTIPLY, VK_ADD, VK_SUBTRACT, VK_DECIMAL, VK_DIVIDE, VK_SEPARATOR};

	// for each of the namedKeyArray, check if it's VK_OEM_*, and update the map of VK_OEM names as needed
	for (size_t i = 0 ; i < nbKeys ; ++i)
	{
		// only need to map the VK_OEM_* keys, which are all at or above 0xA0, or any of the localizable keys on the keypad
		bool keyIsLocalizableOnNumpad = (std::find(localizableNumpad.begin(), localizableNumpad.end(), namedKeyArray[i].id) != localizableNumpad.end());
		if ((namedKeyArray[i].id >= 0xA0) || keyIsLocalizableOnNumpad)
		{
			// now update the STR in the mapping
			std::string& mapped = oemVirtualKeyMap[namedKeyArray[i].id];
			mapped = translateGlyph(macKeyCodeForVk(namedKeyArray[i].id));

			// look for edge cases for naming
			if (isEnUs && !mapped.empty() && mapped[0] == '`')
			{
				// en-US only: change from ` to ~, because that's what's historically been shown
				mapped[0] = '~';
			}
			else if (!mapped.empty() && keyIsLocalizableOnNumpad)
			{
				// make sure any localized numeric-keypad characters have the "Num" as a prefix
				char old_char = mapped[0];
				mapped = std::string("Num ") + old_char;
			}
			else if (!mapped.empty() && mapped[0] == '.' && namedKeyArray[i].id != VK_DECIMAL && namedKeyArray[i].id != VK_OEM_PERIOD)
			{
				// the '.' being associated with something other than VK_DECIMAL and VK_OEM_PERIOD must be on the numeric keypad, probably as ABNT2_C2
				mapped = "Num .";
			}
		}
	}

	isMapped = true;
}

// shortcut.cpp:555-570 — the dropdown row's name, exactly the reference's
// `nameStr` computation (the mapped name wins when the row was mapped, even to
// the empty string, which is what hides the row).
const char* getKeyNameAtIndex(size_t index)
{
	mapOemVirtualKeys();
	if (index >= nbKeys)
		return "";

	const char* nameStr = namedKeyArray[index].name;
	const auto it = oemVirtualKeyMap.find(namedKeyArray[index].id);
	if (it != oemVirtualKeyMap.end())
		nameStr = it->second.c_str();
	return nameStr;
}

// shortcut.cpp:425-452 — verbatim.
void getKeyStrFromVal(UCHAR keyVal, std::string & str)
{
	mapOemVirtualKeys();
	str = "";
	bool found = false;
	size_t i;
	for (i = 0; i < nbKeys; ++i)
	{
		if (keyVal == namedKeyArray[i].id)
		{
			found = true;
			break;
		}
	}
	if (found)
	{
		// by default, assume it will just use the original name
		str = namedKeyArray[i].name;

		// but if that key is mapped on this keyboard, then use the mapped name (if the name is empty, it is not on the active keyboard)
		const auto it = oemVirtualKeyMap.find(namedKeyArray[i].id);
		if (it != oemVirtualKeyMap.end())
		{
			str = it->second;
		}
	}
	else
		str = "Unlisted";
}

// ---------------------------------------------------------------------------
// Shortcut — shortcut.h:69-176 (the model), shortcut.cpp:295-336.
// ---------------------------------------------------------------------------

namespace
{
	// lstrcpynA / StrCpyNA: copies at most count-1 characters and always
	// NUL-terminates (the Win32 primitive's documented semantics), which is what
	// keeps a 200-character macro name from walking out of _name/_menuName.
	void nppLstrcpynA(char* dest, const char* src, int count)
	{
		int i = 0;
		for (; i + 1 < count && src[i] != '\0'; ++i)
			dest[i] = src[i];
		dest[i < 0 ? 0 : i] = '\0';
	}
} // namespace

// shortcut.cpp:295-309 — verbatim.
std::string Shortcut::toString() const
{
	std::string sc;
	if (!isEnabled())
		return sc;

	if (_keyCombo._isCtrl)
		sc += "Ctrl+";
	if (_keyCombo._isAlt)
		sc += "Alt+";
	if (_keyCombo._isShift)
		sc += "Shift+";

	std::string keyString;
	getKeyStrFromVal(_keyCombo._key, keyString);
	sc += keyString;
	return sc;
}

// shortcut.cpp:311-336 — verbatim: _menuName is the raw text (its ampersands are
// the Windows quick keys), _name is the same text with the ampersands resolved
// ("&&" being an escaped one).
void Shortcut::setName(const char* menuName, const char* shortcutName)
{
	nppLstrcpynA(_menuName, menuName, menuItemStrLenMax);
	char const * name = shortcutName ? shortcutName : menuName;
	size_t i = 0, j = 0;
	while (name[j] != 0 && i < (static_cast<size_t>(menuItemStrLenMax) - 1))
	{
		if (name[j] != '&')
		{
			_name[i] = name[j];
			++i;
		}
		else //check if this ampersand is being escaped
		{
			if (name[j+1] == '&') //escaped ampersand
			{
				_name[i] = name[j];
				++i;
				++j;	//skip escaped ampersand
			}
		}
		++j;
	}
	_name[i] = 0;
}

// ---------------------------------------------------------------------------
// ScintillaKeyMap — shortcut.cpp:339-424 (the model half; the row's popup is
// Sources/App/NppScintillaKeyDialog.mm).
// ---------------------------------------------------------------------------

// shortcut.cpp:339-350 — verbatim: every combination, " / " between them.
std::string ScintillaKeyMap::toString() const
{
	std::string sc;
	size_t nbCombos = getSize();
	for (size_t combo = 0; combo < nbCombos; ++combo)
	{
		sc += toString(combo);
		if (combo < nbCombos - 1)
			sc += " / ";
	}
	return sc;
}

// shortcut.cpp:352-370 — verbatim. Note the unguarded `_keyCombos[index]`: the
// callers (toString, the popup, the conflict probe) only ask for an index below
// getSize(), and an unbound row returns "" from the isEnabled() guard above.
std::string ScintillaKeyMap::toString(size_t index) const
{
	std::string sc = "";
	if (!isEnabled())
		return sc;

	KeyCombo kc = _keyCombos[index];
	if (kc._isCtrl)
		sc += "Ctrl+";
	if (kc._isAlt)
		sc += "Alt+";
	if (kc._isShift)
		sc += "Shift+";

	std::string keyString;
	getKeyStrFromVal(kc._key, keyString);
	sc += keyString;
	return sc;
}

// shortcut.cpp:372-375 — verbatim.
KeyCombo ScintillaKeyMap::getKeyComboByIndex(size_t index) const
{
	return _keyCombos[index];
}

// shortcut.cpp:377-384 — verbatim, including the reference's quirk: an extra
// combination set to "no key" is erased and then written back at the (now
// shifted) index, so the last index of the shortened list is overwritten with
// the caller's cleared combo; when _size == 1 the cleared combo simply replaces
// the only row (that is how a Scintilla command is unbound).
void ScintillaKeyMap::setKeyComboByIndex(int index, KeyCombo combo)
{
	if (combo._key == 0 && (_size > 1))
	{	//remove the item if possible
		_keyCombos.erase(_keyCombos.begin() + index);
	}
	_keyCombos[index] = combo;
}

// shortcut.cpp:386-393 — verbatim (the first row may never be removed, which is
// what keeps a row either bound or explicitly unbound).
void ScintillaKeyMap::removeKeyComboByIndex(size_t index)
{
	if (_size > 1 && index < _size)
	{
		_keyCombos.erase(_keyCombos.begin() + index);
		_size--;
	}
}

// shortcut.cpp:395-414 — verbatim. Returns where the combo ended up: -1 for a
// key-less one, the existing index for a duplicate, the new index for an
// addition, and 0 when it replaced the row's only unbound combo.
int ScintillaKeyMap::addKeyCombo(KeyCombo combo)
{	//returns index where key is added, or -1 when invalid
	if (combo._key == 0)	//do not allow to add disabled keycombos
		return -1;
	if (!isEnabled())
	{	//disabled, override current combo with new enabled one
		_keyCombos[0] = combo;
		return 0;
	}

	for (size_t i = 0; i < _size; ++i)
	{	//if already in the list do not add it
		const KeyCombo& kc = _keyCombos[i];
		if (combo._key == kc._key && combo._isCtrl == kc._isCtrl && combo._isAlt == kc._isAlt && combo._isShift == kc._isShift)
			return static_cast<int32_t>(i);	//already in the list
	}
	_keyCombos.push_back(combo);
	++_size;
	return static_cast<int32_t>(_size - 1);
}

// shortcut.cpp:416-419 — verbatim: the first combination is the row's binding.
bool ScintillaKeyMap::isEnabled() const
{
	return (_keyCombos[0]._key != 0);
}

// shortcut.cpp:421-424 — verbatim.
size_t ScintillaKeyMap::getSize() const
{
	return _size;
}

// ---------------------------------------------------------------------------
// CommandShortcut — shortcut.cpp:1431-1474
// ---------------------------------------------------------------------------

namespace {
	// NativeLangSpeaker::getMainMenuEntryName (localization.cpp:343-372) fills
	// the category from the *title* of the top-level menu whose native-lang id
	// the rule names — GetMenuString(MF_BYPOSITION) on the live menu bar, '&'
	// stripped, cached per id, with the native-lang MenuFolder entry winning
	// once a translation is loaded. "about" is not a menu position at all (the
	// "?" menu's entries fall in the IDM_ABOUT..IDM_SETTING id range), so it
	// goes through the ShortcutMapper's "AboutCategory" string instead.
	//
	// Tier-2 (PLATFORM_MAPPING): the port has no HMENU to read and no native
	// language until Phase 58, so the titles come from the table below — the
	// same English titles the port's in-window menu bar shows (Notepad_plus.rc's
	// POPUP labels, '&' removed) — and the "about" case returns the reference's
	// default, "About". The reference's cache map is kept: the lookup runs once
	// per id per process, and a Phase-61 native language becomes a one-line
	// change here.
	const wchar_t* const kMainMenuEntryNames[][2] = {
		{ L"file",     L"File"     },
		{ L"edit",     L"Edit"     },
		{ L"search",   L"Search"   },
		{ L"view",     L"View"     },
		{ L"encoding", L"Encoding" },
		{ L"language", L"Language" },
		{ L"settings", L"Settings" },
		{ L"tools",    L"Tools"    },
		{ L"macro",    L"Macro"    },
		{ L"run",      L"Run"      },
		{ L"Plugins",  L"Plugins"  },
		{ L"Window",   L"Window"   },
	};

	std::map<std::wstring, std::wstring> mainMenuEntryNameCache;

	std::wstring mainMenuEntryName(const wchar_t* menuId, const wchar_t* defaultDest)
	{
		const auto iter = mainMenuEntryNameCache.find(menuId);
		if (iter != mainMenuEntryNameCache.end())
			return iter->second;

		std::wstring dest = defaultDest;
		for (const auto& entry : kMainMenuEntryNames)
		{
			if (entry[0] == menuId)
			{
				dest = entry[1];
				break;
			}
		}
		mainMenuEntryNameCache[menuId] = dest;
		return dest;
	}
}

// shortcut.cpp:1431-1474 — verbatim rule order, including the two ranges that
// deliberately do not follow their id (_id < IDM_ABOUT is the Language menu,
// _id < IDM_SETTING is the "?" menu and reports the "About" category) and the
// fall-through `_id >= IDM_EXECUTE` → Run.
void CommandShortcut::setCategoryFromMenu()
{
	if (_id >= IDM_WINDOW_WINDOWS && _id <= IDM_WINDOW_SORT_FS_DSC)
		_category = mainMenuEntryName(L"Window", L"Window");
	else if ( _id >= IDM_VIEW_GOTO_ANOTHER_VIEW && _id <= IDM_VIEW_GOTO_END)
		_category = mainMenuEntryName(L"view", L"View");
	else if (_id == IDM_EDIT_LTR || _id == IDM_EDIT_RTL)
		_category = mainMenuEntryName(L"view", L"View");
	else if (_id == IDC_PREV_DOC || _id == IDC_NEXT_DOC)
		_category = mainMenuEntryName(L"view", L"View");
	else if (_id == IDM_FORMAT_TODOS || _id == IDM_FORMAT_TOUNIX || _id == IDM_FORMAT_TOMAC)
		_category = mainMenuEntryName(L"edit", L"Edit");
	else if (_id == IDM_EDIT_AUTOCOMPLETE || _id == IDM_EDIT_AUTOCOMPLETE_CURRENTFILE || _id == IDM_EDIT_FUNCCALLTIP ||
		_id == IDM_EDIT_AUTOCOMPLETE_PATH || _id == IDM_EDIT_FUNCCALLTIP_PREVIOUS || _id == IDM_EDIT_FUNCCALLTIP_NEXT)
		_category = mainMenuEntryName(L"edit", L"Edit");
	else if (_id == IDM_LANGSTYLE_CONFIG_DLG)
		_category = mainMenuEntryName(L"settings", L"Settings");
	else if (_id == IDM_MACRO_STARTRECORDINGMACRO  ||_id == IDM_MACRO_STOPRECORDINGMACRO  || _id == IDM_MACRO_RUNMULTIMACRODLG ||
		_id == IDM_MACRO_PLAYBACKRECORDEDMACRO  ||_id == IDM_MACRO_SAVECURRENTMACRO || _id == IDC_EDIT_TOGGLEMACRORECORDING)
		_category = mainMenuEntryName(L"macro", L"Macro");


	else if ( _id < IDM_EDIT)
		_category = mainMenuEntryName(L"file", L"File");
	else if ( _id < IDM_SEARCH)
		_category = mainMenuEntryName(L"edit",L"Edit");
	else if ( _id < IDM_VIEW)
		_category = mainMenuEntryName(L"search", L"Search");
	else if ( _id < IDM_FORMAT)
		_category = mainMenuEntryName(L"view", L"View");
	else if ( _id < IDM_LANG)
		_category = mainMenuEntryName(L"encoding", L"Encoding");
	else if ( _id < IDM_ABOUT)
		_category = mainMenuEntryName(L"language", L"Language");
	else if ( _id < IDM_SETTING)
		// localization.cpp:359-366 — the "about" id is the one entry that is not
		// a menu position: it reads the ShortcutMapper's "AboutCategory"
		// native-lang string, whose English default is "About".
		_category = mainMenuEntryName(L"about", L"About");
	else if ( _id < IDM_TOOL)
		_category = mainMenuEntryName(L"settings", L"Settings");
	else if ( _id < IDM_EXECUTE)
		_category = mainMenuEntryName(L"tools", L"Tools");
	else // _id >= IDM_EXECUTE
		_category = mainMenuEntryName(L"run", L"Run");
}

// shortcut.cpp:1466-1473 — verbatim, and deliberately not Shortcut::operator=:
// the base's version refuses an empty name and copies _canModifyName (shortcut
// .h:103-112), this one takes the plain name as it is (so a name-less <Shortcut>
// does clear it) and leaves _menuName, _canModifyName, _id, _nth, _category and
// _shortcutName alone. The Shortcut Editor's Modify/Clear rely on exactly this:
// the row keeps its menu label while its name and key change.
CommandShortcut& CommandShortcut::operator = (const Shortcut& sct)
{
	if (this != &sct)
	{
		strcpy(this->_name, sct.getName());
		this->_keyCombo = sct.getKeyCombo();
	}
	return *this;
}

// ---------------------------------------------------------------------------
// DynamicMenu — Parameters.cpp:911-941 (the model half; see NppDynamicMenu.h for
// why createMenu/clearMenu live in the app's menu rebuild).
// ---------------------------------------------------------------------------

// Parameters.cpp:911-941 — verbatim, including the dead `i._parentFolderName
// .empty()` test inside the else branch: the reference has it, and the count it
// produces is what positions the Macro menu's separator and tail.
int DynamicMenu::getTopLevelItemNumber() const
{
	int nb = 0;
	std::wstring previousFolderName;
	for (const MenuItemUnit& i : _menuItems)
	{
		if (i._parentFolderName.empty())
		{
			++nb;
		}
		else
		{
			if (previousFolderName.empty())
			{
				++nb;
				previousFolderName = i._parentFolderName;
			}
			else // previousFolderName is not empty
			{
				if (i._parentFolderName.empty())
				{
					++nb;
					previousFolderName = i._parentFolderName;
				}
				else if (previousFolderName == i._parentFolderName)
				{
					// maintain the number and do nothing
				}
				else
				{
					++nb;
					previousFolderName = i._parentFolderName;
				}
			}
		}
	}

	return nb;
}
