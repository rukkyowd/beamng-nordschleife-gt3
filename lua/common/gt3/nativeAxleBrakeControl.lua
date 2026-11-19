-- Supplemental rear-axle lock protection for global AI brake requests.
-- Uses published wheel kinematics; never drains the wheel-force accumulator.
local M={ceiling=1}
function M.fromLock(lock)
  return math.max(.1,math.min(1,1-math.max(0,lock-.10)*5))
end
function M.limit(wheels,obj,dir,up,base,dt)
  if not obj.getNodeVelocityVector then M.ceiling=1;return base,0,false end
  local maximum,count=0,0
  for _,w in pairs(wheels or {}) do
    if w.isPropulsed and not w.isBroken and w.node1 and w.node2 and (w.dynamicRadius or w.radius)
      and w.angularVelocity and (w.downForceRaw or 0)>100 then
      local axle=(obj:getNodePosition(w.node2)-obj:getNodePosition(w.node1)):normalized()
      local forward=up:cross(axle):normalized()
      if forward:dot(dir)<0 then forward=-forward end
      local hub=(obj:getNodeVelocityVector(w.node1)+obj:getNodeVelocityVector(w.node2))*.5
      local speed=hub:dot(forward)
      if speed>8 then
        local rolling=w.angularVelocity*(w.dynamicRadius or w.radius)*(w.wheelDir or 1)
        maximum=math.max(maximum,(speed-rolling)/math.max(speed,math.abs(rolling),1))
        count=count+1
      end
    end
  end
  if count==0 then M.ceiling=1;return base,0,false end
  local target=M.fromLock(maximum)
  -- Release pressure immediately; restore it progressively after rear grip returns.
  M.ceiling=target<M.ceiling and target or math.min(target,M.ceiling+math.max(0,dt)*2)
  return math.min(base,M.ceiling),maximum,true
end
return M
