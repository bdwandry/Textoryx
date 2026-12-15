on run argv
	-- Two readings of the tray item:
	--   (no argument) — its position and size, which is where tray_clicker has to shoot.
	--                   The status item is item 1 of the process's SECOND menu bar.
	--   "menu"        — the popup that is currently up: how many rows, their names, and
	--                   its rectangle. Only a menu that was put up by a click (or by
	--                   popUpMenuPositioningItem:) shows here: the item itself never has
	--                   an attached menu, because attaching one would eat the left and
	--                   middle clicks (see the README).
	tell application "System Events"
		-- The port by bundle identifier, never by process name — the reason and the
		-- gate are in qa/phase70/state.applescript, and in qa/phase97's `strings`.
		set portId to "org.textoryx.macos"
		set p to first process whose bundle identifier is portId
		if (count of menu bars of p) < 2 then return "no-menu-bar-2"
		set mi to menu bar item 1 of menu bar 2 of p
		set pos to position of mi
		set sz to size of mi
		if (count of argv) > 0 and item 1 of argv is "menu" then
			if (count of menus of mi) is 0 then return "no-menu"
			set m to menu 1 of mi
			set out to "rows=" & (count of menu items of m)
			repeat with rowItem in menu items of m
				set nm to ""
				try
					set nm to name of rowItem
				end try
				set out to out & " [" & nm & "]"
			end repeat
			set mp to position of m
			set ms to size of m
			set out to out & " rect=" & (item 1 of mp) & "," & (item 2 of mp) & "," & (item 1 of ms) & "," & (item 2 of ms)
			return out
		end if
		return "pos=" & (item 1 of pos) & "," & (item 2 of pos) & " size=" & (item 1 of sz) & "," & (item 2 of sz)
	end tell
end run
