local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id));local script=assert(m.script)
script:updateVehicleIds()
local player=script.playerVehicleId and be:getObjectByID(script.playerVehicleId)
assert(script.aiVehIds and #script.aiVehIds==1,'Focused test expects exactly one AI')
local aiVehicle=assert(be:getObjectByID(script.aiVehIds[1]))
-- The separate player had full throttle with AI disabled during the first check.
-- Keep the player role a valid active vehicle for race tracking and resets.
if player and player:getID()~=aiVehicle:getID() then
  player:setActive(1)
  player:queueLuaCommand([[ai.setMode('disabled');controller.setFreeze(1);input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai');input.event('brake',1,'FILTER_AI',nil,nil,nil,'ai')]])
end
be:enterVehicle(0,aiVehicle)
return jsonEncode({parkedPlayer=player and player:getID(),observedAI=aiVehicle:getID()})
