on run argv
	-- The tray's whole external state, read from OUTSIDE the process:
	--   menu bars   — a status item is menu bar 2 of the process (menu bar 1 is the app menu)
	--   bgOnly      — the activation policy, i.e. whether the Dock tile exists
	--   trayItems   — how many items sit on that second menu bar
	--   windows     — an ordered-out window is not a window, so this is the tray's
	--                 SW_HIDE/SW_SHOW; a minimized one still counts, which is why the
	--                 minimized flag travels with it
	--   title       — the front window's title, for the handoff mode
	--
	-- The minimized flag is read as the attribute, not as `minimized of window 1`: the
	-- second form throws -1700 on this app's window (the coercion System Events offers for
	-- it is not a text coercion), and a probe that dies halfway tells you nothing.
	if (count of argv) > 0 then
		if item 1 of argv is "frame" then
			tell application "System Events"
				set p to first process whose name is "Notepad++"
				if (count of windows of p) is 0 then return "no-window"
				set wp to position of window 1 of p
				set ws to size of window 1 of p
				-- `as text` per number: concatenating two lists joins them with ", , , "
				-- instead of the separators asked for.
				return ((item 1 of wp) as text) & "," & ((item 2 of wp) as text) & "," & ((item 1 of ws) as text) & "," & ((item 2 of ws) as text)
			end tell
		end if
	end if

	tell application "System Events"
		if not (exists process "Notepad++") then return "no-process"
		set p to first process whose name is "Notepad++"
		set out to "menubars=" & (count of menu bars of p)
		set out to out & " bgOnly=" & (background only of p)
		if (count of menu bars of p) ≥ 2 then
			set out to out & " trayItems=" & (count of menu bar items of menu bar 2 of p)
			set out to out & " trayTitles=" & (name of menu bar items of menu bar 2 of p as string)
		else
			set out to out & " trayItems=0"
		end if
		set nw to count of windows of p
		set out to out & " windows=" & nw
		if nw > 0 then
			set minTxt to "?"
			try
				set minTxt to (value of attribute "AXMinimized" of window 1 of p)
			end try
			set out to out & " minimized=" & minTxt
			set out to out & " title=" & (name of window 1 of p)
		end if
		return out
	end tell
end run
