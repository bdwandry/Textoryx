// NppNotepadPlusMsgs.h — the plugin message + notification ids (Phase 64).
//
// Windows source: PowerEditor/src/MISC/PluginsManager/Notepad_plus_msgs.h
// (:53-1090 the NPPM_* messages, :1092-1288 the NPPN_* notifications). Every
// constant is extracted VERBATIM, in the reference's file order, so each
// message and notification keeps the numeric value a plugin binary is built
// against (docs/PLUGIN_API.md §7.4) — the ABI contract, not a re-numbering.
//
// Two spellings change, values never do:
//
//   * The reference derives everything from Win32's WM_USER (winuser.h:0x0400).
//     There is no Win32 message space on macOS, so the port names the same
//     anchor `kNppPluginMsgBase` and gives it the same number — NPPM_* and
//     NPPN_* are then not merely offset-identical to Windows, they are
//     value-identical. Nothing else in the port shares this number space: the
//     reference's NPPM_INTERNAL_* family is Tier-2 (direct dispatcher calls,
//     no numbers), and the values below are only ever compared inside the
//     plugin message dispatcher (Sources/App/NppPluginMessages.mm).
//   * The 13 RUNCOMMAND_USER variable ids (:1042-1054) are the port's
//     npp::NppInternalVarId enum (NppInternalVars.h:36-51, same values) — the
//     reference's global #define of the same names would expand inside those
//     qualified uses, so they are not redefined here. The twelve
//     NPPM_GETFULLCURRENTPATH..NPPM_GETCURRENTCOLUMN ids below carry the id as
//     a literal (the comment names the enum member). MAIN_VIEW/SUB_VIEW
//     (:176-177) are likewise owned by NppConstants.h:64-65.
//
// The payloads of the messages that carry structs (NPPM_ADDTOOLBARICON_*, the
// docking family, NPPM_GETDARKMODECOLORS, ...) keep their Windows field
// layouts where the port serves them; the messages the port does not serve
// answer 0, which is what an unhandled Win32 message answers.
#pragma once

// The reference's WM_USER (winuser.h:1046), and therefore the reference's
// NPPMSG (2024) and RUNCOMMAND_USER (4024), reproduced exactly.
#define kNppPluginMsgBase  0x0400

// winuser.h:206 — WM_COMMAND. The port has no Win32 command notification, but
// the reference's command dispatch relays an allocated dynamic id to every
// plugin as `relayNppMessages(WM_COMMAND, id, 0)` (NppCommands.cpp:4411), and a
// Windows plugin's messageProc tests `Message == WM_COMMAND` — so the port
// keeps the number for that relay (docs/PLUGIN_API.md §7.4).
#define kNppWmCommand      0x0111

