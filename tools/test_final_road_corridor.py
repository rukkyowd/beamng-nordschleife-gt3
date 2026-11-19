from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().guard=lua.execute((root/'lua/common/gt3/nativeRoadGuard.lua').read_text())
lua.execute('''
local V={};V.__index=V
local function vec(x,y,z) return setmetatable({x=x,y=y,z=z or 0},V) end
function V:setSub2(a,b) self.x=a.x-b.x;self.y=a.y-b.y;self.z=a.z-b.z end
function V:lengthGuarded() return math.max(1e-9,math.sqrt(self.x*self.x+self.y*self.y+self.z*self.z)) end
function V:setScaled2(v,s) self.x=v.x*s;self.y=v.y*s;self.z=v.z*s end
local function node(x,y)
 return {pos=vec(x,y),posOrig=vec(x,0),normal=vec(0,1),halfWidth=3,
 laneLimLeft=-3,laneLimRight=3,vec=vec(0,0),dirVec=vec(0,0),gt3SurfaceBlend=1}
end
local plan={planCount=5,node(0,4),node(10,2.9),node(20,-2.9),node(30,.25),node(40,.25)}
local shadow={gt3RaceEnabled=true,gt3RoadEdgeClearance=.5}
assert(guard.enforcePlan(plan,{width=2},shadow)==0)
assert(plan[2].pos.y==2.9 and plan[3].pos.y==-2.9,'default shadow cannot mutate path')
assert(plan.gt3CorridorMode=='shadow' and plan.gt3CorridorProposedCorrections==2)
local settings={gt3RaceEnabled=true,gt3RoadEdgeClearance=.5,gt3EnforceFinalCorridor=true}
assert(guard.enforcePlan(plan,{width=2},settings)==2)
assert(plan[1].pos.y==4,'actual-car anchor must remain unchanged')
assert(plan[2].pos.y==1.5 and plan[3].pos.y==-1.5)
assert(plan[4].pos.y==.25,'valid native line preserved')
assert(plan[2].gt3SurfaceBlend==0 and plan[3].gt3SurfaceBlend==0,'clipped curve needs actual-path force authority')
assert(plan[4].gt3SurfaceBlend==0,'adjacent curve also changes when its neighbor is clipped')
assert(plan[5].gt3SurfaceBlend==1,'distant unclipped geometry retains its survey authority')
assert(plan[2].lateralXnorm==plan[2].pos.y)
assert(math.abs(plan[2].dirVec:lengthGuarded()-1)<1e-9)
assert(guard.enforcePlan(plan,{width=2},settings)==0,'idempotent correction')
local lo,hi=guard.bounds(.8,2,settings,1,2)
assert(lo==0 and hi==0,'pinched lane must not expand physical road')
plan[2].pos.y=4
assert(guard.enforcePlan(plan,{width=2},{gt3RaceEnabled=false})==0 and plan[2].pos.y==4)
''')
source=(root/'lua/vehicle/gt3/nativeAi.lua').read_text()
assert source.count('M._gt3RoadGuard.enforcePlan(plan,ego,parameters)')==2
for block in source.split('if M._gt3Surface.applyLine(plan,ego,parameters)>0 then')[1:]:
 assert block.index('M._gt3RoadGuard.enforcePlan(plan,ego,parameters)')<block.index('calculateTarget(plan)'), 'final corridor must run after line placement and before steering/force planning'
assert source.index('M._gt3RoadGuard.enforcePlan(plan,ego,parameters)',source.index('local function planAhead'))<source.index('-- calculate node horizontal curvature',source.index('local function planAhead'))
print('PASS final corridor restores body clearance after smoothing, rebuilds segments, preserves anchor/valid paths and opt-out')
