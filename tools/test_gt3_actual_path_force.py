"""Actual-path curvature, aero and bank stay active through traffic and merges."""
from pathlib import Path
from lupa.luajit21 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().surface=lua.execute(Path('lua/common/gt3/nativeSurface650.lua').read_text(encoding='utf-8'))
lua.execute('''
surface.profile={downforceCoefficient=.001,minimumNormalLoadG=.1,calibratedMaxSpeedMps=90}
surface.rawMu=function() return 1.5 end
local p={planCount=3,gt3BaselineTraffic=true}
for i=1,3 do p[i]={pos={x=(i-1)*10,y=i==3 and 5 or 0,z=0},gt3SurfaceBlend=0,
 gt3SurfaceSample={kL=0,kN=0,up={0,0,1},lateral={0,1,0},tangent={1,0,0},s=i*10}} end
local params={gt3RaceEnabled=true,gt3SurfaceForceEnabled=true,staticFrictionCoefMult=1}
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForceActive,'traffic keeps physical load model')
assert(p[2].gt3SurfaceForce.kL>.03,'curved actual path overrides straight preferred line')
assert(p[2].gt3SurfaceCeiling<30,'actual curve imposes a physical corner limit')
p.gt3BaselineTraffic=false
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL>.03,'partial merge uses actual curvature')
for i=1,3 do p[i].gt3SurfaceBlend=1 end
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL==0,'fully joined preferred line retains surveyed curvature')
p[2].gt3ConnectionActive=true
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL>.03 and p[2].gt3SurfaceForceGeometry=='actual_path','fully joined connection must budget its actual curve')
p[2].gt3ConnectionActive=false;p[3].gt3SurfaceClipped=true
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL>.03,'a clipped neighbor changes the local curvature stencil too')
p[3].gt3SurfaceClipped=false
surface.annotatePlan(p,{speed=30,staticFrictionCoef=1.5},params)
assert(p[2].gt3SurfaceForce.kL==0,'unchanged surveyed geometry remains authoritative')
''')
print('PASS actual traffic/merge curvature and physical ceilings; joined surveyed geometry retained')
