on run argv
	-- Press one of the main window's two buttons. These two are the whole feature: the
	-- yellow button is the reference's SC_MINIMIZE (the trayIconControler's message is
	-- sent with wParam SC_MINIMIZE, NppBigSwitch.cpp:3118-3145) and the red one is
	-- WM_CLOSE (Notepad_plus_Window.cpp's Destroy, which the tray re-routes). Pressing
	-- them through the accessibility API is the closest thing to a hand here — nothing
	-- inside the app is asked to cooperate.
	--
	--   min  — the yellow button
	--   close— the red button
	set which to item 1 of argv
	tell application "System Events"
		-- The port by bundle identifier, never by process name — the reason and the
		-- gate are in qa/phase70/state.applescript, and in qa/phase97's `strings`.
		set portId to "org.textoryx.macos"
		set p to first process whose bundle identifier is portId
		if (count of windows of p) is 0 then return "no-window"
		set w to window 1 of p
		set btns to name of buttons of w
		if which is "min" then
			click (first button of w whose subrole is "AXMinimizeButton")
		else
			click (first button of w whose subrole is "AXCloseButton")
		end if
		return "buttons=" & (btns as string) & " clicked=" & which
	end tell
end run
