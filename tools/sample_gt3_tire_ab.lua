local vehicle=assert(be:getPlayerVehicle(0))
vehicle:queueLuaCommand([[
 local out={vehicle=obj:getID(),rawStaticFriction=obj:getStaticFrictionCoef(),speedMps=obj:getVelocity():length(),applied={}}
 local module=extensions.luukstyrethermalsandwear
 if module and module._gripRefresh then
  out.applied=module._gripRefresh.applied
  out.thermalPaused=module.getThermalSimulationPaused and module.getThermalSimulationPaused()
 end
 obj:queueGameEngineLua('_gt3TireAB='..serialize(out))
]])
return jsonEncode(_gt3TireAB or {pending=true})
