from pathlib import Path
from lupa.luajit21 import LuaRuntime

root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.execute('''
local V={};V.__index=V
function vec3(x,y,z) return setmetatable({x=x,y=y,z=z},V) end
function V.__add(a,b) return vec3(a.x+b.x,a.y+b.y,a.z+b.z) end
function V.__sub(a,b) return vec3(a.x-b.x,a.y-b.y,a.z-b.z) end
function V.__mul(a,b) return vec3(a.x*b,a.y*b,a.z*b) end
function V.__div(a,b) return a*(1/b) end
function V:length() return math.sqrt(self.x^2+self.y^2+self.z^2) end
function V:cross(b) return vec3(self.y*b.z-self.z*b.y,self.z*b.x-self.x*b.z,self.x*b.y-self.y*b.x) end
function V:normalized() local l=self:length();return l>1e-9 and self/l or vec3(0,0,0) end
''')
lua.globals().awareness=lua.execute((root/'lua/common/gt3/nativeObstacleAwareness.lua').read_text())
lua.execute('''
local ego={pos=vec3(0,0,0),upVec=vec3(0,0,1),rightVec=vec3(0,-1,0),width=2,speed=20}
local plan={planCount=5,{pos=vec3(0,0,0)},{pos=vec3(10,0,0)},{pos=vec3(20,0,0)},{pos=vec3(30,0,0)},{pos=vec3(40,0,0)}}
local clear=awareness.scan(plan,ego,function(_,_,length) return length end)
assert(clear.available and clear.distanceM==nil and clear.targetSpeed==nil)
local hit=awareness.scan(plan,ego,function(origin,dir,length)
 assert(origin.z==0.55,'road surface must not be the sensor origin')
 -- A side barrier is inside the car's width, but not in a center-only ray.
 if math.abs(origin.y)>1 and origin.x<=25 and origin.x+length>25 then return 25-origin.x end
 return length
end)
assert(hit.distanceM==25 and hit.targetSpeed>0 and hit.targetSpeed<20,'side barrier demands anticipatory braking')
assert(plan[3].pos.x==20 and plan[3].pos.y==0,'sensing must not move steering targets')
local blocked=awareness.scan(plan,ego,function() return 0 end)
assert(blocked.targetSpeed==0,'immediate blocker demands stop')
local absent=awareness.scan(nil,ego,function() error('must not cast') end)
assert(not absent.available)

-- Corridor-clipped geometry: the plan carries the road-graph frame (posOrig,
-- normal, halfWidth). Trackside furniture beyond the usable corridor is
-- ignored; anything a car could physically occupy inside it is still sensed.
local function corridorPlan(egoY)
  ego.pos=vec3(0,egoY,0)
  return {planCount=5,
    {pos=vec3(0,egoY,0)},
    {pos=vec3(10,egoY,0),posOrig=vec3(10,0,0),normal=vec3(0,1,0),halfWidth=4},
    {pos=vec3(20,egoY,0),posOrig=vec3(20,0,0),normal=vec3(0,1,0),halfWidth=4},
    {pos=vec3(30,egoY,0),posOrig=vec3(30,0,0),normal=vec3(0,1,0),halfWidth=4},
    {pos=vec3(40,egoY,0),posOrig=vec3(40,0,0),normal=vec3(0,1,0),halfWidth=4}}
end
-- Pit-entry boom barrier on the road edge (lateral band 3.5..5), sensed only
-- by the ray offset past the usable corridor (usable = 4 - (1+0.5) = 2.5).
local edgeBarrier=false
local boom=awareness.scan(corridorPlan(3),ego,function(origin,dir,length)
 if origin.y>=3.4 and origin.x<=25 and origin.x+length>25 then edgeBarrier=true return 25-origin.x end
 return length
end)
assert(edgeBarrier,'test must actually cast the road-edge ray')
assert(boom.distanceM==nil and boom.targetSpeed==nil,'road-edge boom barrier must not stop the race')
assert(boom.ignoredHits>=1,'ignored corridor hits must be reported')
-- The same wall covering the whole road is still a hard blocker: the center
-- ray (car 3 m right -> lateral 3) ... actually within band everything >=3.4
-- ignored, so shift the car left and use a full-width wall instead.
local wall=awareness.scan(corridorPlan(0),ego,function(origin,dir,length)
 if origin.x<=25 and origin.x+length>25 then return 25-origin.x end
 return length
end)
assert(wall.distanceM==25 and wall.targetSpeed>0 and wall.targetSpeed<20,'full-width blocker still demands anticipatory braking')
-- Debris inside the corridor (lateral band 1..2.2) is still sensed even though
-- the racing line is displaced 3 m to the right.
local debris=false
local inside=awareness.scan(corridorPlan(3),ego,function(origin,dir,length)
 if origin.y>=1 and origin.y<=2.2 and origin.x<=25 and origin.x+length>25 then debris=true return 25-origin.x end
 return length
end)
assert(debris,'test must actually cast the in-corridor ray')
assert(inside.distanceM==25 and inside.targetSpeed>0 and inside.targetSpeed<20,'in-corridor debris demands anticipatory braking')
-- Missing road geometry fails open: identical to the unclipped behavior.
ego.pos=vec3(0,0,0)
local legacy={planCount=3,{pos=vec3(0,0,0)},{pos=vec3(10,0,0)},{pos=vec3(20,0,0)}}
local openHit=awareness.scan(legacy,ego,function(origin,dir,length)
 if math.abs(origin.y)>1 and origin.x<=15 and origin.x+length>15 then return 15-origin.x end
 return length
end)
assert(openHit.distanceM==15,'missing corridor geometry must not silently discard hits')
''')
print('PASS static corridor: side barriers, braking reserve, clear path, immediate stop, unchanged path, missing pose, road-edge boom ignored, full-width wall kept, in-corridor debris kept, fail-open legacy plans')
