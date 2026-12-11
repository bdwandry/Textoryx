// NppDemoDockPanel.mm — see NppDemoDockPanel.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#import "NppDemoDockPanel.h"

@interface NppDemoDockPanelContentView : NSView
@property (nonatomic, copy) NSString *title;
@end

@implementation NppDemoDockPanelContentView
- (void)drawRect:(NSRect)dirtyRect
{
	// Explicit Windows colours (the port draws 1:1 regardless of the macOS
	// appearance): COLOR_BTNFACE dialog background like the reference panels.
	[[NSColor colorWithSRGBRed:240 / 255.0 green:240 / 255.0 blue:240 / 255.0
	                     alpha:1] setFill];
	NSRectFill(self.bounds);

	// A light border so the client area reads as a panel (Windows panels draw
	// their own controls; this is a placeholder).
	[[NSColor colorWithSRGBRed:0xBF / 255.0 green:0xBF / 255.0 blue:0xBF / 255.0
	                     alpha:1] setStroke];
	NSBezierPath *f = [NSBezierPath bezierPathWithRect:NSInsetRect(self.bounds, 0.5, 0.5)];
	[f setLineWidth:1];
	[f stroke];

	// Windows dialog text is black on the 3DFACE background.
	NSDictionary *attrs = @{
		NSFontAttributeName : [NSFont systemFontOfSize:13],
		NSForegroundColorAttributeName : [NSColor colorWithSRGBRed:0 green:0 blue:0 alpha:1],
	};
	NSSize sz = [self.title sizeWithAttributes:attrs];
	[self.title drawAtPoint:NSMakePoint((self.bounds.size.width - sz.width) / 2.0,
	                                    (self.bounds.size.height - sz.height) / 2.0)
	             withAttributes:attrs];
}
@end

@implementation NppDemoDockPanel
{
	NppDemoDockPanelContentView *_content;
	NSString *_name;
	NSMutableArray<NSString *> *_dmnLog;   // backing for the readonly dmnLog
}

- (instancetype)initWithName:(NSString *)name
{
	self = [super init];
	if (self)
	{
		_name = [name copy];
		_content = [[NppDemoDockPanelContentView alloc] initWithFrame:NSMakeRect(0, 0, 200, 200)];
		_content.title = _name;
		_dmnLog = [NSMutableArray array];
		_allowClose = YES;
	}
	return self;
}

- (NSMutableArray<NSString *> *)dmnLog { return _dmnLog; }

// ---- required --------------------------------------------------------------
- (NSView *)panelContentView { return _content; }
- (NSString *)panelName { return _name; }

// ---- optional (DockedWidgetData fields) ------------------------------------
- (NSInteger)panelDlgID { return 0; }
- (NSString *)panelModuleName { return @"notepad++"; }
- (NSUInteger)panelUMask { return _uMaskOverride ? _uMaskOverride : DWS_ICONTAB; }   // has a tab icon

- (NSImage *)panelIcon
{
	// A simple 16x16 colored square as the tab icon placeholder.
	NSImage *img = [[NSImage alloc] initWithSize:NSMakeSize(16, 16)];
	[img lockFocus];
	[[NSColor systemBlueColor] setFill];
	NSRectFill(NSMakeRect(2, 2, 12, 12));
	[img unlockFocus];
	return img;
}

- (NSRect)panelDefaultFloatRect
{
	// The reference places the first float at the plugin dialog's own
	// GetWindowRect (DockingManager.cpp:590-593 — arbitrary per dialog). The
	// native equivalent: a modest panel centered on the main screen so it is
	// always visible.
	const NSRect vf = NSScreen.screens.firstObject.visibleFrame;
	const CGFloat w = 380, h = 260;
	return NSMakeRect(vf.origin.x + (vf.size.width - w) / 2.0,
	                  vf.origin.y + (vf.size.height - h) / 2.0, w, h);
}

// ---- DMN_* notifications (dockingResource.h:52-58) -------------------------
- (BOOL)panelShouldClose { [_dmnLog addObject:@"CLOSE"]; return _allowClose; }
- (void)panelDockedToContainer:(NSInteger)iCont { [_dmnLog addObject:[NSString stringWithFormat:@"DOCK:%ld", (long)iCont]]; }
- (void)panelFloatingInContainer:(NSInteger)iCont { [_dmnLog addObject:[NSString stringWithFormat:@"FLOAT:%ld", (long)iCont]]; }
- (void)panelSwitchedIn { [_dmnLog addObject:@"SWITCHIN"]; }
- (void)panelSwitchedOff { [_dmnLog addObject:@"SWITCHOFF"]; }
- (void)panelFloatDropped { [_dmnLog addObject:@"FLOATDROPPED"]; }

@end
