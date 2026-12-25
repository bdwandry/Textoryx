// NppSpecialView.h — Phase 104. The state half of the View ▸ Post-It /
// Distraction Free pair: the reference's VisibleGUIConf struct and the
// restore button's status bitmask.
//
// The reference keeps both beside the three toggles it shares them between
// (Notepad_plus.h:111-131 and lesDlgs.h:28-31); the port keeps the data here
// and the toggles in NppCommandDispatcher.mm, which is the port of
// Notepad_plus and owns the window, the view manager, the docking manager and
// the command dispatch the toggles drive.
//
// The struct is the reference's field for field, with three transcriptions
// named where they are declared: the window style (DWORD_PTR GWL_STYLE →
// NSWindowStyleMask), the saved window placement (WINDOWPLACEMENT → the
// frame rect plus a "was saved" flag, the two things the reference's
// _winPlace.length test and SetWindowPlacement actually consume on this
// path), and the visible-container list (std::vector<DockingCont*> → an
// NSMutableArray of the same container views; ARC manages an ObjC pointer
// struct member, it does not manage one inside a std::vector, and the
// reference's raw pointers name containers that live as long as the
// application).

#ifndef NppSpecialView_h
#define NppSpecialView_h

#include <vector>
#import <AppKit/AppKit.h>

@class NppDockingContainerView;

// lesDlgs.h:28-31 — the restore button's status bitmask, verbatim. The
// button dispatches by these bits (lesDlgs.cpp:58-84): Distraction Free
// first, then Post-It out of a Post-It+FullScreen pair, then FullScreen,
// then Post-It.
const int buttonStatus_nada            = 0;   // 0000 0000
const int buttonStatus_fullscreen      = 1;   // 0000 0001
const int buttonStatus_postit          = 2;   // 0000 0010
const int buttonStatus_distractionFree = 4;   // 0000 0100

// Notepad_plus.h:111-131 — VisibleGUIConf, verbatim field for field (the
// three transcriptions are named in the file header and beside each field).
struct NppVisibleGUIConf final
{
	bool _isPostIt = false;
	bool _isFullScreen = false;
	bool _isDistractionFree = false;

	//Used by postit & fullscreen
	bool _isMenuShown = true;
	// GWL_STYLE's saved value → the saved style mask. The reference stores
	// DWORD_PTR and falls back to WS_OVERLAPPEDWINDOW|WS_CLIPCHILDREN when
	// SetWindowLongPtr answers 0; a style mask cannot fail that way, so the
	// fallback has nothing to do here.
	NSWindowStyleMask _preStyleMask = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
									  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;

	//used by postit
	bool _isTabbarShown = true;
	bool _isAlwaysOnTop = false;
	bool _isStatusbarShown = true;

	//used by fullscreen — the reference's WINDOWPLACEMENT _winPlace: the
	//.length test is the "was anything saved" flag (Notepad_plus.cpp:6157-6158
	//sets it, :6266-6277 consumes it), and the placement's consumed content
	//on this path is the frame rect (the reference restores the showCmd
	//maximized variant or the whole placement; the port's windows carry their
	//zoom state in the frame AppKit restores).
	NSRect _winFrame = NSZeroRect;
	bool _hasWinFrame = false;

	//used by distractionFree
	bool _was2ViewModeOn = false;
	std::vector<NppDockingContainerView *> _pVisibleDockingContainers;
};

#endif /* NppSpecialView_h */
