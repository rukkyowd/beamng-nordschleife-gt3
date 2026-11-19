-- No repair/teleport: a mechanically failed or persistently trapped car retires.
local M={}
function M.reset() M.failedTime=0;M.trappedTime=0;M.anchor=nil;M.retired=nil end
M.reset()
function M.update(dt,pos,speed,target,requestedThrottle,engines,damage)
  if M.retired then return M.retired end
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
function M.recoveryThrottle(throttle,speed,targetDot)
  if targetDot<0 and speed<8 then return math.min(throttle,.35) end
  return throttle
end
return M
