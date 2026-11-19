-- Inverse of BeamNG wheels.lua's published pedal-to-wheel-torque mapping.
-- This converts a requested acceleration to pedal input, not tyre authority.
local M={}
local min,max=math.min,math.max
function M.configure(nodes)
  if nodes==M.nodes and M.mass then return true end
  local mass=0
  for _,node in pairs(nodes or {}) do mass=mass+(node.nodeWeight or 0) end
  M.mass=(mass>=300 and mass<=4000) and mass or nil
  M.nodes=nodes
  return M.mass~=nil
end
function M.pedal(required,budget,wheelData)
  -- Keep established full-strength braking for an urgent constraint.
  if not M.mass or required>=budget*.9 or required<=0 then return nil end
  local brakes={}
  for _,wheel in pairs(wheelData or {}) do
    local radius=wheel.dynamicRadius or wheel.radius
    local torque=wheel.brakeTorque
    local split=wheel.brakeInputSplit
    local coefficient=wheel.brakeSplitCoef
    local efficiency=wheel.brakeThermalEfficiency
    if wheel.isBroken or not radius or radius<.1 or radius>1
      or not torque or torque<=0 or not split or split<0 or split>1
      or not coefficient or coefficient<0 or not efficiency or efficiency<=0 or efficiency>1.2
      or (wheel.downForceRaw or 0)<=100 then return nil end
    brakes[#brakes+1]={force=torque*efficiency/radius,split=split,coefficient=coefficient}
  end
  if #brakes~=4 then return nil end
  local function acceleration(pedal)
    local force=0
    for _,brake in ipairs(brakes) do
      force=force+brake.force*(min(pedal,brake.split)+max(0,pedal-brake.split)*brake.coefficient)
    end
    -- The observed extra-braking gain is below the ideal torque/radius/mass
    -- gain. Reserve15% for compliance, actuator delay and unmodeled losses.
    return force/M.mass*.85
  end
  if acceleration(1)<required then return nil end
  local lo,hi=0,1
  for _=1,16 do
    local middle=(lo+hi)*.5
    if acceleration(middle)<required then lo=middle else hi=middle end
  end
  local baseline=max(.08,min(1,required/budget))
  -- First live stage bounds the reduction to half the existing command.
  local pedal=max(.08,baseline*.5,hi)
  return min(baseline,pedal),acceleration(1)
end
return M
