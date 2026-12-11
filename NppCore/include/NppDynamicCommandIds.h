// NppDynamicCommandIds.h — the command-id *ranges* the dynamic menus allocate
// their items from (Phase 44).
//
// Windows source: PowerEditor/src/resource.h:433-475 (the ID_MACRO /
// ID_USER_CMD / ID_PLUGINS_CMD blocks).
//
// These are not `IDM_*` menu commands (those live in menuCmdID.h, byte-identical
// in this port): they are the ids Notepad++ hands out at runtime to the items it
// *appends* to the Macro, Run and Plugins popups. A saved macro's id is
// `ID_MACRO + <index in NppParameters::getMacroList()>` (Parameters.cpp:4088),
// and Notepad_plus::command() routes the range back to that list
// (NppCommands.cpp:4335-4392). The numbers are therefore part of the wire
// format: shortcuts.xml is read by a Windows build too, and the same id space
// must not collide with the `IDM_*` ids (which stop at IDM_FILEMENU_LASTONE) or
// with the plugin-allocated ones.
//
// The reference's ASCII "GROUPED" margin comments are kept verbatim: they are
// the file's own documentation of why each range is 500 (or 1000) wide.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#define ID_MACRO                           20000
//                                     O     .
//                                     C     .
//                                     C     .
//                                     U     .
//                                     P     .
//                                     I     .
//                                     E     .
//                                     D     .
#define ID_MACRO_LIMIT                     20499


#define ID_USER_CMD                        21000
//                                     O     .
//                                     C     .
//                                     C     .
//                                     U     .
//                                     P     .
//                                     I     .
//                                     E     .
//                                     D     .
#define ID_USER_CMD_LIMIT                  21499


#define ID_PLUGINS_CMD                     22000
//                                     O     .
//                                     C     .
//                                     C     .
//                                     U     .
//                                     P     .
//                                     I     .
//                                     E     .
//                                     D     .
#define ID_PLUGINS_CMD_LIMIT               22999


#define ID_PLUGINS_CMD_DYNAMIC             23000
//                                     O     .
//                                     C     .
//                                     C     .
//                                     U     .
//                                     P     .
//                                     I     .
//                                     E     .
//                                     D     .
#define ID_PLUGINS_CMD_DYNAMIC_LIMIT       24999


// resource.h:481-485 (Phase 64) — the plugin marker + indicator ranges NPPM_
// ALLOCATEMARKER / NPPM_ALLOCATEINDICATOR hand out. Markers 1-15 (0 is the
// bookmark), indicators 9-20 (8 and below are Notepad++'s, URL_INDIC = 8; 21
// and up are SCE_UNIVERSAL_FOUND_STYLE_EXT5 and friends).
#define MARKER_PLUGINS                     1
#define MARKER_PLUGINS_LIMIT               15

#define INDICATOR_PLUGINS                  9
#define INDICATOR_PLUGINS_LIMIT            20
