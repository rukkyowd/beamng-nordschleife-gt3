-- Mission governor refresh and live verification entry point.
-- This extension never enrolls ambient vehicles or starts an external AI driver.
local M = {}
local targetMission = 'gheo_nordschleife_2026/aiRace/001-Scintilla'

local function refreshMission()
  if not gameplay_missions_missionManager or not gameplay_missions_missions then
    log('I', 'GT3-Live', 'Mission services not ready')
    return
  end
  local id = gameplay_missions_missionManager.getForegroundMissionId()
  if not id or id:lower() ~= targetMission:lower() then
    log('I', 'GT3-Live', 'No matching active GT3 mission: ' .. tostring(id))
    return
  end
  local mission = gameplay_missions_missions.getMissionById(id)
  if not mission or not mission.script then return end
  local path = '/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/script.lua'
  local chunk, err = loadfile(path)
  if not chunk then log('E', 'GT3-Live', tostring(err)); return end
  local factory = chunk()
  package.loaded[mission.missionFolder .. "/script"] = factory
  local updated = factory({mission=mission})
  -- Retain route, race state and authoritative participant IDs. The new methods
  -- take effect immediately; driving-module replacement waits for the next launch.
  for key,value in pairs(mission.script) do updated[key]=value end
  mission.script = updated
  for _, id in ipairs(updated.aiVehIds or {}) do
    if id ~= updated.playerVehicleId then
      local veh = be:getObjectByID(id)
      if veh then
        veh:queueLuaCommand([[
          if ai and ai.gt3NativeRaceVersion then
            package.loaded['gt3/nativeRoadGuard'] = nil
            ai._gt3RoadGuard = require('gt3/nativeRoadGuard')
          end
        ]])
      end
    end
  end
  log('I', 'GT3-Live', 'Governor refreshed; restart challenge to load mission-owned native AI')
  return mission
end

M.onExtensionLoaded = refreshMission
M.setEnabled = function(enabled) if enabled then refreshMission() end end
return M
