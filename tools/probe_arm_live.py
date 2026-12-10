"""Check the formation arm on the live player car: AI mode, ignition, gear."""
import json
import time
from beamng_native_mcp import call

ARM = r'''
local vid = be:getPlayerVehicleID(0)
local veh = vid and be:getObjectByID(vid)
if not veh then return jsonEncode({error='no player car'}) end
veh:queueLuaCommand([[
  if ai and ai.setParameters then ai.setParameters({gt3StandaloneSoloEnabled=true}) end
  if ai and ai.setSpeedMode then ai.setSpeedMode('off') end
  if ai and ai.setMode and ai.mode ~= 'manual' then ai.setMode('manual') end
  if electrics and electrics.setIgnitionLevel and (electrics.values.ignitionLevel or 0) < 2 then electrics.setIgnitionLevel(2) end
  ai.setGt3SessionPace('formation', 30.55, 0, nil, 987654)
  local g = powertrain.getDevice('gearbox')
  obj:queueGameEngineLua('__armStage1=' .. serialize({mode=ai.mode, ignition=electrics.values.ignitionLevel,
    gear=g and g.gearIndex, max=g and g.maxGearIndex, pace=ai.gt3SessionPace and ai.gt3SessionPace.mode,
    blocked=ai._formationBlocked and ai._formationBlocked() or 'no-probe'}))
]])
return jsonEncode({vid=vid})
'''

READ = r'''
if not __armStage1 then return jsonEncode({waiting=true}) end
local vid = be:getPlayerVehicleID(0)
local veh = vid and be:getObjectByID(vid)
if not veh then return jsonEncode(__armStage1) end
veh:queueLuaCommand([[
  local g = powertrain.getDevice('gearbox')
  obj:queueGameEngineLua('__armStage2=' .. serialize({mode=ai.mode, ignition=electrics.values.ignitionLevel,
    gear=g and g.gearIndex, target=g and g.targetGearIndex, max=g and g.maxGearIndex,
    rpm=electrics.values.rpm, frozen=controller.getFreeze and controller.getFreeze() or '?',
    pace=ai.gt3SessionPace and ai.gt3SessionPace.mode,
    blocked=ai._formationBlocked and ai._formationBlocked() or 'no-probe'}))
]])
return jsonEncode({stage1=__armStage1})
'''

CLEAN = r'''
local vid = be:getPlayerVehicleID(0)
local veh = vid and be:getObjectByID(vid)
if veh then veh:queueLuaCommand([[
  if ai then
    if ai.setGt3SessionPace then ai.setGt3SessionPace() end
    if ai.setMode then ai.setMode('disabled') end
  end
]]) end
__armStage1, __armStage2 = nil, nil
return jsonEncode({cleaned=true})
'''

if __name__ == '__main__':
    print('arm', call('run_lua', {'code': ARM}))
    stage1 = None
    for _ in range(8):
        time.sleep(0.4)
        stage1 = call('run_lua', {'code': READ})
        if not (isinstance(stage1, dict) and stage1.get('waiting')):
            break
    print('stage1', stage1)
    time.sleep(1.5)
    stage2 = call('run_lua', {'code': "return jsonEncode(__armStage2 or {waiting=true})"})
    print('stage2', stage2)
    print('clean', call('run_lua', {'code': CLEAN}))
