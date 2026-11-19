local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id));local vehicle=assert(be:getObjectByID(m.script.aiVehIds[1]))
vehicle:queueLuaCommand([[local p=ai.getParameters();obj:queueGameEngineLua('_gt3DriverTrace='..serialize({id=obj:getID(),trace=ai.gt3CommandTrace,parameters=p,aggression=ai.extAggression,mode=ai.mode}))]])
return jsonEncode(_gt3DriverTrace or {pending=true})
