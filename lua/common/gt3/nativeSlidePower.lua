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
  if sameSide and slip>4 and growth>.5 and M.growth>.5 then
    M.growingTime=M.growingTime+dt
  else M.growingTime=0 end
  if M.growingTime>=.12 then M.sliding=true;M.settledTime=0 end
  if M.sliding then
    local fastExit = (slip<2.5 and growth<=0)
    if slip<3 then M.settledTime=M.settledTime+dt else M.settledTime=0 end
    if fastExit or M.settledTime>=.15 then 
      M.sliding=false
    else
      local recoveryTarget = math.max(0.15, 1 - (slip-2.5)*.25)
      target = (growth >= 0) and math.min(M.ceiling, recoveryTarget) or recoveryTarget
    end
  end
  local restoreRate = (speed and speed>35) and 5.5 or 4.0
  local rate=target<M.ceiling and 1.5 or restoreRate
  M.ceiling=M.ceiling+math.max(-rate*dt,math.min(rate*dt,target-M.ceiling))
  return math.min(throttle,M.ceiling)
end
-- Recovery/three-point-turn branches bypass the normal path tracker. Do not
-- let those low-speed maneuvers feed drive torque into a high-speed spin.
function M.guard(throttle,speed,lateral,longitudinal)
  if speed>10 and math.abs(lateral)>math.max(1,math.abs(longitudinal))*.577350269 then return 0 end
  return throttle
end
return M
