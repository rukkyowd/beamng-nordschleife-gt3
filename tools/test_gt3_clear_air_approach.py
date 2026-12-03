from pathlib import Path
from lupa.luajit21 import LuaRuntime
l=LuaRuntime();l.globals().c=l.execute(Path('lua/common/gt3/nativeCoastPlanner.lua').read_text(encoding='utf-8'))
l.execute('''
local function v(x,y,z)return {x=x,y=y,z=z,dot=function(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end}end
local e={speed=30,pos=v(0,0,0),vel=v(30,0,0),dirVec=v(1,0,0),rightVec=v(0,1,0),staticFrictionCoef=1.5}
local p={planCount=10,targetSpeed=40,egoXnormOnSeg=0}
for i=1,10 do p[i]={pos=v((i-1)*30,0,0),length=30,gt3HorizontalSpeed=100,gt3VerticalSpeed=100,speed=10000,curvature=0}end
p[2].gt3HorizontalSpeed=20.2
local function run()c.reset();c.thrAccel=.5;return c.decide(p,e,.04,{throttle=1,brake=0},4,nil,1,0,nil)end
local t,b=run();assert(b>0,'legacy fallback keeps original guard')
p[1].gt3SurfaceForceActive=true
t,b=run();assert(b>0,'missing clear-air authority retains validated braking')
p.gt3RaceClearAir=false;t,b=run();assert(b>0,'nearby traffic retains validated braking')
p.gt3RaceClearAir=true
t,b=run();assert(b==0 and t>0,'solved low-lateral headroom permits later approach')
p[2].gt3HorizontalSpeed=0;t,b=run();assert(b>0 and t==0,'imminent physical stop overrides headroom')
p[2].gt3HorizontalSpeed=20.2;p[1].curvature=.02;t,b=run();assert(b>0,'loaded corner keeps original engagement')
p[1].curvature=0;p.targetSpeed=30;t,b=run();assert(b==0 and t>0,'fallen target retains the settled race brake point')
''')
print('PASS solved straight approach, emergency stop, loaded corner and legacy guards and target-independent race engagement')


source=Path('lua/vehicle/gt3/nativeAi.lua').read_text(encoding='utf-8')
a=source.index('M._gt3ClearAir=function()');b=source.index('M._gt3FollowingLimit=function()',a)
l.execute("package.path='./lua/common/?.lua;'..package.path")
l.globals().clear=l.execute("""
local M={_gt3Racecraft=require('gt3/nativeRacecraft')}
local vehicles={};local objectId=99
local mapmgr={getObjects=function() return vehicles end}
local ego={pos={x=0,y=0,z=0},dirVec={x=1,y=0,z=0},rightVec={x=0,y=1,z=0},
upVec={x=0,y=0,z=1},vel={x=40,y=0,z=0},speed=40,length=4.7,width=2.2}
""" + source[a:b] + """
return function(objects) vehicles=objects;return M._gt3ClearAir() end
""")
l.execute("""
assert(clear({[99]={pos={x=0,y=0,z=0}}}),'ignore own vehicle')
assert(not clear({[123]={pos={x=20,y=0,z=0}}}),'missing closing evidence keeps protection on the same road')
assert(clear({{pos={x=0,y=0,z=8}}}),'another road deck is clear air')
assert(clear({{pos={x=110,y=0,z=0}}}),'distant traffic is clear')
assert(clear({{pos={x=20,y=0,z=0},vel={x=39,y=0,z=0}}}),'matching pace does not suppress the late approach')
assert(clear({{pos={x=20,y=4,z=0},vel={x=20,y=0,z=0}}}),'another lane is clear')
assert(not clear({{pos={x=20,y=0,z=0},vel={x=20,y=0,z=0}}}),'slower conflicting traffic keeps the protective approach')
""")
print('PASS native clear-air authority, missing-data protection, and scored same-road traffic')
