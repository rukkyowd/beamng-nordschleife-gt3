"""Execute actual updateGFX entry before all map/route branches."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
source=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
start=source.index('local function updateGFX(dtGFX)')
end=source.index('  if mapData ~= mapmgr.mapData then',start)
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().health=lua.execute((root/'lua/common/gt3/nativeRaceHealth.lua').read_text())
lua.execute('''
local M={_gt3Health=health}
local dt,parameters,currentRoute,lastCommand=nil,{gt3RaceEnabled=true},nil,{throttle=0}
obj={getPosition=function() return {x=0,y=0,z=0} end,
getSmoothRefVelocityXYZ=function() return 0,0,0 end,
getVelocity=function() return {length=function() return 0 end} end}
powertrain={getDevicesByCategory=function() return {{isBroken=true}} end}
local held=0
local function driveCar(s,t,b,p) assert(t==0 and b==1 and p==1);held=held+1 end
''' + source[start:end] + '''
end
for i=1,30 do updateGFX(.1) end
assert(M.gt3RetirementReason=='engine_failure' and held>0)
''')
assert source.count('M._gt3Health.update(')==1
print('PASS actual updateGFX retires broken engine without map/route or driveToTarget')
