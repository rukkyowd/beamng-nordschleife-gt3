-- Progressive drive-torque release for a growing slide, before spin recovery.
local M={ceiling=1,previous=nil,growth=0,growingTime=0,previousSigned=nil,sliding=false,settledTime=0}
function M.reset() M.ceiling=1;M.previous=nil;M.growth=0;M.growingTime=0;M.previousSigned=nil;M.sliding=false;M.settledTime=0 end
function M.limit(throttle,slipDeg,dt,speed)
  dt=math.max(.001,dt or 0)
  local slip=math.abs(slipDeg)
  local growth=M.previous and (slip-M.previous)/dt or 0
  local sameSide=not M.previousSigned or slipDeg*M.previousSigned>0
  M.previousSigned=slipDeg
  M.previous=slip
  M.growth=M.growth+(growth-M.growth)*math.min(1,dt*8)
  local target=1
  if sameSide and slip>5.5 and growth>.6 and M.growth>.6 then
    M.growingTime=M.growingTime+dt
  else M.growingTime=0 end
  if M.growingTime>=.12 then M.sliding=true;M.settledTime=0 end
  if M.sliding then
    local fastExit = (slip<3.0 and growth<=0)
    if slip<3.5 then M.settledTime=M.settledTime+dt else M.settledTime=0 end
    if fastExit or M.settledTime>=.15 then 
      M.sliding=false
    else
      local recoveryTarget = math.max(0.18, 1 - (slip-3.0)*.24)
      target = (growth >= 0) and math.min(M.ceiling, recoveryTarget) or recoveryTarget
    end
  end
  local restoreRate = (speed and speed>35) and 6.5 or 5.0
  local rate=target<M.ceiling and 1.5 or restoreRate
  M.ceiling=M.ceiling+math.max(-rate*dt,math.min(rate*dt,target-M.ceiling))
  return math.min(throttle,M.ceiling)
end
-- Return part of the legacy throttle cut when the current slip and its
-- filtered trend are both unwinding. TCS and spin recovery still apply.
function M.exitPowerBlend(slipDeg,lateralG,wheelSlip)
  local slip=math.abs(slipDeg)
  if not M.previous or M.previousSigned*slipDeg<=0 or slip>=M.previous
    or M.growth>=0 or M.sliding then return 0 end
  local gripWeight=math.min((5.5-slip)/1.5,(1.3-lateralG)/.4,(.10-wheelSlip)/.03)
  return .60*math.max(0,math.min(1,gripWeight))
end
-- Recovery/three-point-turn branches bypass the normal path tracker. Do not
-- let those low-speed maneuvers feed drive torque into a high-speed spin.
function M.guard(throttle,speed,lateral,longitudinal)
  if speed>10 and math.abs(lateral)>math.max(1,math.abs(longitudinal))*.577350269 then return 0 end
  return throttle
end
return M
