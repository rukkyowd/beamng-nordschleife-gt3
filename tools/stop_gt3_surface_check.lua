local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id))
if m.script then m.script:stopFullTelemetry('surface_check_end');m.script:stageGrid() end
return 'Stopped capture and held grid'
