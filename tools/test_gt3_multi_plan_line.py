"""Execute real line integration with interleaved main and passing plans."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
root=Path(__file__).resolve().parents[1]
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().surface=lua.execute((root/'lua/common/gt3/nativeSurface650.lua').read_text())
lua.execute('''
local V={};V.__index=V
local function v(x,y,z) return setmetatable({x=x,y=y,z=z or 0},V) end
function V:set(x,y,z) self.x,self.y,self.z=x,y,z end
function V:setSub2(a,b) self.x,self.y,self.z=a.x-b.x,a.y-b.y,a.z-b.z end
function V:setScaled2(a,s) self.x,self.y,self.z=a.x*s,a.y*s,a.z*s end
function V:lengthGuarded() return math.max(1e-12,math.sqrt(self.x^2+self.y^2+self.z^2)) end
surface.profile={lengthM=1000};surface.generation=1
-- Projection geometry is a straight surveyed strip with preferred offset1m.
surface.project=function(p) return {s=p.x,preferred={p.x,1,0},center={p.x,0,0},
 left={0,1,0},up={0,0,1},low=-3,high=3} end
local function plan(offset)
 local p={planCount=3,offset=offset}
 for i=1,3 do p[i]={pos=v(i*10,offset or 0),posOrig=v(i*10,0),normal=v(0,1),vec=v(0,0),dirVec=v(0,0)} end
 return p
end
local parameters={gt3RaceEnabled=true,gt3SurfaceLineEnabled=true,gt3SurfaceConnectionEnabled=false,gt3SurfaceLineJoinM=30}
local ego={pos=v(0,0),speed=30}
local main,left,right=plan(),plan(-2),plan(2)
for station=0,40,10 do
 ego.pos.x=station
 surface.applyLine(main,ego,parameters)
 surface.applyLine(left,ego,parameters)
 surface.applyLine(right,ego,parameters)
end
assert(main.gt3SurfaceJoinFraction==1 and main[2].pos.y==1,'passing-plan evaluations must not keep main join at zero')
assert(left[2].pos.y==-2 and right[2].pos.y==2,'alternative paths retain their native passing offsets')
assert(main.gt3SurfaceLineState~=left.gt3SurfaceLineState and left.gt3SurfaceLineState~=right.gt3SurfaceLineState)
main.gt3TrafficManeuver=true;main[2].pos.y=-.5
surface.applyLine(main,ego,parameters)
assert(main.gt3BaselineTraffic and main[2].pos.y==-.5,'committed main passing/avoidance path must survive line integration')
main.gt3TrafficManeuver=false;ego.pos.x=50
surface.applyLine(main,ego,parameters)
assert(main.gt3SurfaceJoinFraction==0,'leaving traffic starts an independent smooth rejoin')
for station=60,90,10 do ego.pos.x=station;surface.applyLine(main,ego,parameters) end
assert(main.gt3SurfaceJoinFraction==1 and main[2].pos.y==1)
surface.generation=2
surface.applyLine(main,ego,parameters)
assert(main.gt3SurfaceJoinFraction==0,'new model generation invalidates per-plan join state')
parameters.gt3SurfaceLineJoinM=nil
ego.speed=40;ego.pos.x=100;surface.applyLine(main,ego,parameters)
assert(main.gt3SurfaceJoinFraction<.1,'high-speed default merge must not complete in30m')
parameters.gt3SurfaceLineJoinM=10
main.gt3DefenseTarget=2.0
main.gt3SurfaceLineState=nil
for station=110,130,10 do ego.pos.x=station;surface.applyLine(main,ego,parameters) end
assert(math.abs(main[2].pos.y-(-2.0))<1e-4,'tactical offset correctly maps to track right')
''')
print('PASS independent main/left/right joins, committed passing/avoidance preservation, smooth return and model reload')
