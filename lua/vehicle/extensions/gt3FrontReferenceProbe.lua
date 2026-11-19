-- Read-only reference audit. Does not modify AI, vehicle inputs or physics.
local M={}
local rows,elapsed,duration,clock={},0,0,0
local function xyz(p) return {p.x,p.y,p.z} end
function M.start(seconds)
  rows={};elapsed=0;clock=0;duration=math.min(30,math.max(1,seconds or 12))
end
function M.updateGFX(dt)
  if duration<=0 then return end
  elapsed=elapsed+dt;clock=clock+dt
  if clock>=.02 then
    clock=0
    rows[#rows+1]={time=elapsed,origin=xyz(obj:getPosition()),front=xyz(obj:getFrontPosition()),
      velocity=xyz(vec3(obj:getVelocity())),smoothVelocity=xyz(vec3(obj:getSmoothRefVelocityXYZ())),
      direction=xyz(obj:getDirectionVector()),up=xyz(obj:getDirectionVectorUp()),yawRate=-obj:getYawAngularVelocity()}
  end
  if elapsed>=duration then
    local path='/gt3_front_reference_audit_'..obj:getID()..'.json'
    jsonWriteFile(path,{vehicleId=obj:getID(),rows=rows},true)
    duration=0
  end
end
return M
