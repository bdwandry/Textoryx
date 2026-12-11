// NppFileMonitor.mm — see NppFileMonitor.h for the mechanism map.
#include "NppFileMonitor.h"

#include <CoreServices/CoreServices.h>
#include <dispatch/dispatch.h>
#include <chrono>
#include <climits>
#include <cstdlib>
#include <string>
#include <vector>

#include "Buffer.h"        // Buffer::getFullPathName
#include "NppCommon.h"     // wstring2string
#include "NppFileStatus.h" // nppGetFileAttributesEx / NppFileAttributeData

@implementation NppFileMonitor
{
	Buffer *_buf;                          // Windows: MonitorInfo::_buffer
	void (^_onReload)(Buffer *);           // NPPM_INTERNAL_RELOADSCROLLTOEND
	void (^_onStop)(Buffer *);             // NPPM_INTERNAL_STOPMONITORING

	std::wstring _fullPathName;            // reference: fullFileName (captured at start)
	std::string _pathUtf8;                 // FSEvents path form
	std::string _dirUtf8;                  // reference: folderToMonitor (PathRemoveFileSpecW)

	dispatch_queue_t _queue;               // the "monitorFileOnChange thread"
	FSEventStreamRef _stream;              // CReadDirectoryChanges
	dispatch_source_t _timer;              // the 250 ms WaitTimeout + CReadFileChanges

	NppFileAttributeData _lastFileInfo;    // CReadFileChanges::_lastFileInfo baseline
	std::chrono::steady_clock::time_point _lastPost; // the "Sleep(250) — limit refresh rate"
	bool _running;
}

- (instancetype)initWithBuffer:(Buffer *)buf
                      onReload:(void (^)(Buffer *b))onReload
                        onStop:(void (^)(Buffer *b))onStop
{
	self = [super init];
	if (self)
	{
		_buf = buf;
		_onReload = [onReload copy];
		_onStop = [onStop copy];

		// monitorFileOnChange:72-78 — full path + parent directory, captured
		// once (the reference reads them when the thread starts).
		_fullPathName = buf->getFullPathName();
		_pathUtf8 = wstring2string(_fullPathName);
		// Tier-3 normalization: FSEvents reports canonical paths (/var/...
		// arrives as /private/var/...); the reference's wcscmp works because
		// Windows paths are already canonical. realpath() puts the monitored
		// path in the same space as the event paths.
		{
			char resolved[PATH_MAX];
			if (::realpath(_pathUtf8.c_str(), resolved))
				_pathUtf8 = resolved;
		}
		std::string dir = _pathUtf8.substr(0, _pathUtf8.find_last_of('/'));
		if (dir.empty())
			dir = "/";
		_dirUtf8 = dir;

		// CReadFileChanges::AddFile — baseline snapshot of size + last write.
		nppGetFileAttributesEx(_fullPathName.c_str(), _lastFileInfo);

		// The worker thread; the stream + timer both run here (the Windows
		// thread waited on {monitoring-event, dirChanges handle} with a
		// 250 ms timeout — the queue is the serial equivalent).
		_queue = dispatch_queue_create("org.notepadpp.macos.filemonitor", DISPATCH_QUEUE_SERIAL);
	}
	return self;
}

- (void)dealloc
{
	[self stop];
}

// ---------------------------------------------------------------------------
// CReadDirectoryChanges leg — FSEventStream on the parent directory.
// dwNotificationFlags = LAST_WRITE | FILE_NAME | SIZE (NppIO.cpp:80) maps to
// the item-level events FSEvents reports with kFSEventStreamCreateFlagFileEvents:
//   FILE_ACTION_MODIFIED                      -> ItemModified/ItemCreated
//   FILE_ACTION_REMOVED                       -> ItemRemoved
//   FILE_ACTION_RENAMED_OLD_NAME              -> ItemRenamed (the old path)
// ---------------------------------------------------------------------------

static void NppFSEventsCallback(ConstFSEventStreamRef, void *info, size_t numEvents,
                                void *eventPaths, const FSEventStreamEventFlags *eventFlags,
                                const FSEventStreamEventId *)
{
	NppFileMonitor *self = (__bridge NppFileMonitor *)info;
	const char **paths = static_cast<const char **>(eventPaths);
	for (size_t i = 0; i < numEvents; ++i)
		[self _handleEventPath:paths[i] flags:eventFlags[i]];
}

- (void)_handleEventPath:(const char *)pathUtf8 flags:(FSEventStreamEventFlags)flags
{
	if (!_running)
		return;

	// monitorFileOnChange:119 — wcscmp(fullFileName, fn): only the exact
	// monitored file counts (the "\\\\.\\" UNC fix at :115 is Windows-only).
	if (_pathUtf8.compare(pathUtf8) != 0)
		return;

	if (flags & (kFSEventStreamEventFlagItemRemoved | kFSEventStreamEventFlagItemRenamed))
	{
		// FILE_ACTION_REMOVED / FILE_ACTION_RENAMED_OLD_NAME branch: close
		// file (stop monitoring). Not rate limited, like the reference.
		[self _postToMain:_onStop];
		return;
	}

	// FILE_ACTION_MODIFIED branch — bDoneOnce + Sleep(250): at most one post
	// per 250 ms window.
	[self _postRateLimited:_onReload];
}

