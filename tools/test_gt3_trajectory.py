"""Check surveyed-path and five-car traffic boundaries with production Lua."""
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
lua = LuaRuntime()
lua.execute("package.path = ... .. '/lua/common/?.lua;' .. package.path", ROOT.as_posix())
profile = json.loads((MISSION / 'surface_model.json').read_text(encoding='utf-8'))
lua.globals().profile = lua.table_from(profile, recursive=True)
samples = lua.execute('''
local surface=require('gt3/nativeSurface650')
local craft=require('gt3/nativeRacecraft')
local function xyz(a) return {x=a[1],y=a[2],z=a[3]} end
local function scaled(a,m) return {x=a[1]*m,y=a[2]*m,z=a[3]*m} end
local function at(sample,d,l,h)
  return {x=sample.preferred[1]+sample.tangent[1]*d+sample.lateral[1]*l+sample.up[1]*h,
          y=sample.preferred[2]+sample.tangent[2]*d+sample.lateral[2]*l+sample.up[2]*h,
          z=sample.preferred[3]+sample.tangent[3]*d+sample.lateral[3]*l+sample.up[3]*h}
end
assert(surface.configure(profile,profile.vehicleModel,profile.vehicleConfig,{
  mapVerified=true,level=profile.level,sourceHash=profile.sourceHashes['line_candidate.json'],
  widthM=profile.vehicle.widthM,lengthM=profile.vehicle.lengthM,
}))
local count=0
for i=1,#profile.stations,17 do
  local s=surface.sample(i,0)
  local ego={pos=xyz(s.preferred),dirVec=xyz(s.tangent),rightVec=scaled(s.lateral,-1),
    upVec=xyz(s.up),vel=scaled(s.tangent,45),width=2.1,length=4.7,speed=45}
  local function opponent(id,d,l,h,speed)
    return {id=id,pos=at(s,d,l,h),vel=scaled(s.tangent,speed),width=2.1,length=4.7}
  end
  local alternatives={
    opponent(1,16,0,6,28),
    opponent(2,16,4,0,28),
    opponent(3,18,0,0,44),
    opponent(4,-14,0,0,48),
  }
  assert(craft.followingLimit(alternatives,ego,10)==nil,'stacked, adjacent, trailing or matched pace')
  alternatives[5]=opponent(5,20,0,0,28)
  local cap=assert(craft.followingLimit(alternatives,ego,10))
  assert(cap.vehicleId==5 and cap.threatScore>1 and cap.speedMps>=28 and cap.speedMps<50)
  craft.reset()
  assert(craft.commitPass(alternatives,ego) and craft.passOpponent==5,
    'wrong committed opponent at station '..i..': '..tostring(craft.passOpponent))
  alternatives[5].pos=at(s,0,3,0)
  assert(craft.holdPass(alternatives,ego,.4), 'never abandon a move alongside')
  alternatives[5].pos=at(s,-12,3,0)
  assert(not craft.holdPass(alternatives,ego,.4), 'return only after clearing the other car')
  local crossing=opponent(6,20,4,0,28)
  crossing.vel.x=crossing.vel.x-3*s.lateral[1]
  crossing.vel.y=crossing.vel.y-3*s.lateral[2]
  crossing.vel.z=crossing.vel.z-3*s.lateral[3]
  assert(craft.followingLimit({crossing},ego,10), 'the merge creates a swept path conflict')
  assert(craft.commitPass({crossing},ego), 'lane selection honors the same forecast conflict')
  craft.reset()
  count=count+1
end
return count
''')
print(f'PASS surveyed path with five opponents across {samples} real-track stations')
