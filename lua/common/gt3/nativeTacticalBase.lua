-- Geometry only: express native lateral intent about the verified smooth line.
-- The caller retains opponent checks, speed planning and all actuation.
local M={}
local function finite(x)return type(x)=='number' and x==x and math.abs(x)<math.huge end
local function xyz(p)
  if not p then return end
  local v={p.x or p[1],p.y or p[2],p.z or p[3]}
  if finite(v[1]) and finite(v[2]) and finite(v[3]) then return v end
end
local function dot(a,b)return a[1]*b[1]+a[2]*b[2]+a[3]*b[3]end
function M.frame(node,sample)
  local original,normal=xyz(node and node.posOrig),xyz(node and node.normal)
  local base,up=xyz(sample and sample.preferred),xyz(sample and sample.up)
  local center,left=xyz(sample and sample.center),xyz(sample and sample.left)
  if not(original and normal and base and up and center and left) then return nil,'missing_geometry' end
  if math.abs(dot(normal,normal)-1)>.001 or math.abs(dot(up,up)-1)>.001
      or math.abs(dot(left,left)-1)>.001 then return nil,'invalid_frame' end
  if not(finite(sample.low) and finite(sample.high) and sample.low<=sample.high) then return nil,'missing_corridor' end
  local plane,delta={},{}
  local vertical=dot(normal,up)
  for k=1,3 do plane[k]=normal[k]-up[k]*vertical;delta[k]=base[k]-original[k]end
  local gain=dot(plane,normal)
  if gain<.1 then return nil,'degenerate_lateral_axis' end
  return {original=original,normal=normal,base=base,plane=plane,gain=gain,
    baseCoordinate=dot(delta,normal),center=center,left=left,low=sample.low,high=sample.high}
end
function M.position(frame,nativeCoordinate)
  if not frame or not finite(nativeCoordinate) then return nil,'missing_intent' end
  local displacement=(nativeCoordinate-frame.baseCoordinate)/frame.gain
  local point,relative={},{}
  for k=1,3 do point[k]=frame.base[k]+frame.plane[k]*displacement;relative[k]=point[k]-frame.center[k]end
  local offset=dot(relative,frame.left)
  -- Do not quietly clamp an avoidance/hold target toward an opponent. A
  -- blocked candidate must be resolved by the caller's corridor policy.
  if offset<frame.low-1e-6 or offset>frame.high+1e-6 then return nil,'outside_surveyed_corridor' end
  return point,nil
end
function M.coordinate(frame,position)
  local p=xyz(position)
  if not frame or not p then return nil end
  local delta={}
  for k=1,3 do delta[k]=p[k]-frame.original[k]end
  return dot(delta,frame.normal)
end
return M
