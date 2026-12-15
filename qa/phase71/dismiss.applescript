-- Phase-71 harness: dismiss one modal box of the crashing instance.
--
-- The crash road shows three MB_OK boxes in a row (the exception clause's
-- box, "Recovery initiating", "Recovery success" — winmain.cpp:388-407 and
-- the catch family). Each is an NSAlert with one "OK" button; the main
-- window has none, so "a window with an OK button" identifies the box
-- without touching anything else. One run clicks at most one box; the
-- shell loops.
on run
	tell application "System Events"
		-- The port by bundle identifier, never by process name — the reason and the
		-- gate are in qa/phase70/state.applescript, and in qa/phase97's `strings`.
		set portId to "org.textoryx.macos"
		if not (exists (first process whose bundle identifier is portId)) then return "noprocess"
		tell (first process whose bundle identifier is portId)
			repeat with w in windows
				try
					if exists (button "OK" of w) then
						click button "OK" of w
						return "clicked"
					end if
				end try
			end repeat
			return "nodialog"
		end tell
	end tell
end run
