local M = {enabled = false} -- Author: _N_S_ (speed control rewritten)
-- Pit limiter: caps the throttle so the car holds target + offset km/h (true speed, cascaded speed / acceleration control).
-- JBeam parameters (all optional): target, offset (km/h), accelTimeConstant (s), maxAccel (m/s^2), kI, kP

local gt3Gauges = nil

local debug = false

local cfg = {setpoint = 49.8 / 3.6, accelTimeConstant = 1.0, maxAccel = 8, kI = 0.4, kP = 0.04, holdGuess = 0.15}
local st = {speed = nil, accel = 0, integral = 0.15, overrideSet = false}

local function sendCurrentState()
	-- Publish the limiter state on the electrics stream so external HUD apps
	-- (GT3 Relative / GT3 Cluster) can show it; the in-car dash keeps its own
	-- callback below.
	if electrics and electrics.values then electrics.values.gt3PitLimiter = M.enabled and 1 or 0 end
	if not gt3Gauges then
		gt3Gauges = controller.getControllerSafe("gt3Gauges")
		if debug then dump("sendCurrentState not gt3Gauges gt3Gauges", gt3Gauges) end
	end

	if gt3Gauges then gt3Gauges.setPitLimiter(M.enabled) end
end

local function resetControl()
	st.speed = nil
	st.accel = 0
	st.integral = cfg.holdGuess
end

local function releaseOverride()
	if st.overrideSet then
		electrics.values.throttleOverride = nil
		st.overrideSet = false
	end
end

local function pitLimiter_on_off()
	if debug then dump("pitLimiter_on_off before", M.enabled) end
	M.enabled = not M.enabled
	resetControl()
	if not M.enabled then releaseOverride() end
	if debug then dump("pitLimiter_on_off after", M.enabled) end

	sendCurrentState()
end

local function getEnabled()
	if debug then dump("getEnabled enabled", M.enabled) end
	return M.enabled
end

local function updateGFX(dt)
	if not M.enabled then
		releaseOverride()
		return
	end
	if not dt or dt <= 0 then return end

	-- true speed, lightly smoothed, and its derivative
	local speed = math.abs(electrics.values.airspeed or 0)
	if st.speed == nil then st.speed = speed end
	local lastSpeed = st.speed
	st.speed = st.speed + (speed - st.speed) * math.min(1, dt / 0.05)
	local accel = (st.speed - lastSpeed) / dt
	st.accel = st.accel + (accel - st.accel) * math.min(1, dt / 0.1)

	local driverThrottle = math.min(math.max(input.throttle or 0, 0), 1)

	-- outer loop: speed error -> wanted acceleration; inner loop: acceleration error -> throttle cap
	local wantedAccel = math.max(-2, math.min(cfg.maxAccel, (cfg.setpoint - st.speed) / cfg.accelTimeConstant))
	local accelError = wantedAccel - st.accel
	st.integral = math.min(math.max(st.integral + cfg.kI * accelError * dt, 0), 1)
	st.integral = math.min(st.integral, driverThrottle + 0.05) -- follow the driver when he asks for less (no wind-up)
	local cap = math.min(math.max(st.integral + cfg.kP * accelError, 0), 1)

	electrics.values.throttleOverride = math.min(driverThrottle, cap)
	st.overrideSet = true

	if debug then dump("updateGFX speed km/h", st.speed * 3.6, "cap", cap, "driver", driverThrottle) end
end

local function reset()
	resetControl()
	if not M.enabled then releaseOverride() end
	sendCurrentState()
end

local function init(jbeamData)
	local function num(key, default)
		local x = tonumber(jbeamData[key])
		return type(x) == "number" and x or default
	end
	local target = num("target", 50)
	local offset = num("offset", -0.2)
	cfg.setpoint = (target + offset) / 3.6
	cfg.accelTimeConstant = math.max(0.2, num("accelTimeConstant", 1.0))
	cfg.maxAccel = num("maxAccel", 8)
	cfg.kI = num("kI", 0.4)
	cfg.kP = num("kP", 0.04)
	resetControl()
	st.overrideSet = false

	if debug then dump("init jbeamData", jbeamData) end
	if debug then dump("init cfg", cfg) end
end

M.pitLimiter_on_off = pitLimiter_on_off
M.getEnabled = getEnabled

M.init = init
M.reset = reset
M.updateGFX = updateGFX
return M
