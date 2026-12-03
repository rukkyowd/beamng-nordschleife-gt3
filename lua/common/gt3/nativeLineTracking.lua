-- Bounded feedback for road-relative drift. It changes steering only; tyre
-- authority, speed planning, native slide recovery and traffic paths stay owned
-- by their existing controllers. Explicit opt-in until full-lap validation.
local M={correction=0,settling=false,settledSeconds=0}
local function xyz(v)return {v.x or v[1],v.y or v[2],v.z or v[3]}end
local function dot(a,b)return a[1]*b[1]+a[2]*b[2]+a[3]*b[3]end
local function clamp(x,low,high)return math.max(low,math.min(high,x))end
function M.reset()M.correction=0;M.settling=false;M.settledSeconds=0;M.previousSlip=nil end
function M.update(state,dt)
  local reason
  if not state.enabled then reason='disabled'
  elseif not state.reference or not state.velocity then reason='missing_reference'
  elseif state.joinFraction<.999 then reason='joining'
  elseif not state.clearAir or state.traffic then reason='traffic'
  elseif state.egoAnchored then reason='other_tracking_experiment'
  elseif state.speed<10 or state.forward<2 then reason='low_speed_or_reverse' end
  if reason then M.reset();return 0,{active=false,reason=reason,correction=0}end
  local elapsed=math.max(0,math.min(dt or 0,.1))
  local slipRate=M.previousSlip and elapsed>0 and (state.bodySlipDeg-M.previousSlip)/elapsed or 0
  M.previousSlip=state.bodySlipDeg
  -- Match the yaw rate of the driven line. This damps alternating steering
  -- directly, before slip recovery has to cut torque on a clear straight.
  local yawCorrection=0
  if state.yawRateRight and state.reference.kL and not state.recovering and math.abs(state.bodySlipDeg)<8 then
    local desiredYawRight=-state.reference.kL*state.speed
    local speedWeight=clamp((state.speed-18)/25,0,1)
    yawCorrection=clamp(.10*speedWeight*(desiredYawRight-state.yawRateRight),-.06,.06)
  end
  if state.reference.junction then
    M.correction=0
    return yawCorrection,{active=false,reason='junction',correction=yawCorrection,yawCorrection=yawCorrection}
  end
  if math.abs(state.bodySlipDeg)>5 or state.recovering then
    M.settling=true;M.settledSeconds=0
  end
  if M.settling then
    -- A recovering slide crosses zero slip before its yaw oscillation settles.
    -- Do not immediately add position-seeking steering at that crossing.
    if not state.recovering and math.abs(state.bodySlipDeg)<3 and math.abs(slipRate)<10 then
      M.settledSeconds=M.settledSeconds+elapsed
    else M.settledSeconds=0 end
    if M.settledSeconds<.5 then
      M.correction=0
      return yawCorrection,{active=false,reason='native_recovery_settling',correction=yawCorrection,
        yawCorrection=yawCorrection,bodySlipRateDegPerSecond=slipRate,settledSeconds=M.settledSeconds}
    end
    M.settling=false;M.settledSeconds=0
  end
  local position,velocity=xyz(state.position),xyz(state.velocity)
  local sample=state.reference
  local error={position[1]-sample.preferred[1],position[2]-sample.preferred[2],position[3]-sample.preferred[3]}
  local crossTrack=dot(error,sample.lateral)
  local lateralSpeed=dot(velocity,sample.lateral)

  -- High-speed sweeper scrub attenuation:
  -- Scale maximum authority down at high speeds (0.10 at low speed down to 0.06 at 250 km/h)
  -- to eliminate high-frequency steering oscillation and tire scrub in fast sweepers.
  local speedFactor = math.max(.60, math.min(1.0, 42 / math.max(20, state.speed)))
  local maxCorr = .10 * speedFactor

  local positionTerm=math.atan(.6*crossTrack/math.max(5,state.lookahead or state.speed*.6))
  local velocityTerm=.55*math.atan(lateralSpeed/math.max(10,state.speed))
  local desired=clamp(positionTerm+velocityTerm,-maxCorr,maxCorr)
  local change=.6*elapsed
  M.correction=M.correction+clamp(desired-M.correction,-change,change)
  local command=clamp(M.correction+yawCorrection,-maxCorr,maxCorr)
  return command,{active=true,reason='road_relative_feedback',crossTrackM=crossTrack,
    lateralSpeedMps=lateralSpeed,positionTerm=positionTerm,velocityTerm=velocityTerm,
    requestedCorrection=desired,correction=command,yawCorrection=yawCorrection}
end
return M
