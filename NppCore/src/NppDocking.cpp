// NppDocking.cpp — see NppDocking.h.
//
// Copyright (C)2025 Notepad++ macOS port contributors.
// SPDX-License-Identifier: GPL-3.0-or-later (derivative of Notepad++, GPL-3.0).
#include "NppDocking.h"

// DockingManager::reSizeTo (DockingManager.cpp:404-563) — verbatim port. The
// display(false)/SetWindowPos calls of the reference become the result
// struct; the (*_ppMainWindow)->reSizeTo(_rcWork) tail is the caller's job
// (NppDockingManager places the client view at result.work).
NppDockLayoutResult nppDockLayout(const NppDockRect& rc, const bool containerVisible[NppDockContMax],
                                  NppDockRect rcRegion[NppDockContMax])
{
	NppDockLayoutResult out;

	// _rcWork = rc (DockingManager.cpp:410)
	NppDockRect rcWork = rc;

	// ---- set top container (DockingManager.cpp:416-433) --------------------
	rcRegion[NppDockContTop].left  = rc.left;
	rcRegion[NppDockContTop].top   = rc.top;
	rcRegion[NppDockContTop].right = rc.right - rc.left;   // width (verbatim quirk)

	if (containerVisible[NppDockContTop])
	{
		rcWork.top		+= rcRegion[NppDockContTop].bottom + NppDockSplitterWidth;
		rcWork.bottom	-= rcRegion[NppDockContTop].bottom + NppDockSplitterWidth;

		// set size of splitter
		out.splitter[NppDockContTop] = { rcRegion[NppDockContTop].left,
			                             rcRegion[NppDockContTop].top + rcRegion[NppDockContTop].bottom,
			                             rcRegion[NppDockContTop].right,
			                             NppDockSplitterWidth };
		out.splitterVisible[NppDockContTop] = true;
	}
	out.container[NppDockContTop] = rcRegion[NppDockContTop];

	// ---- set bottom container (DockingManager.cpp:436-467) -----------------
	rcRegion[NppDockContBottom].left  = rc.left;
	rcRegion[NppDockContBottom].top   = rc.top + rc.bottom - rcRegion[NppDockContBottom].bottom;
	rcRegion[NppDockContBottom].right = rc.right - rc.left;

	// create temporary rect for bottom container (rcBottom)
	NppDockRect rcBottom = rcRegion[NppDockContBottom];

	if (containerVisible[NppDockContBottom])
	{
		rcWork.bottom	-= rcRegion[NppDockContBottom].bottom + NppDockSplitterWidth;

		// correct the visibility of bottom container when height is NULL
		if (rcWork.bottom < rc.top)
		{
			rcBottom.top     = rcWork.top + rc.top + NppDockSplitterWidth;
			rcBottom.bottom += rcWork.bottom - rc.top;
			rcWork.bottom = rc.top;
		}
		if ((rcBottom.bottom + NppDockSplitterWidth) < 0)
		{
			rcWork.bottom = rc.bottom - rcRegion[NppDockContTop].bottom;
		}

		// set size of splitter
		out.splitter[NppDockContBottom] = { rcBottom.left,
			                                rcBottom.top - NppDockSplitterWidth,
			                                rcBottom.right,
			                                NppDockSplitterWidth };
		out.splitterVisible[NppDockContBottom] = true;
	}
	out.container[NppDockContBottom] = rcBottom;

	// ---- set left container (DockingManager.cpp:470-487) -------------------
	rcRegion[NppDockContLeft].left   = rc.left;
	rcRegion[NppDockContLeft].top    = rcWork.top;
	rcRegion[NppDockContLeft].bottom = rcWork.bottom;   // height (verbatim quirk)

	if (containerVisible[NppDockContLeft])
	{
		rcWork.left		+= rcRegion[NppDockContLeft].right + NppDockSplitterWidth;
		rcWork.right	-= rcRegion[NppDockContLeft].right + NppDockSplitterWidth;

		// set size of splitter
		out.splitter[NppDockContLeft] = { rcRegion[NppDockContLeft].right,
			                              rcRegion[NppDockContLeft].top,
			                              NppDockSplitterWidth,
			                              rcRegion[NppDockContLeft].bottom };
		out.splitterVisible[NppDockContLeft] = true;
	}
	out.container[NppDockContLeft] = rcRegion[NppDockContLeft];

	// ---- set right container (DockingManager.cpp:490-516) ------------------
	rcRegion[NppDockContRight].left   = rc.right - rcRegion[NppDockContRight].right;
	rcRegion[NppDockContRight].top    = rcWork.top;
	rcRegion[NppDockContRight].bottom = rcWork.bottom;

	// create temporary rect for right container (rcRight)
	NppDockRect rcRight = rcRegion[NppDockContRight];

	if (containerVisible[NppDockContRight])
	{
		rcWork.right	-= rcRegion[NppDockContRight].right + NppDockSplitterWidth;

		// correct the visibility of right container when width is NULL
		if (rcWork.right < 15)
		{
			rcRight.left    = rcWork.left + 15 + NppDockSplitterWidth;
			rcRight.right  += rcWork.right - 15;
			rcWork.right	= 15;
		}

		// set size of splitter
		out.splitter[NppDockContRight] = { rcRight.left - NppDockSplitterWidth,
		                                   rcRight.top,
		                                   NppDockSplitterWidth,
		                                   rcRight.bottom };
		out.splitterVisible[NppDockContRight] = true;
	}
	out.container[NppDockContRight] = rcRight;

	// ---- work area (DockingManager.cpp:562) --------------------------------
	out.work = rcWork;
	return out;
}

