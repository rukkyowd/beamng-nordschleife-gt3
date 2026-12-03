local id=gameplay_missions_missionManager.getForegroundMissionId()
local mission=id and gameplay_missions_missions.getMissionById(id)
local script=mission and mission.script
local ui=mission and mission.mgr and mission.mgr.modules and mission.mgr.modules.ui
local out={pendingTask=gameplay_missions_missionManager.getCurrentTaskdataTypeOrNil(),mission=id,raceActive=script and script.raceActive,aiVehicles=script and script.aiVehIds,
  player=be:getPlayerVehicleID(0),run=script and script.fullTelemetryRunId,surfaceContext=script and script.surfaceModelContext,
  buttons=ui and ui.uiLayout and ui.uiLayout.buttons,vehicles={}}
for i=0,be:getObjectCount()-1 do
  local v=be:getObject(i);out.vehicles[#out.vehicles+1]={id=v:getID(),model=v:getJBeamFilename(),config=v:getField('partConfig',''),speedKph=v:getVelocity():length()*3.6}
end
return jsonEncode(out)
