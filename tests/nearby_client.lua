-- Isolated opponent views and real AceDB. GetTime and the one-shot screen
-- timers use the same clock, including when another warning replaces one.
local NewClient = require("tests.allied_blacklist").NewClient
local OpenWindow = require("tests.settings_window")

return function()
	local clock = { time = 0 }
	local client = NewClient("Reviewer", clock, nil, nil, { realAceDB = true })
	local env = client.env
	env.UnitIsEnemy = function(_, unit) return unit ~= "player" and client.units[unit] ~= nil end
	env.GetGuildInfo = function(unit)
		local player = client.units[unit]
		if player then return player.guild end
	end

	local NewTimer = env.C_Timer.NewTimer
	function env.C_Timer.NewTimer(delay, callback)
		local timer = NewTimer(delay, callback)
		timer.due = clock.time + delay
		return timer
	end

	function client:Advance(seconds)
		local finish = clock.time + seconds
		while true do
			local nextTimer
			for _, timer in ipairs(self.timers) do
				if not timer.cancelled and timer.due <= finish and (not nextTimer or timer.due < nextTimer.due) then
					nextTimer = timer
				end
			end
			if not nextTimer then break end
			clock.time = nextTimer.due
			nextTimer:Cancel()
			nextTimer.callback()
		end
		clock.time = finish
	end

	function client:AlertText()
		local alert = self.ChanUIKillOnSightAlert
		if not alert or not alert:IsVisible() then return nil end
		for _, frame in ipairs(self.frames) do
			if frame.GetParent and frame:GetParent() == alert and frame:IsObjectType("FontString") and frame:IsVisible() then
				return frame:GetText()
			end
		end
	end

	return client, OpenWindow(client)
end
