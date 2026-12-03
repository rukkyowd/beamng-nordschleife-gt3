"""Read driver-aid actuation on a stationary Scintilla and restore its settings."""

import json
import time

from beamng_native_mcp import call


VEHICLE_PROBE = r'''
local aids=controller.getControllerSafe('gt3DriverAids')
local tc=controller.getControllerSafe('gt3TractionControl')
local e=electrics.values
local result={tc={},abs={},engineMaps={}}
local function wheelValues(field)
  local values={}
  for _,wheel in pairs(wheels.wheels) do
    if wheel[field]~=nil then values[wheel.name or tostring(wheel.wheelID)]=wheel[field] end
  end
  return values
end
local function publish()
  obj:queueGameEngineLua('__gt3DriverAidProbe='..serialize(result))
end
if not aids.updateGFX or not tc.getLevel then result.error='controller unavailable';publish();return end
local initialThrottle=e.throttle
aids.updateGFX(0)
local initialTC,initialABS=tc.getLevel(),e.gt3ABSLevel
local initialMap=e.gt3EngineMap
if not initialTC or not initialABS or not initialMap then result.error='missing controller readback';publish();return end
result.initial={tc=initialTC,abs=initialABS,map=initialMap}
for _=1,initialTC do aids.tcDown() end
for level=0,10 do
  if level>0 then aids.tcUp() end
  aids.updateGFX(0)
  result.tc[#result.tc+1]={command=level,actual=tc.getLevel(),dashboard=e.gt3TCLevel}
end
for _=1,10-initialTC do aids.tcDown() end
for _=1,initialABS do aids.absDown() end
for level=0,12 do
  if level>0 then aids.absUp() end
  aids.updateGFX(0)
  result.abs[#result.abs+1]={command=level,dashboard=e.gt3ABSLevel,wheelSlipTargets=wheelValues('slipRatioTarget')}
end
for _=1,12-initialABS do aids.absDown() end
for _=1,2 do
  e.throttle=.8
  aids.updateGFX(0)
  result.engineMaps[#result.engineMaps+1]={map=e.gt3EngineMap,input=.8,actuatedThrottle=e.throttle}
  aids.nextEngineMap()
end
result.brakeBias={wheelTorque=wheelValues('brakeTorque'),commanded=false}
aids.updateGFX(0)
e.throttle=initialThrottle
result.restored={tc=tc.getLevel(),abs=e.gt3ABSLevel,map=e.gt3EngineMap}
publish()
'''


def main():
    # Both the foreground and parked-state checks are made before writing to VLua.
    arm = '''
    local id=gameplay_missions_missionManager.getForegroundMissionId()
    local m=id and gameplay_missions_missions.getMissionById(id)
    local car=be:getObjectByID(be:getPlayerVehicleID(0))
    assert(m and m.script and not m.script.raceActive,'Stage the GT3 mission before probing')
    assert(car and car:getJBeamFilename()=='scintilla' and car:getVelocity():length()<.5,'A stationary Scintilla must be viewed')
    __gt3DriverAidProbe=nil
    car:queueLuaCommand(%s)
    return car:getID()
    ''' % ('[==[' + VEHICLE_PROBE + ']==]')
    vehicle = call('run_lua', {'code': arm})
    for _ in range(20):
        result = call('run_lua', {'code': 'return jsonEncode(__gt3DriverAidProbe or {})'})
        if result:
            print(json.dumps({'vehicle': vehicle, **result}, indent=2))
            if result.get('error') or result['initial'] != result['restored']:
                raise SystemExit(1)
            return
        time.sleep(.25)
    raise SystemExit('No VLua driver-aid readback')


if __name__ == '__main__':
    main()
