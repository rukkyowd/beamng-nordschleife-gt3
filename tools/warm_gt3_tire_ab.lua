local vehicle=assert(be:getPlayerVehicle(0))
vehicle:queueLuaCommand([[
 local module=assert(extensions.luukstyrethermalsandwear,'Tire model not present')
 assert(module.preheatTyres,'No supported preheat API')
 module.preheatTyres('soaked') -- module-defined per-wheel operating temperature; not thermal pause
]])
return 'Applied normal operating-temperature preheat to stationary diagnostic car only'
