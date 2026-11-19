"""Surveyed corner authority never removes vertical crest or fallback limits."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime()
lua.globals().grip=lua.execute((Path(__file__).resolve().parents[1]/'lua/common/gt3/nativeGripPlanner.lua').read_text())
lua.execute('''
local function plan()
 local p={planCount=9}
 for i=1,9 do
  local x=(i-1)*10
  p[i]={posOrig={x=x,y=i>4 and 2*(i-4)^2 or 0,z=1-.001*(x-40)^2},
   gt3SurfaceForceActive=true,gt3SurfaceForce={},gt3SurfaceCeiling=80,gt3SurfaceBlend=1}
 end
 for i=1,8 do local a,b=p[i].posOrig,p[i+1].posOrig;p[i].length=math.sqrt((b.x-a.x)^2+(b.y-a.y)^2+(b.z-a.z)^2)end
 p[9].length=p[8].length
 return p
end
local legacy,surveyed,vertical=plan(),plan(),plan()
grip.crestCaps(legacy,.5,13,nil)
grip.crestCaps(surveyed,.5,13,nil,true)
grip.crestCaps(vertical,.5,math.huge,nil)
local improved=0;local finite=0
for i=2,8 do
 assert(surveyed[i].gt3CrestCapSq==vertical[i].gt3CrestCapSq,'mandatory vertical crest envelope must remain identical')
 assert(surveyed[i].gt3CrestCapSq>=legacy[i].gt3CrestCapSq,'survey corner calculation must not add a duplicate cap')
 if surveyed[i].gt3CrestCapSq>legacy[i].gt3CrestCapSq then improved=improved+1 end
 if surveyed[i].gt3CrestCapSq<math.huge then finite=finite+1 end
end
assert(improved>0 and finite>0,'fixture exercises both the redundant corner cap and retained crest restriction')
for _,mode in ipairs({'inactive','merging','missing_force'}) do
 local fallback=plan()
 for i=1,9 do
  if mode=='inactive' then fallback[i].gt3SurfaceForceActive=false end
  if mode=='merging' then fallback[i].gt3SurfaceBlend=.8 end
  if mode=='missing_force' then fallback[i].gt3SurfaceCeiling=nil end
 end
 grip.crestCaps(fallback,.5,13,nil,true)
 for i=2,8 do assert(fallback[i].gt3CrestCapSq==legacy[i].gt3CrestCapSq,'unverified/alternative path retains legacy fallback')end
end
''')
print('PASS surveyed corner authority, identical mandatory vertical envelope and force/merge fallbacks')
