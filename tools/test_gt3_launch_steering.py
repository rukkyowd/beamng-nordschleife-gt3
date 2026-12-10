"""Launch heading controller: right/left sign, wrap, clamp and the turn lift."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().launch = lua.execute((root / 'lua/common/gt3/nativeLaunchSteering.lua').read_text(encoding='utf-8-sig'))
lua.execute('''
-- Yaw grows clockwise: facing north, a target to the east is a right turn.
local steer, throttle = launch.command(90, {x = 0, y = 1}, .2)
assert(steer > .5, 'a target to the right must steer right, got ' .. steer)
assert(math.abs(steer - 1) < 1e-12, 'a 90 degree error is full lock, got ' .. steer)
assert(math.abs(throttle - .12) < 1e-12, 'turning must lift to the launch lift')

steer, throttle = launch.command(-90, {x = 0, y = 1}, .2)
assert(steer < -.5 and math.abs(throttle - .12) < 1e-12,
  'a target to the left must steer left and lift, got ' .. steer)

-- Aligned: no steering, the launch keeps its own throttle.
steer, throttle = launch.command(0, {x = 0, y = 1}, .2)
assert(steer == 0, 'aligned heading must not steer, got ' .. steer)
assert(math.abs(throttle - .2) < 1e-12, 'aligned heading must keep the throttle')

-- Small error: steer but do not lift.
steer, throttle = launch.command(5, {x = 0, y = 1}, .2)
assert(steer > 0 and steer < .6, 'a small right error must steer gently, got ' .. steer)
assert(math.abs(throttle - .2) < 1e-12, 'a small error must not lift')

-- Wrap: heading 350 is -10 degrees, so a target of 10 is a 20 degree right turn.
local yaw = math.rad(350)
steer = launch.command(10, {x = math.sin(yaw), y = math.cos(yaw)}, .2)
assert(steer > .4 and steer < 1, 'the error must wrap the short way round, got ' .. steer)

-- Wrap the other way: heading 10, target 350 is a 20 degree left turn.
yaw = math.rad(10)
steer = launch.command(350, {x = math.sin(yaw), y = math.cos(yaw)}, .2)
assert(steer < -.4 and steer > -1, 'the wrap must work left too, got ' .. steer)

-- Clamp: a near half-turn cannot ask for more than full lock.
steer = launch.command(179, {x = 0, y = 1}, .2)
assert(steer == 1, 'steering must clamp to full lock, got ' .. steer)
steer = launch.command(-179, {x = 0, y = 1}, .2)
assert(steer == -1, 'steering must clamp left too, got ' .. steer)

-- The straight-out lead: the wheel only turns once the car has left the box.
assert(not launch.due({x = 0, y = 0, z = 0}, {x = 6.49, y = 0, z = 0}, 6.5),
  'inside the straight-out lead the launch must not steer')
assert(launch.due({x = 0, y = 0, z = 0}, {x = 6.5, y = 0, z = 0}, 6.5),
  'at the lead distance the turn must start')
assert(launch.due({x = 0, y = 0, z = 0}, {x = 4, y = 3, z = 0}, 5),
  'the gate must measure true distance, not one axis')
assert(not launch.due(nil, {x = 0, y = 0, z = 0}, 6.5),
  'before the origin is measured the launch must drive straight')
assert(launch.due({x = 1, y = 1, z = 1}, {x = 1, y = 1, z = 1}, nil),
  'no lead distance means no straight-out wait')

-- The controller never raises the launch's own throttle.
steer, throttle = launch.command(90, {x = 0, y = 1}, .45)
assert(math.abs(throttle - .12) < 1e-12, 'the lift must cap, not raise, the throttle')
''')
print('PASS launch heading controller: right/left sign, aligned neutral, wrap both ways, full-lock clamp and the turn lift')
