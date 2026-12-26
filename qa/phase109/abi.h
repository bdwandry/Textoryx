// qa/phase109/abi.h — the Notepad++ plugin ABI, copied for the bridge prototype.
//
// Source of truth: the reference checkout's
// PowerEditor/src/MISC/PluginsManager/PluginInterface.h (Copyright (C)2025 Don HO
// <don.h@free.fr>, GPL-3.0-or-later), transcribed here without the Scintilla.h /
// Notepad_plus_msgs.h includes because the stub forwards message codes RAW and
// never needs their meanings — which is the whole point of the mirror host: it
// answers the plugin's questions without knowing what they mean, because the
// daemon behind the socket knows.
//
// The six exports are the contract phase 109 measures as untouched: setInfo,
// getName, getFuncsArray, beNotified, messageProc, isUnicode.
#pragma once

#ifdef __cplusplus
extern "C" {
#endif

// Win32 types the ABI uses, in the stub's own words so the stub compiles under
// mingw without dragging in a whole SDK: the daemon never sees these numbers.
typedef void *HWND_T;
typedef unsigned int UINT_T;
typedef unsigned long long WPARAM_T;
typedef long long LPARAM_T;
typedef long long LRESULT_T;
typedef struct { int _isCtrl, _isAlt, _isShift; unsigned char _key; } ShortcutKey;

typedef const wchar_t *(*PFUNCGETNAME)(void);
typedef struct NppData_T {
	HWND_T _nppHandle;
	HWND_T _scintillaMainHandle;
	HWND_T _scintillaSecondHandle;
} NppData;
typedef void (*PFUNCSETINFO)(NppData);
typedef void (*PFUNCPLUGINCMD)(void);
typedef struct SCNotificationStub {   // stand-in: only the fields beNotified may read
	HWND_T _hwnd;
	int _code;
	int _position;
	int _ch;
} SCNotificationStub;
typedef void (*PBENOTIFIED)(SCNotificationStub *);
typedef LRESULT_T (*PMESSAGEPROC)(UINT_T, WPARAM_T, LPARAM_T);
typedef LRESULT_T (*PISUNICODE)(void);

#define menuItemSize 64

typedef struct FuncItem_T {
	wchar_t _itemName[menuItemSize];
	PFUNCPLUGINCMD _pFunc;
	int _cmdID;
	int _init2Check;
	ShortcutKey *_pShKey;
} FuncItem;

typedef FuncItem *(*PFUNCGETFUNCSARRAY)(int *);

// The six exports, resolved by name from the PE image.
typedef PFUNCSETINFO PFN_setInfo;
typedef PFUNCGETNAME PFN_getName;
typedef PFUNCGETFUNCSARRAY PFN_getFuncsArray;
typedef PBENOTIFIED PFN_beNotified;
typedef PMESSAGEPROC PFN_messageProc;
typedef PISUNICODE PFN_isUnicode;

#ifdef __cplusplus
}
#endif