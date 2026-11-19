local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id))
local vehicle=assert(be:getObjectByID(m.script.aiVehIds[1]))
__gt3DriverIdentity=nil
vehicle:queueLuaCommand([[
  controller.setFreeze(1)
  local function source(f) return type(f)=='function' and debug.getinfo(f,'S').source or type(f) end
  local r={vehicleId=obj:getID(),version=ai.gt3NativeRaceVersion,
    aiMode=ai.mode,telemetry=source(ai.getFullTelemetryState),setMode=source(ai.setMode),
    getParameters=source(ai.getParameters),surface=type(ai._gt3Surface),
    packageAiMatches=package.loaded.ai==ai,packageNativeMatches=package.loaded['gt3/nativeAi']==ai,
    parameters=ai.getParameters and ai.getParameters(),nativePackageType=type(package.loaded['gt3/nativeAi'])}
  obj:queueGameEngineLua('__gt3DriverIdentity='..serialize(r))
]])
return jsonEncode({queuedVehicle=vehicle:getID(),globalAiSource=FS:getFileRealPath('/lua/vehicle/ai.lua'),nativeSource=FS:getFileRealPath('/lua/vehicle/gt3/nativeAi.lua')})
