"""Actual Lua race-health decisions, using verified engine state fields."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().health=lua.execute((root/'lua/common/gt3/nativeRaceHealth.lua').read_text())
lua.execute('''
local p={x=0,y=0,z=0}
local function update(damage)
 return health.update(.1,p,50,60,1,{engine={isBroken=false}},damage)
end
assert(update({brokenBreakGroups={door_L=true},wheels={{isBroken=false}}})==nil)
for _,name in ipairs({'spoiler_L','spoiler_R','spoiler_trunk_L','spoiler_trunk_R'}) do
 health.reset();assert(update({brokenBreakGroups={[name]=true}})=='aero_attachment_failure')
 assert(update({})=='aero_attachment_failure') -- latched until reset
end
health.reset();assert(update({wheels={{isBroken=true}}})=='wheel_failure')
health.reset();assert(update({wheels={{isTireDeflated=true}}})=='wheel_failure')
health.reset();assert(update({})==nil)
for i=1,21 do health.update(.1,p,0,40,1,{engine={isBroken=true}}) end
assert(health.retired=='engine_failure')
''')
print('PASS race health: aero attachments, wheels, healthy/cosmetic damage, reset and engine failure')
