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

-- Air jacks support the vehicle cluster during stationary service. Use a
-- bounded spring about the measured rest pose, with no relocation or reset.
local lift,blocked
local function cancelLift()
  if lift then blocked=lift.key end
  lift=nil
end
local function setJack(cmd)
  if not cmd then cancelLift();return end
  if cmd.key==blocked or not controller.isFrozen then return end
  if not lift then
    if cmd.elapsed>1.65 or not obj.applyClusterLinearAngularAccel or obj:getVelocity():length()>.25 then return end
    local nodes=v.data.refNodes and v.data.refNodes[0]
    if not nodes then return end
    lift={key=cmd.key,id=nodes.ref or nodes.cid or 0,base=vec3(obj:getPosition()),
      up=vec3(obj:getDirectionVectorUp()),forward=vec3(obj:getDirectionVector()),
      gravity=math.abs(obj:getGravity()),step=0,linear=vec3(0,0,0),angular=vec3(0,0,0)}
  end
  if lift.key~=cmd.key then cancelLift();return end
  lift.age,lift.total,lift.ttl=cmd.elapsed,cmd.duration,.65
end
local function ramp(t)
  t=math.max(0,math.min(1,t))
  return t*t*(3-2*t)
end
local function support(j,dt)
  j.ttl=j.ttl-dt
  j.age=j.age+dt
  if j.ttl<=0 or not controller.isFrozen or j.age>=j.total-.65 then cancelLift();return end
  j.step=j.step+dt
  if j.step>=.005 then
    local delta=obj:getPosition()-j.base
    local velocity=obj:getVelocity()
    if delta:squaredLength()>.31^2 or velocity:squaredLength()>.75^2 then cancelLift();return end
    local remain=j.total-j.age
    local target=.16*ramp((j.age-1)/1.65)*ramp((remain-1.2)/1.8)
    local preload=ramp((j.age-.8)/.23)*ramp((remain-.7)/.56)
    local correction=(vec3(0,0,target)-delta)*104-velocity*19
    local angle=(obj:getDirectionVectorUp():cross(j.up)+obj:getDirectionVector():cross(j.forward))*.5
    if angle:squaredLength()>.08^2 then cancelLift();return end
    local change=(angle-(j.angle or angle))*(1/j.step)
    j.angle=angle
    j.rate=(j.rate or change)*.8+change*.2
    j.angular=angle*54+j.rate*13
    if j.angular:squaredLength()>9 then j.angular:normalize();j.angular=j.angular*3 end
    j.linear=vec3(correction.x,correction.y,math.min(3,math.max(-3,correction.z))+j.gravity)*preload
    j.step=0
  end
  obj:applyClusterLinearAngularAccel(j.id,j.linear,j.angular)
end
local function update(dt)
  if not lift then return end
  local ok,err=pcall(support,lift,dt)
  if not ok then
    cancelLift()
    log('W','GT3-Pit','jack disabled for this stop '..tostring(err))
  end
end
M.update=update
M.setJack=setJack


local function reset()
  cancelLift()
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
