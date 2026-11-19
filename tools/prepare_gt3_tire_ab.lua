assert(not gameplay_missions_missionManager.getForegroundMissionId(),'End the race before the stationary tire A/B')
local vehicle=assert(be:getPlayerVehicle(0));assert(vehicle:getJBeamFilename()=='scintilla')
local model=assert(jsonReadFile('/gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla/surface_model.json'))
local row=model.stations[3900];local p=vec3(row.preferred);local q=quatFromDir(vec3(row.preferredTangent),vec3(row.up))
map.safeTeleport(vehicle:getID(),p.x,p.y,p.z,q.x,q.y,q.z,q.w,nil,nil,true,true,true)
vehicle:queueLuaCommand([[
 ai.setMode('disabled');controller.setFreeze(1)
 for _,key in ipairs({'throttle','brake','parkingbrake','steering'}) do input.setAllowedInputSource(key,'gt3_stationary_test',true) end
 input.event('throttle',0,'FILTER_AI',nil,nil,nil,'gt3_stationary_test')
 input.event('brake',1,'FILTER_AI',nil,nil,nil,'gt3_stationary_test')
 input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'gt3_stationary_test')
 input.event('steering',0,'FILTER_AI',nil,nil,nil,'gt3_stationary_test')
]])
return jsonEncode({vehicle=vehicle:getID(),posXYZ=row.preferred})