// ---------------------------------------------------------------------------
// CReadFileChanges leg — DetectChanges() on the 250 ms timeout.
// dwNotifyFilter = LAST_WRITE | SIZE (NppIO.cpp:87).
// ---------------------------------------------------------------------------

- (BOOL)_detectChanges
{
	NppFileAttributeData fInfo{};
	fInfo.dwFileAttributes = NPP_INVALID_FILE_ATTRIBUTES;
	nppGetFileAttributesEx(_fullPathName.c_str(), fInfo);

	BOOL rValue = NO;
	if (fInfo.nFileSize != _lastFileInfo.nFileSize)                        // FILE_NOTIFY_CHANGE_SIZE
		rValue = YES;
	if (fInfo.ftLastWriteTime != _lastFileInfo.ftLastWriteTime)            // FILE_NOTIFY_CHANGE_LAST_WRITE
		rValue = YES;

	_lastFileInfo = fInfo;
	return rValue;
}

// ---------------------------------------------------------------------------

- (void)_postToMain:(void (^)(Buffer *))block
{
	void (^b)(Buffer *) = [block copy];
	// The Windows hop is a PostMessage to the main window: the message runs
	// against the (still alive) buffer because the monitoring thread exits
	// only after the queue drains. The GCD hop needs one guard the Win32
	// queue never needed: stop() (buffer close / toggle off) can drop the
	// watcher while this block is in flight, and the buffer dies right
	// after the watcher (doClose stops monitoring first — NppIO.cpp:910-916)
	// — so re-check the monitor at execution time. A stopped/released
	// monitor means the watch ended; the message is the one the reference
	// thread would no longer have posted.
	__weak NppFileMonitor *wself = self;
	dispatch_async(dispatch_get_main_queue(), ^{
		NppFileMonitor *s = wself;
		if (!s || !s->_running)
			return;
		b(s->_buf); // ::PostMessage to the main window — handled on the UI thread
	});
}

- (void)_postRateLimited:(void (^)(Buffer *))block
{
	const auto now = std::chrono::steady_clock::now();
	if (_lastPost != std::chrono::steady_clock::time_point{} &&
	    now - _lastPost < std::chrono::milliseconds(250))
		return; // "Sleep(250) — Limit refresh rate"
	_lastPost = now;
	[self _postToMain:block];
}

- (void)start
{
	if (_running)
		return;
	_running = true;

	// dirChanges.AddDirectory(folderToMonitor, true, flags) — recursive watch
	// of the parent (bWatchSubtree=true); the exact-file compare filters.
	FSEventStreamContext ctx = {0, (__bridge void *)self, nullptr, nullptr, nullptr};
	_stream = FSEventStreamCreate(
		kCFAllocatorDefault, &NppFSEventsCallback, &ctx,
		(__bridge CFArrayRef) @[ [NSString stringWithUTF8String:_dirUtf8.c_str()] ],
		kFSEventStreamEventIdSinceNow,
		/*latency*/ 0.25,
		kFSEventStreamCreateFlagFileEvents);
	if (_stream)
	{
		FSEventStreamSetDispatchQueue(_stream, _queue);
		FSEventStreamStart(_stream);
	}

	// The WaitForMultipleObjects(..., 250) loop timeout.
	_timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, _queue);
	dispatch_source_set_timer(_timer,
	                          dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4),
	                          NSEC_PER_SEC / 4,
	                          NSEC_PER_SEC / 20);
	__weak NppFileMonitor *wself = self;
	dispatch_source_set_event_handler(_timer, ^{
		NppFileMonitor *s = wself;
		// The reference's WAIT_TIMEOUT branch posts unconditionally (the
		// 250 ms Sleep throttle lives in the directory-event drain only) —
		// and DetectChanges always advances the baseline, so a throttled
		// post here would silently drop the change.
		if (s && s->_running && [s _detectChanges])
			[s _postToMain:s->_onReload];
	});
	dispatch_resume(_timer);
}

- (void)stop
{
	if (!_running)
		return;
	_running = false; // stop() may race a queued callback — _running guards it

	if (_timer)
	{
		dispatch_source_cancel(_timer);
		_timer = nil;
	}
	if (_stream)
	{
		FSEventStreamStop(_stream);
		FSEventStreamInvalidate(_stream);
		FSEventStreamRelease(_stream);
		_stream = nullptr;
	}
	// dirChanges.Terminate() + fileChanges.Terminate() (NppIO.cpp:155-156);
	// the queue itself is released with the object.
}

@end
