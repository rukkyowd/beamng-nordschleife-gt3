"""The vehicle's per-frame launch branch: straight lead, then the lane heading.

This executes the real `updateGFX` prefix from nativeAi.lua (the same slicing
style as test_retirement_early_return.py), so the argument order and shape of
the branch that actually drives the car are covered, not only the module.
"""
from pathlib import Path

from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
source = (root / 'lua/vehicle/gt3/nativeAi.lua').read_text(encoding='utf-8')
start = source.index('local function updateGFX(dtGFX)')
# Include the first line after the branch: while a launch is live, touching it
# means the launch's early return was deleted and the map/route code would run.
marker = '  if parameters.gt3RaceEnabled then'
end = source.index(marker, start) + len(marker)

lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().steering = lua.execute(
    (root / 'lua/common/gt3/nativeLaunchSteering.lua').read_text(encoding='utf-8-sig'))
lua.execute('''
local M = {_gt3LaunchSteering = steering, _applyGt3SessionSettings = function() end}
local obj = {pos = {x = 0, y = 0, z = 0}, dir = {x = 0, y = 1, z = 0}}
local acts = {}
fellThrough = false
parameters = setmetatable({}, {__index = function() fellThrough = true; return false end})
function vec3(p) return {x = p.x, y = p.y, z = p.z} end
obj.getPosition = function(self) return self.pos end
obj.getDirectionVector = function(self) return self.dir end
local function driveCar(steer, throttle, brake, parking)
  acts[#acts + 1] = {steer = steer, throttle = throttle, brake = brake, parking = parking}
end
''' + source[start:end] + '''
  end
end

-- A fresh launch: first gear throttle, and the box's straight-out lead.
M.gt3LaunchDrive = .2
M.gt3LaunchYaw, M.gt3LaunchSteerAt = 90, 6.5
updateGFX(.1)
assert(#acts == 1 and acts[1].steer == 0 and acts[1].throttle == .2,
  'the launch must pull away straight on its own throttle')
assert(acts[1].brake == 0 and acts[1].parking == 0, 'the branch must not brake or hold the car')

-- Still inside the lead: no wheel, even though the lane is 90 degrees away.
obj.pos = {x = 0, y = 6.49, z = 0}
updateGFX(.1)
assert(#acts == 2 and acts[2].steer == 0 and acts[2].throttle == .2,
  'inside the straight-out lead the car must not steer')

-- At the lead distance the wheel starts and the throttle lifts to tuck in.
obj.pos = {x = 0, y = 6.5, z = 0}
updateGFX(.1)
assert(#acts == 3, 'the launch must drive every frame')
assert(acts[3].steer == 1, 'a 90 degree lane must use full lock right, got '..tostring(acts[3].steer))
assert(acts[3].throttle == .12, 'turning must lift the launch throttle, got '..tostring(acts[3].throttle))

-- On the lane heading: the wheel straightens and the launch throttle returns.
obj.dir = {x = 1, y = 0, z = 0}
obj.pos = {x = 1, y = 6.5, z = 0}
updateGFX(.1)
assert(#acts == 4 and acts[4].steer == 0 and acts[4].throttle == .2,
  'aligned with the lane the car must straighten and keep its throttle')
assert(not fellThrough, 'a live launch must return before the map/route code')

-- A launch without a lane heading drives straight, never steers to a default.
M.gt3LaunchYaw, M.gt3LaunchOrigin = nil, nil
M.gt3LaunchDrive = .2
obj.pos = {x = 0, y = 0, z = 0}
obj.dir = {x = 0, y = 1, z = 0}
updateGFX(.1)
assert(#acts == 5 and acts[5].steer == 0 and acts[5].throttle == .2,
  'no lane heading must mean no steering')
assert(not fellThrough, 'the guided launch must still return before the map/route code')

-- The cut clears the drive: the branch must stop driving the car and the rest
-- of updateGFX may run (the cut hands the car back to the session's hold).
parameters = {gt3RaceEnabled = false}
M.gt3LaunchDrive = nil
updateGFX(.1)
assert(#acts == 5, 'a cut launch must not drive the car')
''')
print('PASS launch branch: straight lead, wheel at the lead, lift, lane alignment, no-guide and the cut')
