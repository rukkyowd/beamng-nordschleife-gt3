"""Preserve smooth geometry and physical lateral intent across native frames."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime

root = Path(__file__).resolve().parents[1]
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().base = lua.execute((root/'lua/common/gt3/nativeTacticalBase.lua').read_text())
lua.execute('''
local function near(a,b)assert(math.abs(a-b)<1e-8,tostring(a)..' != '..tostring(b))end
local sample={preferred={2,1,3},center={0,0,3},left={0,1,0},up={0,0,1},low=-4,high=4}
local node={posOrig={x=0,y=0,z=3},normal={x=0,y=1,z=0}}
local frame=assert(base.frame(node,sample))
local p=assert(base.position(frame,frame.baseCoordinate))
near(p[1],2);near(p[2],1);near(p[3],3)
-- The preferred point has a tangential component; raw posOrig+normal*x
-- would discard it even when the requested lateral offset is unchanged.
p=assert(base.position(frame,2));near(p[1],2);near(p[2],2)
near(base.coordinate(frame,p),2)
assert(base.position(frame,5)==nil,'do not clip a blocked tactical target toward the other car')
assert(sample.preferred[1]==2 and node.posOrig.x==0,'input geometry is immutable')

local q=math.sqrt(.5)
local bank={preferred={10,0,2},center={10,0,2},up={0,-q,q},left={0,q,q},low=-3,high=3}
frame=assert(base.frame(node,bank))
p=assert(base.position(frame,1))
near(p[2],1);near(p[3],3)
near((p[2]-bank.preferred[2])*bank.up[2]+(p[3]-bank.preferred[3])*bank.up[3],0)
near(base.coordinate(frame,p),1)
node.normal={x=0,y=2,z=0};assert(not base.frame(node,bank),'reject unnormalised native coordinates')
node.normal={x=0,y=0,z=1};bank.up={0,0,1};assert(not base.frame(node,bank),'reject vertical native normal')
assert(base.position(nil,1)==nil and base.position(frame,0/0)==nil)

-- A constant racing offset must retain the circle's curvature even when
-- the navigation centers zigzag. This is an independent geometric oracle.
local smooth,raw={},{}
for i=1,15 do
 local t=i*.04;local c,s=math.cos(t),math.sin(t)
 local radial={c,s,0};local r=100+(i%2==0 and .7 or -.7)
 local n={posOrig={x=r*c,y=r*s,z=0},normal={x=c,y=s,z=0}}
 local sample={preferred={100*c,100*s,0},center={100*c,100*s,0},left=radial,up={0,0,1},low=-4,high=4}
 local f=assert(base.frame(n,sample))
 smooth[i]=assert(base.position(f,f.baseCoordinate+.7));raw[i]={n.posOrig.x,n.posOrig.y,0}
 near(base.coordinate(f,smooth[i])-f.baseCoordinate,.7)
end
local function curvature(a,b,c)
 local x,y=b[1]-a[1],b[2]-a[2];local u,v=c[1]-b[1],c[2]-b[2]
 return 2*math.abs(x*v-y*u)/(math.sqrt(x*x+y*y)*math.sqrt(u*u+v*v)*math.sqrt((x+u)^2+(y+v)^2))
end
local worst=0
for i=2,14 do
 near(curvature(smooth[i-1],smooth[i],smooth[i+1]),1/100.7)
 worst=math.max(worst,curvature(raw[i-1],raw[i],raw[i+1]))
end
assert(worst>3/100.7,'fixture exercises false tight navigation corners')
''')
print('PASS smooth tactical base: native intent, tangential phase, bank plane, circle curvature, corridor refusal and immutable input; not yet enabled in driving')
