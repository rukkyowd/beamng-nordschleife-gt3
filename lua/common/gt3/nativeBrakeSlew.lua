-- Progressive brake-pedal shaping between the coast governor and the pedals.
--
-- The governor converts a required deceleration into a pedal request
-- (nativeCoastPlanner: pedal = requiredDecel / brakingCapability) and that
-- request reaches input.event('brake') in the same frame it is computed.
-- Nothing rate-limits it, so the pedal steps 0 -> 0.65 within one graphics
-- frame and drops back the frame the future ceiling is satisfied. On this
-- chassis (3300 Nm front / 2200 Nm rear, ~1200 kg) that step is more than
-- 2 G of mechanical deceleration: the front dampers reach the bump stops,
-- the rear axle droops, the rear wheels lock and the ABS/axle controllers
-- answer with a 0.0 <-> 0.4 pedal chop.
--
-- This module shapes the *driver demand* only. The ABS coefficient and the
-- rear-axle-lock ceiling are multiplied in after it, so a safety pressure cut
-- still releases instantly; what gets shaped is the application ramp, the
-- re-application after a lockup and the trailing release.
local M = {}
local min, max = math.min, math.max

-- A real GT3 driver needs roughly 80-120 ms to load the pads and 150-200 ms
-- to bleed them off. 10/s reaches 0.82 in ~82 ms, 3.5/s releases 0.4 in
-- ~114 ms at the AI's 60 Hz driver rate (updateGFX dt).
local DEFAULT_RISE_PER_SECOND = 14
local DEFAULT_FALL_PER_SECOND = 6.0
local EXIT_FALL_PER_SECOND = 12.0
local SNAP_TO_ZERO = 0.04

function M.reset(value)
  value = tonumber(value) or 0
  M.value = min(1, max(0, value))
  M.target = M.value
  M.rate = 0
  return M.value
end
M.reset(0)

function M.canReleaseForPreview(decision)
  if not decision or decision.reason ~= 'coast_meets_preview' then return false end
  return (decision.marginMps or 0) >= 0.5
    or (decision.coastRequiredDecelMps2 or math.huge) <= 0
end

-- target: raw pedal demand (0..1)
-- dt: seconds since the previous driver update
-- rise/fall: maximum pedal change per second on each edge; <= 0 disables
--            shaping for that edge so the request passes through untouched
-- clearRelease: the driver can accelerate or the tracked preview clears braking
-- returns shaped pedal, applied rate in pedal/second (>0 applying, <0 releasing)
function M.limit(target, dt, rise, fall, clearRelease)
  target = min(1, max(0, tonumber(target) or 0))
  dt = tonumber(dt) or 0
  if dt <= 0 then
    M.target = target
    M.rate = 0
    return M.value, 0
  end
  -- Guard against a physics hitch: one long frame must not license a step.
  if dt > .25 then dt = .25 end
  rise = tonumber(rise) or DEFAULT_RISE_PER_SECOND
  fall = tonumber(fall) or DEFAULT_FALL_PER_SECOND
  -- Once the planner has fully released the brakes, avoid trailing the
  -- previous pressure into a settled power-on exit.
  if clearRelease and target == 0 and fall > 0 then fall = max(fall, EXIT_FALL_PER_SECOND) end

  M.target = target
  local value = M.value
  local rate = 0
  if target > value then
    if rise > 0 then
      local step = min(target - value, rise * dt)
      value = value + step
      rate = step / dt
    else
      value = target
      rate = (value - M.value) / dt
    end
  elseif target < value then
    if fall > 0 then
      local step = min(value - target, fall * dt)
      value = value - step
      rate = -step / dt
    else
      value = target
      rate = (value - M.value) / dt
    end
  end
  -- Do not park a sliver of pressure on the rotors while the governor has
  -- already asked for zero: it drags the car and keeps drag torque alive.
  if target <= 0 and value < SNAP_TO_ZERO then value = 0 end

  M.value = value
  M.rate = rate
  return value, rate
end

return M
