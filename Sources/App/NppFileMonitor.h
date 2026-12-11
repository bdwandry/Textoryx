// NppFileMonitor.h — the tail-follow file watcher (Phase 22).
//
// macOS replacement for the Windows monitoring stack behind
// Notepad_plus::monitorFileOnChange (NppIO.cpp:66-159):
//   * CReadDirectoryChanges (WinControls/ReadDirectoryChanges/) — the
//     ReadDirectoryChangesW worker watching the parent directory with
//     FILE_NOTIFY_CHANGE_LAST_WRITE | FILE_NOTIFY_CHANGE_FILE_NAME |
//     FILE_NOTIFY_CHANGE_SIZE                     -> FSEventStream (same
//     directory scope, same flags mapped to item events)
//   * CReadFileChanges (ReadFileChanges.cpp) — the 250 ms timeout poll
//     comparing size + last-write time            -> 250 ms dispatch timer
//     over nppGetFileAttributesEx (same fields, same baseline snapshot)
//   * the CreateThread worker + WaitForMultipleObjects(250) loop
//                                                 -> one serial dispatch
//     queue running the stream + the timer
//   * buf->getMonitoringEvent() (manual-reset event stopping the thread)
//                                                 -> stop() invalidating
//     the stream and cancelling the timer
//   * ::PostMessage(hwnd, NPPM_INTERNAL_RELOADSCROLLTOEND/STOPMONITORING)
//                                                 -> the onReload/onStop
//     blocks, always delivered on the main queue
//     (the Windows main-window thread)
//
// Faithful to the reference semantics:
//   * only the exact monitored file counts (wcscmp -> exact path compare);
//   * FILE_ACTION_MODIFIED -> onReload, rate limited ("Sleep(250)" after a
//     post — the port throttles posts to one per 250 ms);
//   * FILE_ACTION_REMOVED / FILE_ACTION_RENAMED_OLD_NAME -> onStop;
//   * the poll leg snapshots the file at start (CReadFileChanges::AddFile)
//     and compares size + last-write time (LAST_WRITE | SIZE filter).
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#pragma once

#import <Foundation/Foundation.h>

class Buffer;

NS_ASSUME_NONNULL_BEGIN

@interface NppFileMonitor : NSObject

// onReload: the file changed outside the app (NPPM_INTERNAL_RELOADSCROLLTOEND
// tail — Notepad_plus::command does buf->reload()).
// onStop: the file was removed or renamed away (NPPM_INTERNAL_STOPMONITORING
// tail — monitoringStartOrStopAndUpdateUI(buf, false)).
// Both blocks run on the main queue while the buffer is still open; the
// owner (NppCommandDispatcher) guarantees the buffer outlives the monitor
// (doClose stops monitoring first — NppIO.cpp:912-916).
- (instancetype)initWithBuffer:(Buffer *)buf
                      onReload:(void (^)(Buffer *buf))onReload
                        onStop:(void (^)(Buffer *buf))onStop NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;

- (void)start;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