// NppConstants.h:31 — `LINKTRIGGERED WM_USER+555`. Not a message: it is the
// marker ScintillaEditView's WM_KEYUP puts into the WM_NOTIFY wParam of its
// synthetic SCN_PAINTED (ScintillaEditView.cpp:692-704), which the main window
// then copies into the notification itself (NppBigSwitch.cpp:2476-2477) before
// relaying it to plugins, and which NppNotification.cpp:608 tests. Same number
// as on Windows, so the port's synthetic hot-spot re-scan is recognizable by a
// plugin that watches for it.
#define LINKTRIGGERED                            (kNppPluginMsgBase + 555)
#define NPPMSG                                     (kNppPluginMsgBase + 1000)
#define NPPM_GETCURRENTSCINTILLA                   (NPPMSG + 4)
#define NPPM_GETCURRENTLANGTYPE                    (NPPMSG + 5)
#define NPPM_SETCURRENTLANGTYPE                    (NPPMSG + 6)
#define NPPM_GETNBOPENFILES                        (NPPMSG + 7)
#define ALL_OPEN_FILES                             0
#define PRIMARY_VIEW                               1
#define SECOND_VIEW                                2
#define NPPM_GETOPENFILENAMES_DEPRECATED           (NPPMSG + 8)
#define NPPM_MODELESSDIALOG                        (NPPMSG + 12)
#define MODELESSDIALOGADD                          0
#define MODELESSDIALOGREMOVE                       1
#define NPPM_GETNBSESSIONFILES                     (NPPMSG + 13)
#define NPPM_GETSESSIONFILES                       (NPPMSG + 14)
#define NPPM_SAVESESSION                           (NPPMSG + 15)
#define NPPM_SAVECURRENTSESSION                    (NPPMSG + 16)
#define NPPM_GETOPENFILENAMESPRIMARY_DEPRECATED    (NPPMSG + 17)
#define NPPM_GETOPENFILENAMESSECOND_DEPRECATED     (NPPMSG + 18)
#define NPPM_CREATESCINTILLAHANDLE                 (NPPMSG + 20)
#define NPPM_DESTROYSCINTILLAHANDLE_DEPRECATED     (NPPMSG + 21)
#define NPPM_GETNBUSERLANG                         (NPPMSG + 22)
#define NPPM_GETCURRENTDOCINDEX                    (NPPMSG + 23)
#define NPPM_SETSTATUSBAR                          (NPPMSG + 24)
#define STATUSBAR_DOC_TYPE                         0
#define STATUSBAR_DOC_SIZE                         1
#define STATUSBAR_CUR_POS                          2
#define STATUSBAR_EOF_FORMAT                       3
#define STATUSBAR_UNICODE_TYPE                     4
#define STATUSBAR_TYPING_MODE                      5
#define NPPM_GETMENUHANDLE                         (NPPMSG + 25)
#define NPPPLUGINMENU                              0
#define NPPMAINMENU                                1
#define NPPM_ENCODESCI                             (NPPMSG + 26)
#define NPPM_DECODESCI                             (NPPMSG + 27)
#define NPPM_ACTIVATEDOC                           (NPPMSG + 28)
#define NPPM_LAUNCHFINDINFILESDLG                  (NPPMSG + 29)
#define NPPM_DMMSHOW                               (NPPMSG + 30)
#define NPPM_DMMHIDE                               (NPPMSG + 31)
#define NPPM_DMMUPDATEDISPINFO                     (NPPMSG + 32)
#define NPPM_DMMREGASDCKDLG                        (NPPMSG + 33)
#define NPPM_LOADSESSION                           (NPPMSG + 34)
#define NPPM_DMMVIEWOTHERTAB                       (NPPMSG + 35)
#define NPPM_RELOADFILE                            (NPPMSG + 36)
#define NPPM_SWITCHTOFILE                          (NPPMSG + 37)
#define NPPM_SAVECURRENTFILE                       (NPPMSG + 38)
#define NPPM_SAVEALLFILES                          (NPPMSG + 39)
#define NPPM_SETMENUITEMCHECK                      (NPPMSG + 40)
#define NPPM_ADDTOOLBARICON_DEPRECATED             (NPPMSG + 41)
#define NPPM_GETWINDOWSVERSION                     (NPPMSG + 42)
#define NPPM_DMMGETPLUGINHWNDBYNAME                (NPPMSG + 43)
#define NPPM_MAKECURRENTBUFFERDIRTY                (NPPMSG + 44)
#define NPPM_GETENABLETHEMETEXTUREFUNC_DEPRECATED  (NPPMSG + 45)
#define NPPM_GETPLUGINSCONFIGDIR                   (NPPMSG + 46)
#define NPPM_MSGTOPLUGIN                           (NPPMSG + 47)

// The payload NPPM_MSGTOPLUGIN carries (Notepad_plus_msgs.h:373-377, declared at
// its message like the reference does). The host does not read it: it finds the
// plugin whose module name is wParam and hands the pointer to that plugin's
// messageProc unchanged (NppBigSwitch.cpp:3405-3408 + PluginsManager.cpp:757-789,
// ported as NppPluginsManager::relayPluginMessages), so the layout is purely a
// contract between two plugins — which is exactly why it has to be the
// reference's, field for field. The Phase-66 sample plugin implements the
// receiving side (SamplePlugin/).
struct CommunicationInfo
{
	long internalMsg;               // an integer defined by plugin Y, known by plugin X, identifying the message being sent.
	const wchar_t *srcModuleName;   // the complete module name (with the extension .dll) of caller (plugin X).
	void *info;                     // defined by plugin, the information to be exchanged between X and Y. It's a void pointer so it should be defined by plugin Y and known by plugin X.
};

