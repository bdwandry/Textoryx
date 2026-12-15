on run argv
	-- Press one row of the tray popup that is currently up, by name. The harness puts the
	-- menu up with a real right click (tray_clicker), so this is the only step that needs
	-- the accessibility API — and pressing a row is exactly what a hand does on Windows
	-- after TrackPopupMenu returns, i.e. the command runs through the same
	-- IDM_SYSTRAYPOPUP_* ids (NppBigSwitch.cpp:3152-3175).
	set rowName to item 1 of argv
	tell application "System Events"
		-- The port by bundle identifier, never by process name — the reason and the
		-- gate are in qa/phase70/state.applescript, and in qa/phase97's `strings`.
		set portId to "org.textoryx.macos"
		set p to first process whose bundle identifier is portId
		if (count of menu bars of p) < 2 then return "no-menu-bar-2"
		set mi to menu bar item 1 of menu bar 2 of p
		if (count of menus of mi) is 0 then return "no-menu"
		set m to menu 1 of mi
		repeat with rowItem in menu items of m
			try
				if (name of rowItem) is rowName then
					click rowItem
					return "clicked " & rowName
				end if
			end try
		end repeat
		return "row not found"
	end tell
end run
