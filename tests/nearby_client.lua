-- Isolated opponent views and real AceDB. GetTime and the one-shot screen
-- timers use the same clock, including when another warning replaces one.
local NewClient = require("tests.allied_blacklist").NewClient
local OpenWindow = require("tests.settings_window")

return function(beforeLoad)
	local clock = { time = 0 }
	local client = NewClient("Reviewer", clock, nil, nil, { realAceDB = true, beforeLoad = beforeLoad })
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

	function client:Advance(seconds, options)
		local finish = clock.time + seconds
		while true do
			local nextTimer
			for _, timer in ipairs(self.timers) do
				local pending = not timer.cancelled or (options and options.deliverCancelled and not timer.fired)
				if pending and timer.due <= finish and (not nextTimer or timer.due < nextTimer.due) then
					nextTimer = timer
				end
			end
			if not nextTimer then break end
			clock.time = math.max(clock.time, nextTimer.due)
			nextTimer.fired = true
			nextTimer:Cancel()
			nextTimer.callback(nextTimer)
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

	if client.window then
		client.window:Open()
		return client, client.window
	end
	return client, OpenWindow(client)
end
