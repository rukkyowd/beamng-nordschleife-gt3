local id=gameplay_missions_missionManager.getForegroundMissionId()
if id then
  local m=gameplay_missions_missions.getMissionById(id)
  if m.script then m.script:stopFullTelemetry('surface_diagnostics') end
  gameplay_missions_missionManager.stop(m,{ignoreFade=true})
end
return 'Ended controlled race; preserved recordings'
