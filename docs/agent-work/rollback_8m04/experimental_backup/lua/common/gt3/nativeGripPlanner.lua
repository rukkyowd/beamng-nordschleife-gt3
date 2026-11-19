-- GT3 planner policy; physical estimates are not proof of maximum safe speed.
local M={}
function M.accelerationWindow(target,error,enabled)
  local native=.25*target
  if not enabled or error<=0 or error>=native then return native end
  -- Narrow only the positive-error taper; never increase coefficient above1.
  return math.max(error,.10*target)
end
function M.steeringBase(base,speed,enabled)
  -- Peregrinus applies this speed multiplier internally. Cancel only that
  -- multiplier for GT3; leave its traffic, curvature and temporal logic intact.
  if not enabled then return base end
  return base/math.max(1,math.min(speed/30,2))
end
function M.horizon(native,speed,grip,enabled)
  if not enabled then return native end
  -- Extend actual native route planning, not a separate checkpoint speed cap.
  local braking=math.max(.3,grip)*9.80665*.65
  return math.max(native,math.min(550,speed*speed/(2*braking)+speed*.5+80))
end
function M.budget(aggression,grip,enabled,paceGain)
  local native=math.min(aggression,grip)
  if not enabled or grip~=grip or grip<=0 then return native end
  -- Use the live load-dependent estimate with a reserve. First validation
  -- stage bounds demand growth to 10%; do not invent an aero/downforce model.
  local baseline=math.max(native,math.min(grip*0.95,native*1.10))
  return math.min(grip,baseline*math.max(1,math.min(paceGain or 1,1.03)))
end
function M.vertical(raw,v1,v2,enabled)
  if not enabled then return raw end
  -- x is forward distance, z is height. Rising slope is a compression;
  -- falling slope is a crest. Only the latter creates a loss-of-contact ceiling.
  return v1.x*v2.z-v1.z*v2.x < 0 and raw or 0
end
function M.annotate(n,horizontalSq,verticalSq,enabled,brakingReserve)
  -- Brake planning reserves load-transfer/combined-force headroom; does not
  -- change local corner ceilings or the forward acceleration integrator.
  n.gt3BrakeAccel=enabled and n.acc_max and n.acc_max*math.max(.75,math.min(brakingReserve or .75,.80)) or nil
  n.gt3HorizontalSpeed=math.sqrt(horizontalSq)
  n.gt3VerticalSpeed=math.sqrt(verticalSq)
  n.gt3ConstraintReason=horizontalSq<=verticalSq and 'horizontal_curvature' or 'crest'
  n.gt3ConstraintPathIndex=n.pathidx
end
return M
