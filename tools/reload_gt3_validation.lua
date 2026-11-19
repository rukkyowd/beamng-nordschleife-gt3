-- Preserve the capture and invalidate the cached mission factory explicitly.
-- BeamNG missionManager uses require(), so ordinary restarts retain old flags.
local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
assert(id=='gheo_nordschleife_2026/aiRace/001-Scintilla')
local m=assert(gameplay_missions_missions.getMissionById(id))
if m.script then m.script:stopFullTelemetry('fresh_code_validation') end
-- Isolated tests watch the AI. Restore the mission's player role before
-- teardown/Reset obtains its participant ID; an inactive player returns -1.
local playerId=m.script and m.script.playerVehicleId
local player=playerId and playerId>0 and be:getObjectByID(playerId)
if player and type(player.queueLuaCommand)=='function' then
  player:setActive(1)
  be:enterVehicle(0,player)
end
package.loaded[m.missionFolder..'/script']=nil
local settings=deepcopy(m.lastUserSettings or {})
settings.setupModuleVehicles=1
gameplay_missions_missionManager.startFromWithinMission(m,settings,false)
-- MCP tests have no reliable UI fade-completion callback. Complete the
-- requested handoff through the public hook while keeping full vehicle setup.
gameplay_missions_missionManager.onScreenFadeState(1)
return 'Preserved capture; requested fresh mission factory and provided Scintilla'
