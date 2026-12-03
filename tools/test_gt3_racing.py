"""Exercise the active native force planner on the production Nordschleife model."""
import json
from pathlib import Path

from lupa.luajit21 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
MISSION = ROOT / 'gameplay/missions/gheo_nordschleife_2026/aiRace/001-Scintilla'
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute("package.path = ... .. '/lua/common/?.lua;' .. package.path", ROOT.as_posix())
files = (
    'nativeSurface650', 'nativeGripPlanner', 'nativeCoastPlanner', 'nativeBrakeSlew',
    'nativeRacecraft', 'nativeLineTracking',
)
for name in files:
    path = ROOT / f'lua/common/gt3/{name}.lua'
    lua.compile(path.read_text(encoding='utf-8'), name=str(path))
driver = ROOT / 'lua/vehicle/gt3/nativeAi.lua'
lua.compile(driver.read_text(encoding='utf-8'), name=str(driver))
profile = json.loads((MISSION / 'surface_model.json').read_text(encoding='utf-8'))
lua.globals().profile = lua.table_from(profile, recursive=True)
samples = lua.execute('''
local surface=require('gt3/nativeSurface650')
assert(surface.configure(profile,profile.vehicleModel,profile.vehicleConfig,{
  mapVerified=true,level=profile.level,sourceHash=profile.sourceHashes['line_candidate.json'],
  widthM=profile.vehicle.widthM,lengthM=profile.vehicle.lengthM,
}))
local corners,grades,count=0,0,0
for i=1,#profile.stations,8 do
  local s=surface.sample(i,0)
  local f={kL=s.kL,kN=s.kN,up=s.up,lateral=s.lateral,tangent=s.tangent,conditionScale=.95,frictionMult=1,gripReserve=1}
  local n={speed=55^2,gt3SurfaceForce=f,gt3SurfaceForceActive=true}
  for _,speed in ipairs({20,40,55,70}) do
    local available,normal,lateral,mu=surface.forceBudget(speed^2,f)
    assert(available>=0 and available<100 and normal==normal and mu>0)
    local drive=surface.acceleration(speed^2,n,false)
    local brake=surface.acceleration(speed^2,n,true)
    assert(drive>=0 and brake>=0 and drive<100 and brake<100)
    if available>0 then
      assert(math.abs(available^2+lateral^2-(mu*normal)^2)<1e-6)
      if math.abs(s.tangent[3])>.03 and drive>0 and brake>0 then
        assert(math.abs(drive-available+9.80665*s.tangent[3])<1e-8)
        assert(math.abs(brake-.87*available-9.80665*s.tangent[3])<1e-8)
        grades=grades+1
      end
    end
    if math.abs(lateral)>5 then corners=corners+1 end
    count=count+1
  end
end
assert(corners>100 and grades>100, 'survey must exercise both curves and slopes')
return count
''')
print(f'PASS native LuaJIT modules and {samples} real-track grip, braking, and grade combinations')
