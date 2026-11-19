-- Measured steering geometry. Caller opts into live actuation explicitly.
local M={}
local atan,abs,min,max=math.atan,math.abs,math.min,math.max
function M.inputForAngle(model,angle)
  local p=model.points
  if angle>=p[1].wheelAngleRad then return p[1].input end
  if angle<=p[#p].wheelAngleRad then return p[#p].input end
  for i=2,#p do if angle>=p[i].wheelAngleRad then
    local t=(angle-p[i-1].wheelAngleRad)/(p[i].wheelAngleRad-p[i-1].wheelAngleRad)
    return p[i-1].input+t*(p[i].input-p[i-1].input)
  end end
end
function M.control(model,state)
  if not model or state.speed<3 then return nil end
  local a=model.frontReferenceToRearAxleM;local k=state.curvature
  -- The validated spline is the front-reference trajectory; convert its
  -- curvature and tangent to the rear-axle/chassis bicycle reference.
  local rearK=k/math.sqrt(max(.05,1-(a*k)^2))
  local bodyHeadingError=state.headingError-atan(a*rearK)
  local desiredYaw=state.speed*rearK
  local feedforward=atan(model.wheelbaseM*rearK)
  local correction=.7*bodyHeadingError-atan(1.2*state.crossTrackError/(state.speed+3))+.2*(desiredYaw-state.yawRate)
  local angle=feedforward+correction
  return M.inputForAngle(model,angle),{feedforwardRad=feedforward,correctionRad=correction,
    desiredWheelAngleRad=angle,desiredYawRate=desiredYaw,bodyHeadingError=bodyHeadingError}
end
return M
