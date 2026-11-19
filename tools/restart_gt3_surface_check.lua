local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
assert(id=='gheo_nordschleife_2026/aiRace/001-Scintilla')
local m=assert(gameplay_missions_missions.getMissionById(id))
if m.script then m.script:stopFullTelemetry('surface_check_restart') end
local settings=deepcopy(m.lastUserSettings or {});settings.setupModuleVehicles=1
gameplay_missions_missionManager.startFromWithinMission(m,settings,true)
return 'Restarted controlled GT3 check'
