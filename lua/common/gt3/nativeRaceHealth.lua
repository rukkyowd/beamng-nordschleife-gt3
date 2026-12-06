-- No repair/teleport: a mechanically failed or persistently trapped car retires.
local M={}
-- Stock BeamNG AI uses 1000 aggregate beamstate damage to classify a crash.
-- Compare against the race car's starting reading, which is nonzero on spawn.
local SEVERE_CRASH_DAMAGE=1000
function M.reset()
  M.failedTime,M.trappedTime,M.rolloverTime=0,0,0
  M.anchor,M.retired,M.initialImpactDamage=nil,nil,nil
end
M.reset()
function M.retire(reason) M.retired=M.retired or reason end
function M.update(dt,pos,speed,target,requestedThrottle,engines,damage,upZ)
  if M.retired then return M.retired end
  M.rolloverTime=upZ and upZ<.2 and speed<2 and M.rolloverTime+dt or 0
  if M.rolloverTime>3 then M.retire('rollover');return M.retired end
  -- Verified Scintilla GT3 wing attachment groups, not aggregate impact energy.
  -- A detached support invalidates the calibrated aero balance.
  if damage then
    for _,name in ipairs({'spoiler_L','spoiler_R','spoiler_trunk_L','spoiler_trunk_R'}) do
      if damage.brokenBreakGroups and damage.brokenBreakGroups[name] then
        M.retired='aero_attachment_failure';return M.retired
      end
    end
    for _,wheel in pairs(damage.wheels or {}) do
      if wheel.isBroken or wheel.isTireDeflated then M.retired='wheel_failure';return M.retired end
    end
    local impact=damage.impactDamage
    if type(impact)=='number' and impact>=0 and impact<math.huge then
      M.initialImpactDamage=math.min(M.initialImpactDamage or impact,impact)
      if impact-M.initialImpactDamage>=SEVERE_CRASH_DAMAGE then
        M.retire('severe_crash_damage')
        return M.retired
      end
    end
  end
  local count,broken=0,0
  for _,engine in pairs(engines or {}) do
    count=count+1;if engine.isBroken then broken=broken+1 end
  end
  M.failedTime=count>0 and count==broken and M.failedTime+dt or 0
  if M.failedTime>2 then M.retired='engine_failure';return M.retired end
  if not M.anchor then M.anchor={x=pos.x,y=pos.y,z=pos.z} end
  local distance=(pos.x-M.anchor.x)^2+(pos.y-M.anchor.y)^2+(pos.z-M.anchor.z)^2
  if distance>9 or target<5 or requestedThrottle<.25 then
    M.trappedTime=0;M.anchor={x=pos.x,y=pos.y,z=pos.z}
  elseif speed<2 then M.trappedTime=M.trappedTime+dt end
  if M.trappedTime>30 then M.retired='recovery_no_progress' end
  return M.retired
end
function M.forwardOnlyPedals(speed,throttle,brake,parkingBrake)
  -- At walking speed the Arcade shift logic can turn brake into reverse drive.
  if speed<3 and brake>0 then
    return 0,0,math.max(parkingBrake,math.min(1,brake*3))
  end
  return throttle,brake,parkingBrake
end
function M.recoveryThrottle(throttle,speed,targetDot)
  if targetDot<0 and speed<8 then return math.min(throttle,.35) end
  return throttle
end
return M