#define NPPM_MENUCOMMAND                           (NPPMSG + 48)
#define NPPM_TRIGGERTABBARCONTEXTMENU              (NPPMSG + 49)
#define NPPM_GETNPPVERSION                         (NPPMSG + 50)
#define NPPM_HIDETABBAR                            (NPPMSG + 51)
#define NPPM_ISTABBARHIDDEN                        (NPPMSG + 52)
#define NPPM_GETPOSFROMBUFFERID                    (NPPMSG + 57)
#define NPPM_GETFULLPATHFROMBUFFERID               (NPPMSG + 58)
#define NPPM_GETBUFFERIDFROMPOS                    (NPPMSG + 59)
#define NPPM_GETCURRENTBUFFERID                    (NPPMSG + 60)
#define NPPM_RELOADBUFFERID                        (NPPMSG + 61)
#define NPPM_GETBUFFERLANGTYPE                     (NPPMSG + 64)
#define NPPM_SETBUFFERLANGTYPE                     (NPPMSG + 65)
#define NPPM_GETBUFFERENCODING                     (NPPMSG + 66)
#define NPPM_SETBUFFERENCODING                     (NPPMSG + 67)
#define NPPM_GETBUFFERFORMAT                       (NPPMSG + 68)
#define NPPM_SETBUFFERFORMAT                       (NPPMSG + 69)
#define NPPM_HIDETOOLBAR                           (NPPMSG + 70)
#define NPPM_ISTOOLBARHIDDEN                       (NPPMSG + 71)
#define NPPM_HIDEMENU                              (NPPMSG + 72)
#define NPPM_ISMENUHIDDEN                          (NPPMSG + 73)
#define NPPM_HIDESTATUSBAR                         (NPPMSG + 74)
#define NPPM_ISSTATUSBARHIDDEN                     (NPPMSG + 75)
#define NPPM_GETSHORTCUTBYCMDID                    (NPPMSG + 76)
#define NPPM_DOOPEN                                (NPPMSG + 77)
#define NPPM_SAVECURRENTFILEAS                     (NPPMSG + 78)
#define NPPM_GETCURRENTNATIVELANGENCODING          (NPPMSG + 79)
#define NPPM_ALLOCATESUPPORTED_DEPRECATED          (NPPMSG + 80)
#define NPPM_ALLOCATECMDID                         (NPPMSG + 81)
#define NPPM_ALLOCATEMARKER                        (NPPMSG + 82)
#define NPPM_GETLANGUAGENAME                       (NPPMSG + 83)
#define NPPM_GETLANGUAGEDESC                       (NPPMSG + 84)
#define NPPM_SHOWDOCLIST                           (NPPMSG + 85)
#define NPPM_ISDOCLISTSHOWN                        (NPPMSG + 86)
#define NPPM_GETAPPDATAPLUGINSALLOWED              (NPPMSG + 87)
#define NPPM_GETCURRENTVIEW                        (NPPMSG + 88)
#define NPPM_DOCLISTDISABLEEXTCOLUMN               (NPPMSG + 89)
#define NPPM_DOCLISTDISABLEPATHCOLUMN              (NPPMSG + 102)
#define NPPM_GETEDITORDEFAULTFOREGROUNDCOLOR       (NPPMSG + 90)
#define NPPM_GETEDITORDEFAULTBACKGROUNDCOLOR       (NPPMSG + 91)
#define NPPM_SETSMOOTHFONT                         (NPPMSG + 92)
#define NPPM_SETEDITORBORDEREDGE                   (NPPMSG + 93)
#define NPPM_SAVEFILE                              (NPPMSG + 94)
#define NPPM_DISABLEAUTOUPDATE                     (NPPMSG + 95)  // 2119 in decimal
#define NPPM_REMOVESHORTCUTBYCMDID                 (NPPMSG + 96)  // 2120 in decimal
#define NPPM_GETPLUGINHOMEPATH                     (NPPMSG + 97)
#define NPPM_GETSETTINGSONCLOUDPATH                (NPPMSG + 98)
#define NPPM_SETLINENUMBERWIDTHMODE                (NPPMSG + 99)
#define LINENUMWIDTH_DYNAMIC                       0
#define LINENUMWIDTH_CONSTANT                      1
#define NPPM_GETLINENUMBERWIDTHMODE                (NPPMSG + 100)
#define NPPM_ADDTOOLBARICON_FORDARKMODE            (NPPMSG + 101)
#define NPPM_GETEXTERNALLEXERAUTOINDENTMODE        (NPPMSG + 103)
#define NPPM_SETEXTERNALLEXERAUTOINDENTMODE        (NPPMSG + 104)
#define NPPM_ISAUTOINDENTON                        (NPPMSG + 105)
#define NPPM_GETCURRENTMACROSTATUS                 (NPPMSG + 106)
#define NPPM_ISDARKMODEENABLED                     (NPPMSG + 107)
#define NPPM_GETDARKMODECOLORS                     (NPPMSG + 108)
#define NPPM_GETCURRENTCMDLINE                     (NPPMSG + 109)
#define NPPM_CREATELEXER                           (NPPMSG + 110)
#define NPPM_GETBOOKMARKID                         (NPPMSG + 111)
#define NPPM_DARKMODESUBCLASSANDTHEME              (NPPMSG + 112)
#define NPPM_ALLOCATEINDICATOR                     (NPPMSG + 113)
#define NPPM_GETTABCOLORID                         (NPPMSG + 114)
#define NPPM_SETUNTITLEDNAME                       (NPPMSG + 115)
#define NPPM_GETNATIVELANGFILENAME                 (NPPMSG + 116)
#define NPPM_ADDSCNMODIFIEDFLAGS                   (NPPMSG + 117)
#define NPPM_GETTOOLBARICONSETCHOICE               (NPPMSG + 118)
#define NPPM_GETNPPSETTINGSDIRPATH                 (NPPMSG + 119)
#define RUNCOMMAND_USER                            (kNppPluginMsgBase + 3000)
#define NPPM_GETFULLCURRENTPATH                    (RUNCOMMAND_USER + 1)
#define NPPM_GETCURRENTDIRECTORY                   (RUNCOMMAND_USER + 2)
#define NPPM_GETFILENAME                           (RUNCOMMAND_USER + 3)
#define NPPM_GETNAMEPART                           (RUNCOMMAND_USER + 4)
#define NPPM_GETEXTPART                            (RUNCOMMAND_USER + 5)
#define NPPM_GETCURRENTWORD                        (RUNCOMMAND_USER + 6)
#define NPPM_GETNPPDIRECTORY                       (RUNCOMMAND_USER + 7)
#define NPPM_GETNPPFULLFILEPATH                    (RUNCOMMAND_USER + 10)
#define NPPM_GETFILENAMEATCURSOR                   (RUNCOMMAND_USER + 11)
#define NPPM_GETCURRENTLINESTR                     (RUNCOMMAND_USER + 12)
#define NPPM_GETCURRENTLINE                        (RUNCOMMAND_USER + 8)
#define NPPM_GETCURRENTCOLUMN                      (RUNCOMMAND_USER + 9)
#define NPPN_FIRST                                 1000
#define NPPN_READY                                 (NPPN_FIRST + 1)  // To notify plugins that all the initialization for launching Notepad++ is complete.
#define NPPN_TBMODIFICATION                        (NPPN_FIRST + 2)  // To notify plugins that toolbar icons can be registered
#define NPPN_FILEBEFORECLOSE                       (NPPN_FIRST + 3)  // To notify plugins that the current file is about to be closed
#define NPPN_FILEOPENED                            (NPPN_FIRST + 4)  // To notify plugins that the current file is just opened
#define NPPN_FILECLOSED                            (NPPN_FIRST + 5)  // To notify plugins that the current file is just closed
#define NPPN_FILEBEFOREOPEN                        (NPPN_FIRST + 6)  // To notify plugins that the current file is about to be opened
#define NPPN_FILEBEFORESAVE                        (NPPN_FIRST + 7)  // To notify plugins that the current file is about to be saved
#define NPPN_FILESAVED                             (NPPN_FIRST + 8)  // To notify plugins that the current file is just saved
#define NPPN_SHUTDOWN                              (NPPN_FIRST + 9)  // To notify plugins that Notepad++ is about to be shutdowned.
#define NPPN_BUFFERACTIVATED                       (NPPN_FIRST + 10)  // To notify plugins that a buffer was activated (put to foreground).
#define NPPN_LANGCHANGED                           (NPPN_FIRST + 11)  // To notify plugins that the language in the current doc is just changed.
#define NPPN_WORDSTYLESUPDATED                     (NPPN_FIRST + 12)  // To notify plugins that user initiated a WordStyleDlg change.
#define NPPN_SHORTCUTREMAPPED                      (NPPN_FIRST + 13)  // To notify plugins that plugin command shortcut is remapped.
#define NPPN_FILEBEFORELOAD                        (NPPN_FIRST + 14)  // To notify plugins that the current file is about to be loaded
#define NPPN_FILELOADFAILED                        (NPPN_FIRST + 15)  // To notify plugins that file open operation failed
#define NPPN_READONLYCHANGED                       (NPPN_FIRST + 16)  // To notify plugins that current document change the readonly status,
#define DOCSTATUS_READONLY                         1
#define DOCSTATUS_BUFFERDIRTY                      2
#define NPPN_DOCORDERCHANGED                       (NPPN_FIRST + 17)  // To notify plugins that document order is changed
#define NPPN_SNAPSHOTDIRTYFILELOADED               (NPPN_FIRST + 18)  // To notify plugins that a snapshot dirty file is loaded on startup
#define NPPN_BEFORESHUTDOWN                        (NPPN_FIRST + 19)  // To notify plugins that Npp shutdown has been triggered, files have not been closed yet
#define NPPN_CANCELSHUTDOWN                        (NPPN_FIRST + 20)  // To notify plugins that Npp shutdown has been cancelled
#define NPPN_FILEBEFORERENAME                      (NPPN_FIRST + 21)  // To notify plugins that file is to be renamed
#define NPPN_FILERENAMECANCEL                      (NPPN_FIRST + 22)  // To notify plugins that file rename has been cancelled
#define NPPN_FILERENAMED                           (NPPN_FIRST + 23)  // To notify plugins that file has been renamed
#define NPPN_FILEBEFOREDELETE                      (NPPN_FIRST + 24)  // To notify plugins that file is to be deleted
#define NPPN_FILEDELETEFAILED                      (NPPN_FIRST + 25)  // To notify plugins that file deletion has failed
#define NPPN_FILEDELETED                           (NPPN_FIRST + 26)  // To notify plugins that file has been deleted
#define NPPN_DARKMODECHANGED                       (NPPN_FIRST + 27)  // To notify plugins that Dark Mode was enabled/disabled
#define NPPN_CMDLINEPLUGINMSG                      (NPPN_FIRST + 28)  // To notify plugins that there are plugin arguments pluginMessage (wchar_t*) is available
#define NPPN_EXTERNALLEXERBUFFER                   (NPPN_FIRST + 29)  // To notify lexer plugins that the buffer (in idFrom) is just applied to a external lexer
#define NPPN_GLOBALMODIFIED                        (NPPN_FIRST + 30)  // To notify plugins that the current document is just modified by Replace All action.
#define NPPN_NATIVELANGCHANGED                     (NPPN_FIRST + 31)  // To notify plugins that the current native language is just changed to another one.
#define NPPN_TOOLBARICONSETCHANGED                 (NPPN_FIRST + 32)  // To notify plugins that toolbar icon set selection has changed

// The payload NPPM_SAVESESSION carries (Notepad_plus_msgs.h:120-124). The
// reference declares it inline at its message define, which is where
// CommunicationInfo above sits in this header too; it is down here only because
// the message ids are the header's first half and this file's line numbers are
// cited by docs/PLUGIN_MIGRATION.md, so a mid-file insert would move a citation.
// Field order and types are the reference's, nbFile being a plain int there —
// and the reference's loop compares it against a size_t, so a plugin that hands
// it a negative length is overrunning its own array on both programs.
struct sessionInfo
{
	wchar_t *sessionFilePathName;   // Full session file path name to be saved
	int nbFile;                     // Size of "files" array - number of files to be saved in session
	wchar_t **files;                // Array of file name (full path) to be saved in session
};
