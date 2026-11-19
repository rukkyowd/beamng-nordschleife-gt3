local id=assert(gameplay_missions_missionManager.getForegroundMissionId())
local m=assert(gameplay_missions_missions.getMissionById(id))
assert(m.script and not m.script.raceActive,'Reference probe requires the stationary start grid')
local vehicle=assert(be:getObjectByID(m.script.aiVehIds[1]))
__gt3ForceApiProbe=nil
vehicle:queueLuaCommand([[
  local function xyz(v) return {v.x,v.y,v.z} end
  local pos=obj:getPosition();local dir=obj:getDirectionVector();local up=obj:getDirectionVectorUp()
  local left=up:cross(dir):normalized()
  local r={vehicleId=obj:getID(),posXYZ=xyz(pos),frontPosXYZ=xyz(obj:getFrontPosition()),
    speedMps=obj:getVelocity():length(),kagoniLoaded=extensions.luukstyrethermalsandwear~=nil,
    wheels={},nodeMassKg=0}
  for _,n in pairs(v.data.nodes) do r.nodeMassKg=r.nodeMassKg+(n.nodeWeight or 0) end
  local ok,cg=pcall(function() return obj:calcCenterOfGravity(false) end)
  if ok then local delta=cg-pos;r.cgPosXYZ=xyz(cg);r.cgOriginOffsetBodyXYZ={delta:dot(dir),delta:dot(left),delta:dot(up)} else r.cgError=tostring(cg) end
  local forceOk,force=pcall(function() return obj:calcTotalAeroForces() end)
  if forceOk then r.aeroForceXYZ=xyz(force) else r.aeroError=tostring(force) end
  local first,last=math.huge,-math.huge
  for _,w in pairs(wheels.wheels) do
    local hub=(obj:getNodePosition(w.node1)+obj:getNodePosition(w.node2))*.5
    local along=hub:dot(dir);first=math.min(first,along);last=math.max(last,along)
    r.wheels[#r.wheels+1]={name=w.name,originOffsetBodyXYZ={along,hub:dot(left),hub:dot(up)}}
  end
  r.wheelbaseM=last-first
  obj:queueGameEngineLua('__gt3ForceApiProbe='..serialize(r))
]])
return 'Queued stationary engine-force/reference-frame probe'
