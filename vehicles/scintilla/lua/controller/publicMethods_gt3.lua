local M = {init=nop}

---- ---- ---- ---- ---- TIMER ---- ---- ---- ---- ----
local gt3Timer = controller.getControllerSafe("gt3Timer")

M.gt3_timer_pause_resume = gt3Timer.gt3_timer_pause_resume
M.gt3_timer_reset        = gt3Timer.gt3_timer_reset

M.gt3_timer_get_time = gt3Timer.gt3_timer_get_time
M.gt3_timer_set_time = gt3Timer.gt3_timer_set_time
---- ---- ---- ---- ---- TIMER ---- ---- ---- ---- ----




---- ---- ---- ---- ---- LAPTIME ---- ---- ---- ---- ----
local gt3Gauges = controller.getControllerSafe("gt3Gauges")

M.setLaptime = gt3Gauges.setLaptime
---- ---- ---- ---- ---- LAPTIME ---- ---- ---- ---- ----




---- ---- ---- ---- ---- PIT LIMITER ---- ---- ---- ----
local gt3PitLimiter = controller.getControllerSafe("gt3PitLimiter")

M.pitLimiter_on_off    = gt3PitLimiter.pitLimiter_on_off
M.pitLimiterGetEnabled = gt3PitLimiter.getEnabled
---- ---- ---- ---- ---- PIT LIMITER ---- ---- ---- ----




---- ---- ---- ---- ---- setPIT LIMITER ---- ---- ---- ---- ----
local gt3Gauges = controller.getControllerSafe("gt3Gauges")

M.setPitLimiter = gt3Gauges.setPitLimiter
---- ---- ---- ---- ---- setPIT LIMITER ---- ---- ---- ---- ----


return M

--[[
	Usage:
		local gt3_publicMethods = nil

		In "onInit" or in "initLastStage":
			-- !!! require must be after initialization of controllers !!!
			-- !!! require must be after initialization of controllers !!!
			-- !!! require must be after initialization of controllers !!!

			gt3_publicMethods = require("controller/publicMethods_gt3")
		END

		if gt3_publicMethods.gt3_timer_pause_resume then
			gt3_publicMethods.gt3_timer_pause_resume()
		end

		if gt3_publicMethods.gt3_timer_reset then
			gt3_publicMethods.gt3_timer_reset()
		end

		if gt3_publicMethods.gt3_timer_get_time then
			local time = gt3_publicMethods.gt3_timer_get_time()
			print(time)
		end

		if gt3_publicMethods.gt3_timer_set_time then
			gt3_publicMethods.gt3_timer_set_time((76 * 60 + 54) * 1000 + 321) -- MS -- 76:54:321 will be on racelogic
		end

		if gt3_publicMethods.setLaptime then
			gt3_publicMethods.setLaptime((76 * 60 + 54) * 1000 + 321) -- MS -- 76:54:321 will be on Laptime
		end

		if gt3_publicMethods.pitLimiter_on_off then
			gt3_publicMethods.pitLimiter_on_off()
		end

		if gt3_publicMethods.pitLimiterGetEnabled then
			print(gt3_publicMethods.pitLimiterGetEnabled())
		end
	END
]]