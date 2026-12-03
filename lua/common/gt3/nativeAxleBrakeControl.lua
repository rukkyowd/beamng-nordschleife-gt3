-- Supplemental rear-axle lock protection for global AI brake requests.
-- Uses published wheel kinematics; never drains the wheel-force accumulator.
local M={ceiling=1}
function M.fromLock(lock)
  return math.max(.1,math.min(1,1-math.max(0,lock-.10)*5))
end
-- Project hub velocity onto the wheel heading so lateral scrub is excluded.
function M.longitudinalSlip(wheel,obj,dir,up,minRoadSpeed)
  local radius=wheel.dynamicRadius or wheel.radius
  local av=wheel.angularVelocity or wheel.angularVelocityBrakeCouple
  if not (radius and radius>0 and av and wheel.node1 and wheel.node2 and obj.getNodeVelocityVector) then return nil end
  local axle=(obj:getNodePosition(wheel.node2)-obj:getNodePosition(wheel.node1)):normalized()
  local forward=up:cross(axle):normalized()
  if forward:dot(dir)<0 then forward=-forward end
  local hub=(obj:getNodeVelocityVector(wheel.node1)+obj:getNodeVelocityVector(wheel.node2))*.5
  local speed=hub:dot(forward)
  if speed<=minRoadSpeed then return nil end
  local rolling=av*radius*(wheel.wheelDir or 1)
  return (rolling-speed)/math.max(speed,math.abs(rolling))
end
function M.limit(wheels,obj,dir,up,base,dt)
  if not obj.getNodeVelocityVector then M.ceiling=1;return base,0,false end
  local maximum,count=0,0
  for _,w in pairs(wheels or {}) do
    if w.isPropulsed and not w.isBroken and w.angularVelocity and (w.downForceRaw or 0)>100 then
      local slip=M.longitudinalSlip(w,obj,dir,up,8)
      if slip then
        maximum=math.max(maximum,-slip)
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
