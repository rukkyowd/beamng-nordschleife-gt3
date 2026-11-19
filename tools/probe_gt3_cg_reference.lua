-- Read-only: compare engine CG conventions with mass-weighted live node poses.
local vehicle=assert(be:getPlayerVehicle(0))
vehicle:queueLuaCommand([[
  local function xyz(p)return{p.x,p.y,p.z}end
  local pos=obj:getPosition();local dir=obj:getDirectionVector();local up=obj:getDirectionVectorUp()
  local sum=vec3();local mass=0
  for _,node in pairs(v.data.nodes or {}) do
    if node.cid and node.nodeWeight and node.nodeWeight>0 then
      sum=sum+obj:getNodePosition(node.cid)*node.nodeWeight;mass=mass+node.nodeWeight
    end
  end
  local weighted=mass>0 and sum/mass+pos or nil
  local a=obj:calcCenterOfGravity(false);local b=obj:calcCenterOfGravity(true)
  local front=obj:getFrontPosition()
  local out={vehicleId=obj:getID(),mass=mass,origin=xyz(pos),front=xyz(front),direction=xyz(dir),
    engineFalse=xyz(a),engineTrue=xyz(b),weightedLiveNodePos=weighted and xyz(weighted),
    frontToEngineFalseM=(front-a):dot(dir),frontToEngineTrueM=(front-b):dot(dir),
    frontToWeightedM=weighted and (front-weighted):dot(dir)}
  obj:queueGameEngineLua('__gt3CgReferenceAudit='..serialize(out))
]])
return true
