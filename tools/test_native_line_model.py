from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().line=lua.execute((root/'lua/common/gt3/nativeLinePlanner.lua').read_text())
lua.execute('''
local V={};V.__index=V
local function vec(x,y,z) return setmetatable({x=x,y=y,z=z or 0},V) end
function V:dot(b) return self.x*b.x+self.y*b.y+self.z*b.z end
function V:setSub2(a,b) self.x=a.x-b.x;self.y=a.y-b.y;self.z=a.z-b.z end
function V:lengthGuarded() return math.max(1e-9,math.sqrt(self:dot(self))) end
function V:setScaled2(v,s) self.x=v.x*s;self.y=v.y*s;self.z=v.z*s end
local function plan()
 local p={planCount=10,offset=0}
 for i=1,10 do p[i]={pos=vec((i-1)*10,i>3 and math.sin(i)*.3 or 0),posOrig=vec((i-1)*10,0),
 normal=vec(0,1),halfWidth=3,laneLimLeft=-3,laneLimRight=3,length=10,vec=vec(0,0),dirVec=vec(0,0)} end
 return p
end
local function cost(p)
 local v=0
 for i=2,p.planCount-1 do local k=line.curvature(p[i-1].pos,p[i].pos,p[i+1].pos);v=v+k*k end
 return v
end
local ego={speed=20,width=2,vel=vec(20,0),rightVec=vec(0,1)}
local settings={gt3RaceEnabled=true,gt3RoadEdgeClearance=.5,gt3LineModelEnabled=true}
local p=plan();local before=cost(p)
assert(line.optimize(p,ego,settings,.02)>0)
assert(cost(p)<before,'future geometry cost must decrease')
assert(p[1].pos.y==0 and p[2].pos.y==0 and p[3].pos.y==0,'near field unchanged')
for i=1,10 do assert(math.abs(p[i].pos.y)<=1.5) end
p=plan();assert(line.optimize(p,ego,{gt3RaceEnabled=true},.02)==0)
p=plan();p.trafficMinProjSpeed=1;assert(line.optimize(p,ego,settings,.02)==0)
p=plan();p.offset=1;assert(line.optimize(p,ego,settings,.02)==0)
p=plan();ego.vel.y=5;assert(line.optimize(p,ego,settings,.02)==0)
''')
print('PASS future line reduces curvature cost inside corridor, preserving near-field, traffic, slip and opt-out')
