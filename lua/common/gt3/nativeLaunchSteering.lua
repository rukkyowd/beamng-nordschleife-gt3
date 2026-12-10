-- The launch's heading controller.
--
-- The garage's pit box opens across the pit lane, so the launch drives out
-- straight and then follows the lane heading instead of the pit wall. BeamNG
-- yaw grows clockwise and the car's positive steering turns right, so a
-- positive heading error steers right.
local M = {}

-- Steering per degree of heading error, the error above which the launch lifts,
-- and the light throttle it lifts to while the wheel is turning. The lift lets
-- the car tuck into the lane instead of running wide toward the wall.
M.gain, M.liftAngle, M.liftThrottle = .035, 6, .12

-- The angle still to turn to reach targetYaw, in degrees, wrapped to +-180.
function M.headingError(targetYaw, dir)
  return (targetYaw - math.deg(math.atan2(dir.x, dir.y)) + 180) % 360 - 180
end

-- True once the car has left the box by `distance` metres: the straight-out
-- lead before the wheel turns onto the lane. No origin yet means nothing has
-- been measured, so the launch keeps driving straight rather than steering.
function M.due(origin, pos, distance)
  if not origin then return false end
  distance = distance or 0
  local x, y, z = pos.x - origin.x, pos.y - origin.y, pos.z - origin.z
  return x*x + y*y + z*z >= distance*distance
end

-- Steering for a heading target, clamped to what the input can send, and the
-- throttle to use: the launch's own throttle while aligned, the lift while the
-- wheel is still turning.
function M.command(targetYaw, dir, throttle)
  local error = M.headingError(targetYaw, dir)
  local steer = math.max(-1, math.min(1, error * M.gain))
  if math.abs(error) > M.liftAngle then throttle = math.min(throttle, M.liftThrottle) end
  return steer, throttle
end

return M