// Gripper::workHitTest (Gripper.cpp:833-906) — verbatim port. The reference
// maps the region rects from _dockData.hWnd (the docking manager window,
// i.e. the client origin) to screen; `client` carries that origin here.
int nppDockWorkHitTest(const NppDockPoint& pt,
                       const NppDockRect& client,
                       const NppDockRect rcRegion[NppDockContMax],
                       const bool containerVisible[NppDockContMax],
                       const std::vector<NppDockRect>& visibleContainerRects,
                       NppDockRect* outRegionRect)
{
	// at first test if cursor points into a visible container (the reference
	// queries each visible container's screen window rect — the caller passes
	// those in as visibleContainerRects, already in screen coords).
	for (const NppDockRect& rcCont : visibleContainerRects)
	{
		if (rcCont.left <= pt.x && pt.x <= rcCont.right &&
			rcCont.top  <= pt.y && pt.y <= rcCont.bottom)
		{
			// when it does, return with non found docking area
			return -1;
		}
	}

	// now search if cursor hits a possible docking area
	for (int iWork = 0; iWork < NppDockContMax; ++iWork)
	{
		if (!containerVisible[iWork])
		{
			NppDockRect rcCont = rcRegion[iWork];
			rcCont.right  += rcCont.left;    // width → coordinate (verbatim)
			rcCont.bottom += rcCont.top;

			if (outRegionRect != nullptr)
			{
				*outRegionRect = rcCont;
			}

			// set fix hit test width
			switch (iWork)
			{
				case NppDockContLeft:
					rcCont.right   = rcCont.left + NppDockHitTestThickness;
					rcCont.left   -= NppDockHitTestThickness;
					break;
				case NppDockContRight:
					rcCont.left    = rcCont.right - NppDockHitTestThickness;
					rcCont.right  += NppDockHitTestThickness;
					break;
				case NppDockContTop:
					rcCont.bottom  = rcCont.top + NppDockHitTestThickness;
					rcCont.top    -= NppDockHitTestThickness;
					break;
				case NppDockContBottom:
					rcCont.top     = rcCont.bottom - NppDockHitTestThickness;
					rcCont.bottom += NppDockHitTestThickness;
					break;
				default:
					break;
			}
			// MapWindowPoints(_dockData.hWnd, nullptr, ...) — client → screen
			rcCont.left += client.left;
			rcCont.right += client.left;
			rcCont.top += client.top;
			rcCont.bottom += client.top;

			if (rcCont.left <= pt.x && pt.x <= rcCont.right &&
				rcCont.top  <= pt.y && pt.y <= rcCont.bottom)
			{
				if (outRegionRect != nullptr)
				{
					// the reference maps the region rect to screen and back to
					// width/height (the float-preview rect).
					outRegionRect->left += client.left;
					outRegionRect->right += client.left;
					outRegionRect->top += client.top;
					outRegionRect->bottom += client.top;
					const long w = outRegionRect->right - outRegionRect->left;
					const long h = outRegionRect->bottom - outRegionRect->top;
					outRegionRect->right = w;   // width/height form (verbatim)
					outRegionRect->bottom = h;
				}
				return iWork;
			}
		}
	}

	// no docking area found
	return -1;
}
