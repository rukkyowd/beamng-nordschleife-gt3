for i=0,be:getObjectCount()-1 do
  be:getObject(i):queueLuaCommand("controller.setFreeze(1);input.event('throttle',0,'FILTER_AI',nil,nil,nil,'ai');input.event('brake',1,'FILTER_AI',nil,nil,nil,'ai');input.event('parkingbrake',1,'FILTER_AI',nil,nil,nil,'ai')")
end
return 'Held all vehicles for initialization checks'
