-- Keep race participants on the same physical tire simulation when spectating.
-- Uses KTS's vehicle-local API only; never changes a global preference.
local M={}
local saved
function M.begin(thermals,mailbox)
  if not thermals or type(thermals.setEnableAllSpawnedCarsLocal)~='function'
    or type(thermals._trafficSimulation)~='table' then return false end
  if not saved then
    saved={module=thermals,previous=thermals._trafficSimulation.enableAllSpawnedCars==true,mailbox=mailbox}
  elseif saved.module~=thermals then
    return false
  end
  thermals.setEnableAllSpawnedCarsLocal(true)
  return true
end
function M.finish(thermals,mailbox)
  local restore=saved;saved=nil
  if not restore or restore.module~=thermals then return false end
  -- A changed global mailbox is a newer user preference and takes priority.
  if mailbox~=restore.mailbox then return false end
  if thermals._trafficSimulation and thermals._trafficSimulation.enableAllSpawnedCars==true then
    thermals.setEnableAllSpawnedCarsLocal(restore.previous)
  end
  return true
end
return M
