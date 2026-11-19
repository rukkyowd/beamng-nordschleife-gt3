local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id));local script=assert(m.script)
assert(not script.raceActive,'Arm only on the paused start grid')
if script._surfaceCheckWrapped then return 'Already armed for this controlled test' end
local original=script.startRaceLaunch
script.startRaceLaunch=function(self,transData)
  original(self,transData)
  if self.raceActive then
    for _,vehicleId in ipairs(self.aiVehIds or {}) do
      local v=be:getObjectByID(vehicleId)
      if v then v:queueLuaCommand('if ai and ai.setParameters then ai.setParameters({gt3SurfaceLineEnabled=true,gt3SurfaceForceEnabled=true}) end') end
    end
  end
end
script._surfaceCheckWrapped=true
return 'Armed measured line and force model for this controlled test only'
